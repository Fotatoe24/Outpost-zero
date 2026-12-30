class_name CombatView
extends Node2D
## Signs over damaged buildings, shots, and items that rats dropped. Only looks at
## the simulation.

const BROKEN_ICON := preload("res://assets/sprites/status_damaged.png")
const BAR_SIZE := Vector2(30.0, 4.0)
const BAR_COLOR := Color("1b1e24")
## Below the icon that says why a machine stopped.
const BAR_BELOW := 4.0
const ICON_STEP := 10.0
const SHOT_SECONDS := 0.09
const SHOT_COLOR := Color("ffd76b")
const SHOCK_COLOR := Color("7df0d2")
## Where shots start and end, above the ground.
const TURRET_HEIGHT := 30.0
const FLYING_HEIGHT := 36.0
const BODY_HEIGHT := 12.0
const SHOCK_CORNERS := 5
const SHOCK_WIDTH := 6.0


class Shot:
	var from: Vector2
	var to: Vector2
	var is_shock: bool
	var seconds_left: float = SHOT_SECONDS


@export var runner: SimulationRunner
@export var world_manager: WorldManager


var _shots: Array[Shot] = []


func _ready() -> void:
	runner.simulation.defenses.fired.connect(_on_fired)


func _process(delta: float) -> void:
	for shot: Shot in _shots.duplicate():
		shot.seconds_left -= delta
		if shot.seconds_left <= 0.0:
			_shots.erase(shot)
	queue_redraw()


func _draw() -> void:
	var simulation: Simulation = runner.simulation
	for drop: Combat.Drop in simulation.combat.drops:
		if simulation.exploration.is_explored(drop.tile):
			_draw_drop(drop)
	for building: PlacedBuilding in simulation.combat.damaged.values():
		if world_manager.is_chunk_loaded(Grid.tile_to_chunk(building.tile)):
			_draw_health(building)
	for shot: Shot in _shots:
		_draw_shot(shot)


func _on_fired(turret: PlacedBuilding, enemy: Enemy) -> void:
	if not runner.simulation.exploration.is_explored(enemy.get_tile()):
		return
	var shot := Shot.new()
	shot.is_shock = turret.definition.action_item.is_empty()
	shot.from = Grid.grid_to_screen(turret.get_center()) - Vector2(0.0, TURRET_HEIGHT)
	shot.to = Grid.grid_to_screen(enemy.position) - Vector2(0.0, FLYING_HEIGHT if enemy.definition.flies() else BODY_HEIGHT)
	_shots.append(shot)


## A bolt that is different in every frame, or a straight line.
func _draw_shot(shot: Shot) -> void:
	if not shot.is_shock:
		draw_line(shot.from.lerp(shot.to, 0.3), shot.to, SHOT_COLOR, 1.0)
		return
	var points := PackedVector2Array([shot.from])
	for index: int in range(1, SHOCK_CORNERS):
		var aside := Vector2(randf_range(-SHOCK_WIDTH, SHOCK_WIDTH), randf_range(-SHOCK_WIDTH, SHOCK_WIDTH))
		points.append(shot.from.lerp(shot.to, float(index) / SHOCK_CORNERS) + aside)
	points.append(shot.to)
	draw_polyline(points, SHOCK_COLOR, 2.0)


func _draw_drop(drop: Combat.Drop) -> void:
	var place: Vector2 = Grid.tile_to_screen(drop.tile) - Vector2(ICON_STEP * (drop.items.size() - 1) / 2.0, 0.0)
	for item_id: StringName in drop.items:
		var icon: Texture2D = ItemCatalog.find(item_id).icon
		draw_texture(icon, (place - icon.get_size() / 2.0).round())
		place.x += ICON_STEP


## A sign while it is broken, or else a bar.
func _draw_health(building: PlacedBuilding) -> void:
	var place: Vector2 = StatusIconView.get_icon_position(building, BROKEN_ICON)
	if building.is_broken():
		draw_texture(BROKEN_ICON, place)
		return
	var bar := Rect2((place + BROKEN_ICON.get_size() * Vector2(0.5, 1.0) + Vector2(0.0, BAR_BELOW) - BAR_SIZE * Vector2(0.5, 1.0)).round(), BAR_SIZE)
	draw_rect(bar.grow(1.0), BAR_COLOR)
	bar.size.x *= 1.0 - float(building.damage) / building.definition.max_health
	draw_rect(bar, UiColors.ORANGE)
