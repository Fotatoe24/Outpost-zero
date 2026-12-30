class_name Enemy
extends RefCounted
## One enemy. EnemyBrain decides what it does.

enum State { COMING, TAKING, LEAVING }

const NOWHERE := Vector2i(-1, -1)

var definition: EnemyDefinition
var health: int
var state: State = State.COMING
## In tiles, now and in the tick before.
var position: Vector2
var last_position: Vector2
## Where it came from and leaves to.
var home: Vector2i
## The tick of the clock at which it gives up.
var leaves_at: int = 0
## ID of the belt a rat steals from.
var target: int = 0
## What a rat carries: item ID -> amount.
var carried: Dictionary[StringName, int] = {}
## Until the next bite or item.
var wait_ticks: int = 0

## None of the rest is saved, because it is found again.
## The tile it walks to now.
var next: Vector2i = NOWHERE
var path: Array[Vector2i] = []
var has_path: bool = false
## Spent waiting for something to take.
var idle_ticks: int = 0
## IDs of the batteries a drone has emptied.
var emptied: Dictionary[int, bool] = {}
## Where it looks while it stands still.
var facing: Vector2
## Goes up with every hit, so that views notice.
var hits: int = 0


func get_tile() -> Vector2i:
	return Vector2i(position.floor())


func is_moving() -> bool:
	return position != last_position


## Whether it takes part in an attack.
func is_attacker() -> bool:
	return definition.kind != EnemyDefinition.Kind.RAT


func leave() -> void:
	if state != State.LEAVING:
		state = State.LEAVING
		next = NOWHERE
		has_path = false
		path.clear()


func to_dictionary() -> Dictionary:
	var items: Dictionary = {}
	for item_id: StringName in carried:
		items[String(item_id)] = carried[item_id]
	return {
		"type": String(definition.id), "health": health, "state": state, "x": position.x, "y": position.y,
		"home_x": home.x, "home_y": home.y, "leaves_at": leaves_at, "target": target, "carried": items,
		"wait_ticks": wait_ticks,
	}


## Null if the saved values are invalid.
static func read(saved: Variant, settings: CombatSettings, world_data: WorldData) -> Enemy:
	if not saved is Dictionary or not saved.get("type") is String:
		return null
	for key: String in ["health", "state", "home_x", "home_y", "leaves_at", "target", "wait_ticks"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0:
			return null
	if not saved.get("x") is float or not saved.get("y") is float or saved["state"] > State.LEAVING:
		return null
	var enemy := Enemy.new()
	enemy.definition = settings.find_enemy(StringName(saved["type"]))
	enemy.health = int(saved["health"])
	enemy.state = int(saved["state"]) as State
	enemy.position = Vector2(saved["x"], saved["y"])
	enemy.last_position = enemy.position
	enemy.home = Vector2i(int(saved["home_x"]), int(saved["home_y"]))
	enemy.leaves_at = int(saved["leaves_at"])
	enemy.target = int(saved["target"])
	enemy.wait_ticks = int(saved["wait_ticks"])
	if enemy.definition == null or enemy.health == 0 or not read_items(saved.get("carried"), enemy.carried):
		return null
	return enemy if world_data.has_tile(enemy.get_tile()) and world_data.has_tile(enemy.home) else null


## Returns false if the saved items are invalid.
static func read_items(saved: Variant, into: Dictionary[StringName, int]) -> bool:
	if not saved is Dictionary:
		return false
	for item_id: Variant in saved:
		if not item_id is String or ItemCatalog.find(item_id) == null:
			return false
		if not JsonValues.is_whole_number(saved[item_id]) or saved[item_id] < 1:
			return false
		into[StringName(item_id)] = int(saved[item_id])
	return true
