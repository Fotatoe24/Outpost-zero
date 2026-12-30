class_name Combat
extends RefCounted
## Enemies, the threat that brings them, and damage to buildings. There is none
## of that in peaceful games. Loaded chunks don't matter.

## An attack comes in a day, or in a minute if it `is_soon`.
signal warned(attack: Attack, is_soon: bool)
signal attack_started(attack: Attack)
## Someone came or is gone.
signal enemies_changed
signal enemy_defeated(enemy: Enemy)
## A building was damaged or repaired. `was_switched` if it broke or works again.
signal health_changed(building: PlacedBuilding, was_switched: bool)
signal drops_changed
signal picked_up(drop: Drop)

## Directions on the map and the screen, where up is north.
const SIDES: Dictionary[String, Vector2] = {
	"north": Vector2(-1.0, -1.0), "east": Vector2(1.0, -1.0), "south": Vector2(1.0, 1.0), "west": Vector2(-1.0, 1.0),
}
## The threat is kept in millionths, so that saving never changes it.
const THREAT_PARTS := 1_000_000


class Attack:
	## The tick of the clock at which it starts.
	var start: int
	## One of SIDES.
	var side: String
	## Which of the waves against the Beacon it is, from 1, or 0 for others.
	var wave: int = 0


## Items a rat dropped, for the player to pick up.
class Drop:
	var tile: Vector2i
	var items: Dictionary[StringName, int] = {}


var settings: CombatSettings = load("res://data/combat.tres")
var difficulty: Difficulty = settings.difficulties[0]
var enemies: Array[Enemy] = []
var drops: Array[Drop] = []
## Attacks to come, the next one first. Empty in peaceful games.
var attacks: Array[Attack] = []
## Building ID -> building with less than full health.
var damaged: Dictionary[int, PlacedBuilding] = {}

var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
var _belts: BeltSystem
var _clock: DayClock
var _path_finder: PathFinder
var _player_inventory: Inventory
var _workers: Workers
var _brain: EnemyBrain

var _threat: int = 0
## When rats come this night, the next one first.
var _rat_ticks: Array[int] = []
## How often something was decided by chance, so that each time is different.
var _count: int = 0
## ID of the Beacon, or 0.
var _beacon: int = 0
## Where the waves came from since it started.
var _wave_sides: Array[String] = []


func _init(
	buildings: BuildingData, machines: Dictionary[int, MachineState], belts: BeltSystem, clock: DayClock,
	path_finder: PathFinder, player_inventory: Inventory, workers: Workers
) -> void:
	_buildings = buildings
	_machines = machines
	_belts = belts
	_clock = clock
	_path_finder = path_finder
	_player_inventory = player_inventory
	_workers = workers
	_brain = EnemyBrain.new(self, buildings, machines, belts, clock, path_finder)
	_buildings.building_added.connect(_on_building_added)
	_buildings.building_removed.connect(_on_building_removed)


## Peaceful sends everyone away. What is broken stays so until it is repaired.
func set_difficulty(id: StringName) -> void:
	var had_enemies: bool = difficulty.has_enemies
	difficulty = settings.find_difficulty(id)
	if not difficulty.has_enemies:
		_clear_enemies()
		attacks.clear()
		_rat_ticks.clear()
		_wave_sides.clear()
		_threat = 0
	elif not had_enemies:
		var first: int = (settings.first_attack_day - 1) * _clock.get_day_ticks()
		var soonest: int = _clock.ticks + roundi((settings.forecast_days + 0.5) * _clock.get_day_ticks())
		_plan_attack(maxi(first, soonest) + roundi(_get_random().randf() * _clock.get_day_ticks() / 2.0))


## From 0 to CombatSettings.full_threat.
func get_threat() -> float:
	return float(_threat) / THREAT_PARTS


func get_threat_share() -> float:
	return get_threat() / settings.full_threat


## Those that take part in an attack.
func get_attackers() -> Array[Enemy]:
	return enemies.filter(func(enemy: Enemy) -> bool: return enemy.is_attacker())


## Call in every tick, before the machines work.
func tick(player_position: Vector2) -> void:
	if not drops.is_empty():
		_pick_up(player_position)
	if difficulty.has_enemies:
		_tick_enemies()
	if _machines.has(_beacon):
		var beacon: MachineState = _machines[_beacon]
		beacon.is_excused = not beacon.has_called and (_has_broken() or not get_attackers().is_empty())


func _tick_enemies() -> void:
	if _clock.ticks % Simulation.TICKS_PER_SECOND == 0:
		_update_threat()
	_tick_rats()
	_tick_beacon()
	_tick_attacks()
	if enemies.is_empty():
		return
	_brain.tick(enemies.duplicate())
	if _clock.ticks % Simulation.TICKS_PER_SECOND == 0:
		_warn_workers()


