class_name Defenses
extends RefCounted
## Turrets, repair stations and gates, and what the player does against enemies
## and damage.

## A turret hit an enemy.
signal fired(turret: PlacedBuilding, enemy: Enemy)
signal player_hit(enemy: Enemy)
## The player starts to repair a building a little.
signal player_repairs(building: PlacedBuilding)

const DIRECTIONS := 8

## What the player could hit or repair now. Null if there is nothing in reach.
var near_enemy: Enemy
var near_damaged: PlacedBuilding

var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
var _combat: Combat
var _workers: Workers
var _player_inventory: Inventory

## IDs of turrets and repair stations, and of gates.
var _acting: Dictionary[int, bool] = {}
var _gates: Dictionary[int, bool] = {}
## Turret ID -> what it aims at.
var _targets: Dictionary[int, Enemy] = {}
## Until the player can hit again, and how far a repair is.
var _hit_wait: int = 0
var _repair_ticks: int = 0


func _init(
	buildings: BuildingData, machines: Dictionary[int, MachineState], combat: Combat, workers: Workers,
	player_inventory: Inventory
) -> void:
	_buildings = buildings
	_machines = machines
	_combat = combat
	_workers = workers
	_player_inventory = player_inventory
	_buildings.building_added.connect(_on_building_added)
	_buildings.building_removed.connect(_on_building_removed)


## Finds out what there is to do. Call in every tick, before the machines work.
func update(player_position: Vector2) -> void:
	_targets.clear()
	for id: int in _acting:
		var machine: MachineState = _machines[id]
		if machine.definition.is_turret():
			_aim(machine)
		else:
			machine.has_task = _find_damaged_near(machine) != null
	for id: int in _gates:
		var gate: PlacedBuilding = _buildings.get_by_id(id)
		gate.is_open = gate.is_broken() or _is_someone_near(gate, player_position)


## Call when a turret or repair station has completed a cycle.
func act(machine: MachineState) -> void:
	if not machine.definition.is_turret():
		var damaged: PlacedBuilding = _find_damaged_near(machine)
		if damaged != null:
			_combat.repair_building(damaged, machine.definition.repair_health)
		return
	if not _combat.enemies.has(_targets.get(machine.building.id)):
		# Another one was faster.
		_aim(machine)
	var enemy: Enemy = _targets.get(machine.building.id)
	if enemy == null:
		return
	machine.shots += 1
	var factor: float = machine.definition.flying_factor if enemy.definition.flies() else 1.0
	fired.emit(machine.building, enemy)
	_combat.hurt_enemy(enemy, roundi(machine.definition.attack_damage * factor))


## What the player does while holding E. Returns whether that was anything, so
## that they don't gather, too. `reach` is for repairs.
func tick_player(position: Vector2, reach: float, is_active: bool) -> bool:
	_find_near_player(position, reach)
	_hit_wait = maxi(_hit_wait - 1, 0)
	var is_repairing: bool = is_active and near_enemy == null and can_repair()
	if not is_repairing:
		_repair_ticks = 0
	if not is_active:
		return false
	var settings: CombatSettings = _combat.settings
	if near_enemy != null:
		if _hit_wait == 0:
			_hit_wait = _to_ticks(settings.player_hit_seconds)
			player_hit.emit(near_enemy)
			_combat.hurt_enemy(near_enemy, settings.player_damage)
		return true
	if not is_repairing:
		return false
	if _repair_ticks == 0:
		player_repairs.emit(near_damaged)
	_repair_ticks += 1
	if _repair_ticks >= _to_ticks(settings.repair_seconds):
		_repair_ticks = 0
		_player_inventory.remove(settings.repair_item, 1)
		_combat.repair_building(near_damaged, settings.repair_health)
	return true


## Whether the player is beside a damaged building and has what it takes.
func can_repair() -> bool:
	return near_damaged != null and _player_inventory.get_count(_combat.settings.repair_item) > 0


## Whether E has a more important use than sleeping.
func has_player_work() -> bool:
	return near_enemy != null or can_repair()


func _find_near_player(position: Vector2, reach: float) -> void:
	near_enemy = null
	near_damaged = null
	var best: float = _combat.settings.player_reach
	for enemy: Enemy in _combat.enemies:
		var distance: float = enemy.position.distance_to(position)
		if distance <= best:
			best = distance
			near_enemy = enemy
	best = reach
	for building: PlacedBuilding in _combat.damaged.values():
		var distance: float = Grid.get_distance(position, building.get_footprint())
		if distance <= best:
			best = distance
			near_damaged = building


## Turns a turret towards the nearest enemy in range.
func _aim(turret: MachineState) -> void:
	turret.has_task = false
	if _combat.enemies.is_empty() or turret.building.is_broken():
		return
	var area := Rect2(turret.building.get_footprint().grow(turret.definition.action_range))
	var center: Vector2 = turret.building.get_center()
	var best: Enemy = null
	var best_distance: float = INF
	for enemy: Enemy in _combat.enemies:
		var distance: float = enemy.position.distance_squared_to(center)
		if distance < best_distance and area.has_point(enemy.position):
			best = enemy
			best_distance = distance
	if best == null:
		return
	turret.has_task = true
	turret.aim = get_direction(best.position - center)
	_targets[turret.building.id] = best


## Broken buildings come first, then the oldest.
func _find_damaged_near(station: MachineState) -> PlacedBuilding:
	var area: Rect2i = station.building.get_footprint().grow(station.definition.action_range)
	var best: PlacedBuilding = null
	for building: PlacedBuilding in _combat.damaged.values():
		if not area.intersects(building.get_footprint()):
			continue
		if best == null or building.is_broken() and not best.is_broken():
			best = building
		elif building.is_broken() == best.is_broken() and building.id < best.id:
			best = building
	return best


func _is_someone_near(gate: PlacedBuilding, player_position: Vector2) -> bool:
	var distance: float = _combat.settings.gate_distance
	var footprint: Rect2i = gate.get_footprint()
	if Grid.get_distance(player_position, footprint) <= distance:
		return true
	return _workers.get_all().any(func(worker: Worker) -> bool:
		return Grid.get_distance(worker.position, footprint) <= distance)


## The column of a turret's sheet for a direction in tiles: clockwise on the
## screen, from right.
static func get_direction(direction: Vector2) -> int:
	var on_screen: Vector2 = Grid.grid_to_screen(direction) - Grid.grid_to_screen(Vector2.ZERO)
	# The ground is half as high as wide.
	on_screen.y *= 2.0
	return posmod(roundi(on_screen.angle() / TAU * DIRECTIONS), DIRECTIONS)


func _on_building_added(building: PlacedBuilding) -> void:
	if building.definition.acts():
		_acting[building.id] = true
	if building.definition.is_gate:
		_gates[building.id] = true


func _on_building_removed(building: PlacedBuilding) -> void:
	_acting.erase(building.id)
	_gates.erase(building.id)


static func _to_ticks(seconds: float) -> int:
	return maxi(1, roundi(seconds * Simulation.TICKS_PER_SECOND))
