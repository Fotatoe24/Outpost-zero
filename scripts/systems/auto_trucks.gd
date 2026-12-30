class_name AutoTrucks
extends RefCounted
## Drives automatic trucks between two loading docks, also in unloaded chunks.
## Their cargo only ever changes at docks and by hand.

## It can't go on, for one of PROBLEMS. Emitted once each time.
signal stopped(vehicle: Vehicle, problem: StringName)

const NO_ROUTE := &"no_route"
const WRONG_DOCKS := &"wrong_docks"
const LOADING := &"loading"
const NO_ITEMS := &"no_items"
const UNLOADING := &"unloading"
const NO_ROOM := &"no_room"
const WRONG_ITEMS := &"wrong_items"
const DOCK_BROKEN := &"dock_broken"
const PLANNING := &"planning"
const DRIVING := &"driving"
const NO_FUEL := &"no_fuel"
const NO_PATH := &"no_path"
const DOCK_TAKEN := &"dock_taken"
const IN_THE_WAY := &"in_the_way"

## The player has to do something about these.
const PROBLEMS: Array[StringName] = [
	NO_ROUTE, WRONG_DOCKS, WRONG_ITEMS, DOCK_BROKEN, NO_FUEL, NO_PATH, DOCK_TAKEN
]
## Around the truck, where its way can start, in tiles.
const START_REACH := 2
const CHECK_STEP := 0.1

var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
var _vehicles: Vehicles
var _path_finder: PathFinder
var _exploration: Exploration


func _init(
	buildings: BuildingData, machines: Dictionary[int, MachineState], vehicles: Vehicles, path_finder: PathFinder,
	exploration: Exploration
) -> void:
	_buildings = buildings
	_machines = machines
	_vehicles = vehicles
	_path_finder = path_finder
	_exploration = exploration
	_buildings.building_removed.connect(_on_building_removed)


## Call in every tick, before the docks work.
func tick() -> void:
	for vehicle: Vehicle in _vehicles.get_all():
		if vehicle.route != null:
			vehicle.last_position = vehicle.position
			vehicle.speed = 0.0
			_tick_truck(vehicle)


## Docks are IDs, or TruckRoute.NOWHERE.
func set_route(vehicle: Vehicle, from: int, to: int) -> void:
	vehicle.route.from = from
	vehicle.route.to = to
	vehicle.route.goal = TruckRoute.NOWHERE
	vehicle.route.announced = &""
	vehicle.route.lose_path()


static func has_problem(vehicle: Vehicle) -> bool:
	return vehicle.route != null and PROBLEMS.has(vehicle.route.status)


## Whether every dock of a loaded route exists.
func are_routes_valid() -> bool:
	return _vehicles.get_all().all(func(vehicle: Vehicle) -> bool:
		return vehicle.route == null or [vehicle.route.from, vehicle.route.to, vehicle.route.at, vehicle.route.goal].all(
			func(id: int) -> bool: return id == TruckRoute.NOWHERE or _is_dock(id)))


func _tick_truck(vehicle: Vehicle) -> void:
	var route: TruckRoute = vehicle.route
	if route.from == TruckRoute.NOWHERE or route.to == TruckRoute.NOWHERE:
		_set_status(vehicle, NO_ROUTE)
		return
	if not _machines[route.from].dock.is_loading or _machines[route.to].dock.is_loading:
		_set_status(vehicle, WRONG_DOCKS)
		return
	if route.goal != route.from and route.goal != route.to:
		route.goal = route.to if vehicle.cargo.get_total() > 0 else route.from
		route.lose_path()
	if route.at == route.goal:
		if not (_is_loaded(vehicle) if route.at == route.from else _is_unloaded(vehicle)):
			return
		route.goal = route.to if route.at == route.from else route.from
		route.lose_path()
	if vehicle.fuel <= 0.0:
		_set_status(vehicle, NO_FUEL)
	elif route.has_path or _find_path(vehicle):
		_drive(vehicle)


## Leaves when it is full, or nothing more came for a while.
func _is_loaded(vehicle: Vehicle) -> bool:
	var machine: MachineState = _machines[vehicle.route.at]
	if machine.building.is_broken():
		_set_status(vehicle, DOCK_BROKEN)
		return false
	vehicle.route.wait_ticks += 1
	if vehicle.cargo.get_total() > 0:
		var filter: StringName = machine.dock.filter
		if not filter.is_empty() and not vehicle.cargo.has_space_for_item(filter):
			return true
		if vehicle.route.wait_ticks >= _to_ticks(_vehicles.settings.truck_patience_seconds):
			return true
	_set_status(vehicle, LOADING if vehicle.route.wait_ticks <= Simulation.TICKS_PER_SECOND else NO_ITEMS)
	return false