func damage_building(building: PlacedBuilding, amount: int) -> void:
	if building.is_broken():
		return
	building.damage = mini(building.damage + amount, building.definition.max_health)
	_announce_health(building, building.is_broken())


## Also brings back a broken one.
func repair_building(building: PlacedBuilding, amount: int) -> void:
	var was_broken: bool = building.is_broken()
	building.damage = maxi(building.damage - amount, 0)
	_announce_health(building, was_broken and not building.is_broken())


## A rat drops what it has and runs.
func hurt_enemy(enemy: Enemy, amount: int) -> void:
	enemy.health -= amount
	enemy.hits += 1
	if not enemy.carried.is_empty():
		var drop := Drop.new()
		drop.tile = enemy.get_tile()
		drop.items = enemy.carried
		enemy.carried = {}
		drops.append(drop)
		drops_changed.emit()
	if enemy.health <= 0:
		remove_enemy(enemy)
		enemy_defeated.emit(enemy)
	elif not enemy.is_attacker():
		enemy.leave()


## Without anything left behind.
func remove_enemy(enemy: Enemy) -> void:
	enemies.erase(enemy)
	enemies_changed.emit()


## Leaves nobody and nothing. Call before replacing the buildings.
func clear() -> void:
	_clear_enemies()
	attacks.clear()
	drops.clear()
	_wave_sides.clear()


## The buildings must already be the same.
func copy_from(other: Combat) -> void:
	difficulty = other.difficulty
	enemies = other.enemies
	drops = other.drops
	attacks = other.attacks
	_threat = other._threat
	_rat_ticks = other._rat_ticks
	_count = other._count
	_wave_sides = other._wave_sides
	_brain.clear()
	enemies_changed.emit()
	drops_changed.emit()


func to_dictionary() -> Dictionary:
	var saved_attacks: Array[Dictionary] = []
	for attack: Attack in attacks:
		saved_attacks.append({"start": attack.start, "side": attack.side, "wave": attack.wave})
	var saved_drops: Array[Dictionary] = []
	for drop: Drop in drops:
		var items: Dictionary = {}
		for item_id: StringName in drop.items:
			items[String(item_id)] = drop.items[item_id]
		saved_drops.append({"x": drop.tile.x, "y": drop.tile.y, "items": items})
	return {
		"difficulty": String(difficulty.id), "threat": _threat, "count": _count, "rats": _rat_ticks, "wave_sides": _wave_sides,
		"attacks": saved_attacks, "drops": saved_drops,
		"enemies": enemies.map(func(enemy: Enemy) -> Dictionary: return enemy.to_dictionary()),
	}


