class_name Depots
extends RefCounted
## Garages and loading docks, and what they do with the vehicles parked there.


## What a garage does next.
class Task:
	var vehicle: Vehicle
	## Null to fill the tank.
	var part: VehiclePart


var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
var _vehicles: Vehicles
## IDs, in the order they were built.
var _garages: Dictionary[int, bool] = {}
var _docks: Dictionary[int, bool] = {}
## Garage ID -> what it does. Only those with something to do.
var _tasks: Dictionary[int, Task] = {}


func _init(buildings: BuildingData, machines: Dictionary[int, MachineState], vehicles: Vehicles) -> void:
	_buildings = buildings
	_machines = machines
	_vehicles = vehicles
	_buildings.building_added.connect(_on_building_added)
	_buildings.building_removed.connect(_on_building_removed)


## Every loading dock.
func get_docks() -> Array[MachineState]:
	var docks: Array[MachineState] = []
	for id: int in _docks:
		docks.append(_machines[id])
	return docks


## The smallest number no dock has.
func get_free_number() -> int:
	var number: int = 1
	var taken: Array = get_docks().map(func(machine: MachineState) -> int: return machine.dock.number)
	while taken.has(number):
		number += 1
	return number


## What a garage works on now, or null.
func get_task(garage: MachineState) -> Task:
	return _tasks.get(garage.building.id)


## Moves the items of docks, and finds out what garages have to do. Call in every
## tick, before the machines work.
func tick() -> void:
	for id: int in _docks:
		_tick_dock(_machines[id])
	# Two garages never work on the same vehicle.
	var taken: Dictionary[Vehicle, bool] = {}
	for id: int in _garages:
		_choose_task(_machines[id], taken)


## Call when a garage has completed a cycle, which used up what it needed. Returns
## whether a wreck can drive now.
func act(garage: MachineState) -> bool:
	var task: Task = get_task(garage)
	if task.part == null:
		task.vehicle.fuel += garage.consumes[DockState.FUEL]
		return false
	var was_wreck: bool = task.vehicle.is_wreck()
	task.vehicle.set_part(task.part.id, Vehicle.FULL)
	return was_wreck and not task.vehicle.is_wreck()


func _tick_dock(machine: MachineState) -> void:
	var dock: DockState = machine.dock
	dock.wait_ticks = maxi(dock.wait_ticks - 1, 0)
	dock.vehicle = null if machine.building.is_broken() else _find_at_dock(machine)
	if dock.vehicle == null or dock.wait_ticks > 0:
		return
	if _move_one(machine, dock.vehicle):
		dock.wait_ticks = maxi(roundi(machine.definition.transfer_seconds * Simulation.TICKS_PER_SECOND), 1)
		if dock.vehicle.route != null:
			dock.vehicle.route.wait_ticks = 0


## Fills the tank first. Returns whether there was anything to move.
func _move_one(machine: MachineState, vehicle: Vehicle) -> bool:
	var inside: Inventory = machine.input
	if _vehicles.refuel(vehicle, inside, 1) > 0:
		return true
	var from: Inventory = inside if machine.dock.is_loading else vehicle.cargo
	var to: Inventory = vehicle.cargo if machine.dock.is_loading else inside
	for item_id: StringName in from.get_item_ids():
		if machine.dock.is_wanted(item_id) and to.has_space_for_item(item_id):
			from.move_to(to, item_id, 1)
			return true
	return false


## An automatic truck that came for this dock, or else the nearest vehicle.
func _find_at_dock(machine: MachineState) -> Vehicle:
	for vehicle: Vehicle in _vehicles.get_all():
		if vehicle.route != null and vehicle.route.at == machine.building.id:
			return vehicle
	for vehicle: Vehicle in _get_parked(machine.building):
		if vehicle.route == null:
			return vehicle
	return null


## Those that stand still near a building, the nearest first.
func _get_parked(building: PlacedBuilding) -> Array[Vehicle]:
	var parked: Array[Vehicle] = []
	var distances: Dictionary[Vehicle, float] = {}
	for vehicle: Vehicle in _vehicles.get_all():
		var distance: float = Grid.get_distance(vehicle.position, building.get_footprint()) - vehicle.definition.radius
		if vehicle.speed == 0.0 and distance <= building.definition.vehicle_reach:
			parked.append(vehicle)
			distances[vehicle] = distance
	parked.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return distances[a] < distances[b])
	return parked


## The first thing it has the items for, or else the first one it lacks them for.
func _choose_task(garage: MachineState, taken: Dictionary[Vehicle, bool]) -> void:
	var before: Task = get_task(garage)
	var chosen: Task = null
	var needs: Dictionary[StringName, int] = {}
	for vehicle: Vehicle in _get_parked(garage.building) if garage.is_on and not garage.building.is_broken() else []:
		if taken.has(vehicle):
			continue
		for part: VehiclePart in _get_bad_parts(vehicle):
			var has_item: bool = garage.input.get_count(part.item.id) > 0
			if has_item or chosen == null:
				chosen = _create_task(vehicle, part)
				needs = {part.item.id: 1}
			if has_item:
				break
		if chosen != null and garage.input.get_count(needs.keys()[0]) > 0:
			break
		var fuel: int = mini(mini(garage.input.get_count(DockState.FUEL), vehicle.get_fuel_room()), _vehicles.settings.garage_fuel)
		# It only waits for some if the tank is empty.
		if fuel > 0 or (chosen == null and vehicle.fuel < 1.0 and vehicle.get_fuel_room() > 0):
			chosen = _create_task(vehicle, null)
			needs = {DockState.FUEL: maxi(fuel, 1)}
			if fuel > 0:
				break
	garage.has_task = chosen != null
	garage.consumes = needs
	if chosen == null:
		garage.progress = 0
		_tasks.erase(garage.building.id)
		return
	taken[chosen.vehicle] = true
	if before != null and before.vehicle == chosen.vehicle and before.part == chosen.part:
		return
	if before != null:
		garage.progress = 0
	_tasks[garage.building.id] = chosen


## Missing ones first, then those worn enough to replace.
func _get_bad_parts(vehicle: Vehicle) -> Array[VehiclePart]:
	var bad: Array[VehiclePart] = vehicle.get_missing_parts()
	for part: VehiclePart in _vehicles.settings.parts:
		if vehicle.has_part(part.id) and vehicle.get_condition(part.id) < _vehicles.settings.garage_replaces_below:
			bad.append(part)
	return bad


static func _create_task(vehicle: Vehicle, part: VehiclePart) -> Task:
	var task := Task.new()
	task.vehicle = vehicle
	task.part = part
	return task


func _on_building_added(building: PlacedBuilding) -> void:
	if building.definition.is_garage():
		_garages[building.id] = true
	if building.definition.is_dock():
		_docks[building.id] = true


func _on_building_removed(building: PlacedBuilding) -> void:
	_garages.erase(building.id)
	_docks.erase(building.id)
	_tasks.erase(building.id)
