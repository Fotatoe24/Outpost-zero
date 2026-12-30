class_name FlowField
extends RefCounted
## The way to the nearest machines from every tile around them, shared by all
## mites. It is worked out from the machines outwards, a few tiles per tick, while
## the one before is still in use.
##
## Going through a wall counts like a very long way, so it only leads through one
## if there is no other.

const STRAIGHT := 10
const DIAGONAL := 14
## Longer than any way around. Tiles of broken buildings are only a bit slower.
const THROUGH_BUILDING := 1_000_000
const THROUGH_BROKEN := 20
const BLOCKED := -1

var _buildings: BuildingData
var _path_finder: PathFinder
var _machines: Dictionary[int, MachineState]

## Tile -> the next one on the way.
var _steps: Dictionary[Vector2i, Vector2i] = {}
var _is_outdated: bool = true
var _is_running: bool = false
## What is being worked out.
var _new_steps: Dictionary[Vector2i, Vector2i] = {}
var _goals: Dictionary[int, bool] = {}
var _open: Dictionary[int, Array] = {}
var _costs: Dictionary[Vector2i, int] = {}
var _came_from: Dictionary[Vector2i, Vector2i] = {}
## Tile -> what entering it costs, because it is asked for up to 8 times.
var _entries: Dictionary[Vector2i, int] = {}


func _init(buildings: BuildingData, machines: Dictionary[int, MachineState], path_finder: PathFinder) -> void:
	_buildings = buildings
	_machines = machines
	_path_finder = path_finder


## Call when something is built, removed, broken or repaired, or when someone new
## comes.
func invalidate() -> void:
	_is_outdated = true


func clear() -> void:
	_steps.clear()
	_stop()
	_is_outdated = true


## Whether everything there is to know is known.
func is_ready() -> bool:
	return not _is_outdated and not _is_running


## Enemy.NOWHERE if there is no way, or none is known yet.
func get_next(tile: Vector2i) -> Vector2i:
	var next: Vector2i = _new_steps.get(tile, _steps.get(tile, Enemy.NOWHERE))
	return next


## `walkers` are the tiles from which the way has to be known.
func tick(walkers: Array[Vector2i], settings: CombatSettings) -> void:
	if walkers.is_empty():
		if not _steps.is_empty() or _is_running:
			clear()
		return
	if _is_outdated and not _is_running:
		_start(walkers, settings)
	if _is_running:
		_work(settings.field_tiles_per_tick)
		var knows_all: bool = walkers.all(func(tile: Vector2i) -> bool: return _new_steps.has(tile))
		if knows_all or _open.is_empty() or _entries.size() >= settings.most_field_tiles:
			_steps = _new_steps
			_new_steps = {}
			_stop()


func _stop() -> void:
	_is_running = false
	_new_steps = {}
	_open.clear()
	_costs.clear()
	_came_from.clear()
	_entries.clear()


func _start(walkers: Array[Vector2i], settings: CombatSettings) -> void:
	_is_outdated = false
	_stop()
	_find_goals(walkers, settings.goals_per_group)
	if _goals.is_empty():
		_steps.clear()
		return
	_is_running = true
	_open[0] = []
	for id: int in _goals:
		for tile: Vector2i in Grid.get_footprint_tiles(_buildings.get_by_id(id).get_footprint()):
			_costs[tile] = 0
			_entries[tile] = 0
			_open[0].append(tile)


## The machines nearest to each group. Mites that are near each other count as
## one.
func _find_goals(walkers: Array[Vector2i], per_group: int) -> void:
	_goals.clear()
	var groups: Dictionary[Vector2i, Vector2i] = {}
	for tile: Vector2i in walkers:
		groups[tile / 8] = tile
	var targets: Array[PlacedBuilding] = []
	for machine: MachineState in _machines.values():
		if is_target(machine):
			targets.append(machine.building)
	for tile: Vector2i in groups.values():
		# Sorting vectors is much faster than sorting with a function.
		var nearest: Array[Vector2i] = []
		for building: PlacedBuilding in targets:
			nearest.append(Vector2i(building.tile.distance_squared_to(tile), building.id))
		nearest.sort()
		for entry: Vector2i in nearest.slice(0, per_group):
			_goals[entry.y] = true


## Whether mites want to break it. Buildings that only keep items are left alone.
static func is_target(machine: MachineState) -> bool:
	return not machine.is_storage() and not machine.building.is_broken()


func _work(most: int) -> void:
	for index: int in most:
		if _open.is_empty():
			return
		var cost: int = _open.keys().min()
		var tile: Vector2i = _open[cost].pop_back()
		if _open[cost].is_empty():
			_open.erase(cost)
		if _new_steps.has(tile) or cost > _costs[tile]:
			continue
		# Goals lead nowhere, which NOWHERE says.
		_new_steps[tile] = _came_from.get(tile, Enemy.NOWHERE)
		_expand(tile, cost)


## From here to the tiles around it, against the direction of walking.
func _expand(tile: Vector2i, cost: int) -> void:
	var entry: int = _entries[tile]
	var free: Array[Vector2i] = []
	for direction: Vector2i in Grid.DIRECTIONS:
		var near: Vector2i = tile + direction
		var near_entry: int = _get_entry(near)
		if near_entry == 0:
			free.append(direction)
		if near_entry != BLOCKED:
			_open_tile(near, tile, cost + entry + STRAIGHT)
	for x: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		for y: Vector2i in [Vector2i.UP, Vector2i.DOWN]:
			# No cutting corners, neither of buildings nor of trees.
			if entry == 0 and free.has(x) and free.has(y) and _get_entry(tile + x + y) == 0:
				_open_tile(tile + x + y, tile, cost + DIAGONAL)


func _open_tile(tile: Vector2i, from: Vector2i, cost: int) -> void:
	if cost < _costs.get(tile, cost + 1):
		_costs[tile] = cost
		_came_from[tile] = from
		if not _open.has(cost):
			_open[cost] = []
		_open[cost].append(tile)


func _get_entry(tile: Vector2i) -> int:
	if _entries.has(tile):
		return _entries[tile]
	var entry: int = 0
	var building: PlacedBuilding = _buildings.get_at(tile)
	if building != null:
		if building.definition.solid:
			entry = THROUGH_BROKEN if building.is_broken() else THROUGH_BUILDING
	elif not _path_finder.is_free(tile):
		entry = BLOCKED
	_entries[tile] = entry
	return entry