## The buildings must be there already. Returns false if the saved values are
## invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("difficulty") is String:
		return false
	difficulty = settings.find_difficulty(StringName(saved["difficulty"]))
	if difficulty == null:
		return false
	for key: String in ["threat", "count"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0:
			return false
	_threat = int(saved["threat"])
	_count = int(saved["count"])
	for key: String in ["rats", "wave_sides", "attacks", "drops", "enemies"]:
		if not saved.get(key) is Array:
			return false
	for ticks: Variant in saved["rats"]:
		if not JsonValues.is_whole_number(ticks) or ticks < 0:
			return false
		_rat_ticks.append(int(ticks))
	for side: Variant in saved["wave_sides"]:
		if not SIDES.has(side) or _wave_sides.has(side):
			return false
		_wave_sides.append(side)
	for entry: Variant in saved["attacks"]:
		if not entry is Dictionary or not JsonValues.is_whole_number(entry.get("start")) or not SIDES.has(entry.get("side")):
			return false
		var attack := Attack.new()
		attack.start = int(entry["start"])
		attack.side = entry["side"]
		if not JsonValues.is_whole_number(entry.get("wave")) or entry["wave"] < 0 or entry["wave"] > settings.wave_sizes.size():
			return false
		attack.wave = int(entry["wave"])
		attacks.append(attack)
	for entry: Variant in saved["drops"]:
		if not entry is Dictionary or not JsonValues.is_whole_number(entry.get("x")) or not JsonValues.is_whole_number(entry.get("y")):
			return false
		var drop := Drop.new()
		drop.tile = Vector2i(int(entry["x"]), int(entry["y"]))
		if not _buildings.world_data.has_tile(drop.tile) or not Enemy.read_items(entry.get("items"), drop.items):
			return false
		drops.append(drop)
	for entry: Variant in saved["enemies"]:
		var enemy: Enemy = Enemy.read(entry, settings, _buildings.world_data)
		if enemy == null:
			return false
		enemies.append(enemy)
	return difficulty.has_enemies or (enemies.is_empty() and attacks.is_empty())


## Smoke builds it up, and a share of it always goes away.
func _update_threat() -> void:
	var per_minute: float = 0.0
	for machine: MachineState in _machines.values():
		if machine.definition.threat_per_minute > 0.0 and machine.status == MachineState.Status.WORKING:
			per_minute += machine.definition.threat_per_minute
	_threat += roundi(per_minute * difficulty.threat_rate * THREAT_PARTS / 60.0)
	_threat -= roundi(_threat * settings.threat_decay / 60.0)
	_threat = clampi(_threat, 0, roundi(settings.full_threat * THREAT_PARTS))


func _tick_rats() -> void:
	if _clock.is_nightfall() and _clock.get_day() >= settings.first_rat_day:
		var random: RandomNumberGenerator = _get_random()
		_rat_ticks.clear()
		# They need some of the night to get away.
		var night_ticks: int = _clock.get_day_ticks() - _clock.ticks % _clock.get_day_ticks()
		for index: int in random.randi_range(1, settings.most_rats):
			_rat_ticks.append(_clock.ticks + random.randi_range(1, night_ticks * 2 / 3))
		_rat_ticks.sort()
	if not _rat_ticks.is_empty() and _clock.ticks >= _rat_ticks[0]:
		_rat_ticks.pop_front()
		_send_rat()


## Nobody comes if every belt with items is lit or can't be reached in the dark.
func _send_rat() -> void:
	var belts: Array[BeltState] = []
	_brain.update_light()
	for belt: BeltState in _belts.belts.values():
		if not belt.items.is_empty() and not _brain.is_lit(belt.building.tile):
			belts.append(belt)
	if belts.is_empty():
		return
	var random: RandomNumberGenerator = _get_random()
	for attempt: int in settings.rat_tries:
		var belt: BeltState = belts[random.randi_range(0, belts.size() - 1)]
		var place: Vector2 = Vector2(belt.building.tile) + Vector2.from_angle(random.randf() * TAU) * settings.rat_distance
		var tile: Vector2i = _find_place(place)
		if _brain.is_lit(tile):
			continue
		var rat: Enemy = _create_enemy(settings.rat, tile)
		rat.target = belt.building.id
		if _brain.find_way_to_belt(rat):
			enemies.append(rat)
			enemies_changed.emit()
			return


## While the Beacon calls, waves come from different sides.
func _tick_beacon() -> void:
	var beacon: MachineState = _machines.get(_beacon)
	if beacon == null or beacon.has_called or beacon.progress == 0:
		if not _wave_sides.is_empty():
			_wave_sides.clear()
			attacks.assign(attacks.filter(func(attack: Attack) -> bool: return attack.wave == 0))
		return
	var index: int = _wave_sides.size()
	if index >= settings.beacon_waves.size() or beacon.progress < settings.beacon_waves[index] * beacon.duration:
		return
	var sides: Array[String] = SIDES.keys().filter(func(side: String) -> bool: return not _wave_sides.has(side))
	var attack := Attack.new()
	attack.start = _clock.ticks + _to_ticks(settings.notice_seconds)
	attack.side = sides[_get_random().randi_range(0, sides.size() - 1)]
	attack.wave = index + 1
	_wave_sides.append(attack.side)
	_add_attack(attack)


func _has_broken() -> bool:
	return damaged.values().any(func(building: PlacedBuilding) -> bool: return building.is_broken())


func _tick_attacks() -> void:
	for attack: Attack in attacks.duplicate():
		var ticks_left: int = attack.start - _clock.ticks
		if ticks_left == roundi(settings.forecast_days * _clock.get_day_ticks()):
			warned.emit(attack, false)
		elif ticks_left == _to_ticks(settings.notice_seconds):
			warned.emit(attack, true)
		elif ticks_left <= 0:
			attacks.erase(attack)
			_start_attack(attack)
			if attack.wave > 0:
				continue
			var gap: float = lerpf(settings.longest_gap_days, settings.shortest_gap_days, get_threat_share())
			_plan_attack(_clock.ticks + roundi(gap * _clock.get_day_ticks()))


func _plan_attack(start: int) -> void:
	var attack := Attack.new()
	attack.start = start
	attack.side = SIDES.keys()[_get_random().randi_range(0, SIDES.size() - 1)]
	_add_attack(attack)


func _add_attack(attack: Attack) -> void:
	attacks.append(attack)
	attacks.sort_custom(func(a: Attack, b: Attack) -> bool: return a.start < b.start)


func _start_attack(attack: Attack) -> void:
	var targets: Array[PlacedBuilding] = []
	for machine: MachineState in _machines.values():
		if FlowField.is_target(machine):
			targets.append(machine.building)
	if targets.is_empty():
		return
	attack_started.emit(attack)
	if attack.wave > 0 and _machines.has(_beacon):
		var size: float = maxf(settings.wave_sizes[attack.wave - 1], get_threat_share())
		send_group(attack.side, _machines[_beacon].building, size)
		return
	send_group(attack.side, targets[_get_random().randi_range(0, targets.size() - 1)], get_threat_share())


## Mites and, with enough threat, drones, from one side of a building. `share` is
## how much of the full size it has, from 0 to 1.
func send_group(side: String, target: PlacedBuilding, share: float) -> void:
	var start: Vector2i = _find_place(_find_outside(target, SIDES[side].normalized()))
	var places: Array[Vector2i] = []
	for radius: int in range(1, 6):
		places.clear()
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(start, Vector2i.ONE).grow(radius)):
			if _path_finder.is_free(tile):
				places.append(tile)
		if places.size() >= 2 * settings.most_mites:
			break
	var random: RandomNumberGenerator = _get_random()
	for index: int in roundi(lerpf(settings.fewest_mites, settings.most_mites, share)):
		var place: Vector2i = places.pop_at(random.randi_range(0, places.size() - 1)) if not places.is_empty() else start
		enemies.append(_create_enemy(settings.mite, place))
	if share * settings.full_threat >= settings.drone_threat:
		for index: int in roundi(lerpf(settings.fewest_drones, settings.most_drones, share)):
			enemies.append(_create_enemy(settings.drone, start + Vector2i(index, 0)))
	_brain.invalidate()
	enemies_changed.emit()