func _is_unloaded(vehicle: Vehicle) -> bool:
	var machine: MachineState = _machines[vehicle.route.at]
	if vehicle.cargo.get_total() == 0:
		return true
	vehicle.route.wait_ticks += 1
	if machine.building.is_broken():
		_set_status(vehicle, DOCK_BROKEN)
	elif not vehicle.cargo.get_item_ids().any(machine.dock.is_wanted):
		_set_status(vehicle, WRONG_ITEMS)
	else:
		_set_status(vehicle, UNLOADING if vehicle.route.wait_ticks <= Simulation.TICKS_PER_SECOND else NO_ROOM)
	return false


## Returns whether it has one now. The search goes on over several ticks.
func _find_path(vehicle: Vehicle) -> bool:
	var route: TruckRoute = vehicle.route
	if route.retry_ticks > 0:
		route.retry_ticks -= 1
		return false
	if route.search == null:
		var goal: Vector2i = _machines[route.goal].building.get_footprint().get_center()
		var obstacles: Dictionary[Vector2, float] = _get_obstacles(vehicle, route.avoids_all)
		for place: Vector2 in obstacles:
			if place.distance_to(goal) < obstacles[place]:
				_give_up(vehicle, DOCK_TAKEN)
				return false
		var start: Vector2i = _find_start(vehicle)
		if start == Vehicles.NO_PLACE:
			_give_up(vehicle, NO_PATH)
			return false
		route.search = RouteSearch.new(start, goal, _vehicles.settings.most_route_tiles, _is_closed, obstacles)
	match route.search.run(_vehicles.settings.route_tiles_per_tick):
		RouteSearch.State.FAILED:
			_give_up(vehicle, NO_PATH)
		RouteSearch.State.FOUND:
			route.path = route.search.get_path()
			route.has_path = true
			route.search = null
			route.avoids_all = false
			route.wait_ticks = 0
		RouteSearch.State.SEARCHING when not has_problem(vehicle):
			_set_status(vehicle, PLANNING)
	return route.has_path


func _give_up(vehicle: Vehicle, problem: StringName) -> void:
	vehicle.route.lose_path()
	vehicle.route.avoids_all = false
	vehicle.route.retry_ticks = _to_ticks(_vehicles.settings.truck_retry_seconds)
	_set_status(vehicle, problem)


func _drive(vehicle: Vehicle) -> void:
	var route: TruckRoute = vehicle.route
	if route.at != TruckRoute.NOWHERE and vehicle.fuel < _get_fuel_needed(vehicle):
		# Better here than somewhere on the way.
		_set_status(vehicle, NO_FUEL)
		return
	var region: RegionDefinition = _buildings.world_data.get_region(vehicle.get_tile())
	var top: float = vehicle.get_top_speed(region, _path_finder.is_on_road(vehicle.get_tile()))
	var left_over: float = top / Simulation.TICKS_PER_SECOND
	while left_over > 0.0 and not route.path.is_empty():
		var next := Vector2(route.path[0])
		var distance: float = vehicle.position.distance_to(next)
		if distance > 0.0:
			if not _is_step_free(vehicle, next):
				# Something was built or grew there.
				route.lose_path()
				return
			if _is_anyone_ahead(vehicle, next):
				_wait_for_way(vehicle)
				return
			vehicle.heading = wrapf((next - vehicle.position).angle() + PI / 4.0, 0.0, TAU)
			vehicle.position = vehicle.position.move_toward(next, left_over)
			var moved: float = minf(distance, left_over)
			vehicle.fuel = maxf(vehicle.fuel - moved * vehicle.get_fuel_use(), 0.0)
			vehicle.speed = top
			route.at = TruckRoute.NOWHERE
			left_over -= moved
		if vehicle.position == next:
			route.path.pop_front()
	route.wait_ticks = 0
	_set_status(vehicle, DRIVING)
	if route.path.is_empty():
		route.at = route.goal
		route.has_path = false
		vehicle.speed = 0.0