## Goes on until no building is near, or the map ends.
func _find_outside(target: PlacedBuilding, direction: Vector2) -> Vector2:
	var all: Array[PlacedBuilding] = _buildings.get_all()
	var map := Rect2(Vector2.ZERO, Vector2(_buildings.world_data.size)).grow(-3.0)
	var place: Vector2 = target.tile
	while map.has_point(place + direction * 2.0):
		place += direction * 2.0
		var is_far: bool = all.all(func(building: PlacedBuilding) -> bool:
			return place.distance_to(building.tile) >= settings.spawn_distance)
		if is_far:
			break
	return place


func _find_place(near: Vector2) -> Vector2i:
	var map := Rect2(Vector2.ZERO, Vector2(_buildings.world_data.size)).grow(-3.0)
	return _path_finder.find_free_tile(near.clamp(map.position, map.end))


func _create_enemy(definition: EnemyDefinition, tile: Vector2i) -> Enemy:
	var enemy := Enemy.new()
	enemy.definition = definition
	enemy.health = roundi(definition.health * difficulty.enemy_health)
	enemy.position = Vector2(tile) + Vector2(0.5, 0.5)
	enemy.last_position = enemy.position
	enemy.home = tile.clamp(Vector2i.ZERO, _buildings.world_data.size - Vector2i.ONE)
	enemy.leaves_at = _clock.ticks + _to_ticks(settings.attack_seconds)
	return enemy


## They run to their shelters while attackers are near them or their job.
func _warn_workers() -> void:
	var attackers: Array[Enemy] = get_attackers()
	if attackers.is_empty():
		return
	for worker: Worker in _workers.get_all():
		var places: Array[Vector2] = [worker.position]
		for id: int in worker.targets:
			places.append(Vector2(_buildings.get_by_id(id).tile))
		for attacker: Enemy in attackers:
			if places.any(func(place: Vector2) -> bool: return place.distance_to(attacker.position) <= settings.flee_distance):
				worker.flee_ticks = _to_ticks(settings.flee_seconds)
				break


func _pick_up(player_position: Vector2) -> void:
	for drop: Drop in drops.duplicate():
		if Grid.get_distance(player_position, Rect2i(drop.tile, Vector2i.ONE)) <= settings.pick_up_distance:
			for item_id: StringName in drop.items:
				_player_inventory.add(item_id, drop.items[item_id])
			drops.erase(drop)
			drops_changed.emit()
			picked_up.emit(drop)


func _clear_enemies() -> void:
	enemies.clear()
	_brain.clear()
	enemies_changed.emit()


func _announce_health(building: PlacedBuilding, was_switched: bool) -> void:
	if building.damage > 0:
		damaged[building.id] = building
	else:
		damaged.erase(building.id)
	if was_switched:
		_brain.invalidate()
	health_changed.emit(building, was_switched)


func _on_building_added(building: PlacedBuilding) -> void:
	if building.damage > 0:
		damaged[building.id] = building
	if building.definition.is_beacon:
		_beacon = building.id
	_brain.invalidate()


func _on_building_removed(building: PlacedBuilding) -> void:
	damaged.erase(building.id)
	if building.id == _beacon:
		_beacon = 0
	_brain.invalidate()


func _get_random() -> RandomNumberGenerator:
	var random := RandomNumberGenerator.new()
	random.seed = hash([_buildings.world_data.world_seed, _count])
	_count += 1
	return random


static func _to_ticks(seconds: float) -> int:
	return roundi(seconds * Simulation.TICKS_PER_SECOND)