## Another vehicle may drive on. If it doesn't, a way around it is needed.
func _wait_for_way(vehicle: Vehicle) -> void:
	_set_status(vehicle, IN_THE_WAY)
	vehicle.route.wait_ticks += 1
	if vehicle.route.wait_ticks >= _to_ticks(_vehicles.settings.truck_yield_seconds):
		vehicle.route.lose_path()
		vehicle.route.avoids_all = true


## For the way ahead, and from where it is loaded for the way back, too. Never more
## than the tank holds.
func _get_fuel_needed(vehicle: Vehicle) -> float:
	var ways: int = 2 if vehicle.route.at == vehicle.route.from else 1
	var needed: float = 0.0
	var last: Vector2 = vehicle.position
	for corner: Vector2i in vehicle.route.path:
		needed += last.distance_to(corner)
		last = corner
	return minf(needed * ways * vehicle.get_fuel_use(), vehicle.definition.fuel_capacity - 1.0)


## The nearest corner it can get to straight, without touching anything solid.
func _find_start(vehicle: Vehicle) -> Vector2i:
	var middle := Vector2i(vehicle.position.round())
	var best: Vector2i = Vehicles.NO_PLACE
	for corner: Vector2i in Grid.get_footprint_tiles(Rect2i(middle, Vector2i.ONE).grow(START_REACH)):
		var distance: float = vehicle.position.distance_to(corner)
		if best == Vehicles.NO_PLACE or distance < vehicle.position.distance_to(best):
			if _is_corner_free(corner) and _is_way_clear(vehicle, corner):
				best = corner
	return best


func _is_way_clear(vehicle: Vehicle, to: Vector2) -> bool:
	var steps: int = maxi(ceili(vehicle.position.distance_to(to) / CHECK_STEP), 1)
	for index: int in range(1, steps + 1):
		if not _vehicles.is_clear(vehicle.position.lerp(to, float(index) / steps), vehicle.definition.radius):
			return false
	return true


## Looks at the ground again, because it can change on the way. The first step may
## start anywhere.
func _is_step_free(vehicle: Vehicle, next: Vector2) -> bool:
	var corner := Vector2i(next)
	var from := Vector2i(vehicle.position.round())
	if not _is_corner_free(corner):
		return false
	return from.x == corner.x or from.y == corner.y or (
		_is_corner_free(Vector2i(from.x, corner.y)) and _is_corner_free(Vector2i(corner.x, from.y))
	) or _is_way_clear(vehicle, next)


func _is_corner_free(corner: Vector2i) -> bool:
	return not [corner, corner + Vector2i.LEFT, corner + Vector2i.UP, corner - Vector2i.ONE].any(_is_closed)


## It only drives where the player has been.
func _is_closed(tile: Vector2i) -> bool:
	return not _exploration.is_explored(tile) or _path_finder.is_closed_to_vehicles(tile)


## Automatic trucks make room for each other, or else they could block one another
## for good.
func _is_anyone_ahead(vehicle: Vehicle, next: Vector2) -> bool:
	return _vehicles.get_all().any(func(other: Vehicle) -> bool:
		var distance: float = other.position.distance_to(next)
		return other.route == null and distance < _get_gap(vehicle, other) and distance < other.position.distance_to(vehicle.position))


## Position of other vehicles -> how far away to stay.
func _get_obstacles(vehicle: Vehicle, with_moving: bool) -> Dictionary[Vector2, float]:
	var obstacles: Dictionary[Vector2, float] = {}
	for other: Vehicle in _vehicles.get_all():
		if other.route == null and (with_moving or other != _vehicles.driven):
			obstacles[other.position] = _get_gap(vehicle, other)
	return obstacles


static func _get_gap(vehicle: Vehicle, other: Vehicle) -> float:
	return vehicle.definition.radius + other.definition.radius


func _set_status(vehicle: Vehicle, status: StringName) -> void:
	vehicle.route.status = status
	if not PROBLEMS.has(status):
		if status != PLANNING:
			vehicle.route.announced = &""
	elif vehicle.route.announced != status:
		vehicle.route.announced = status
		stopped.emit(vehicle, status)


func _is_dock(id: int) -> bool:
	return _machines.has(id) and _machines[id].dock != null


func _on_building_removed(building: PlacedBuilding) -> void:
	if building.definition.is_dock():
		for vehicle: Vehicle in _vehicles.get_all():
			if vehicle.route != null:
				vehicle.route.forget(building.id)


static func _to_ticks(seconds: float) -> int:
	return roundi(seconds * Simulation.TICKS_PER_SECOND)
