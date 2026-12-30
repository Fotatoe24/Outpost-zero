class_name Sensors
extends RefCounted
## Sensors watch one item in a building near them, and switch machines on and off.
## Without power they leave their machines as they are.

## The sensor turned the machine on or off.
signal switched(machine: MachineState)

## Why a sensor can't watch or switch a building.
enum Problem { NONE, NO_ITEMS, TOO_FAR, NO_MACHINE, TAKEN }

## Building ID -> state, only of sensors, in ID order.
var _sensors: Dictionary[int, MachineState] = {}
var _machines: Dictionary[int, MachineState]


func _init(machines: Dictionary[int, MachineState]) -> void:
	_machines = machines


func add(sensor: MachineState) -> void:
	_sensors[sensor.building.id] = sensor


## Call when any building is gone.
func remove(id: int) -> void:
	_sensors.erase(id)
	for machine: MachineState in _sensors.values():
		machine.sensor.machines.erase(id)
		if machine.sensor.watched == id:
			machine.sensor.watched = SensorState.NOTHING


## Call in every tick, once it is known which sensors have power.
func tick() -> void:
	for machine: MachineState in _sensors.values():
		if machine.status != MachineState.Status.WORKING:
			continue
		var count: int = get_count(machine)
		if count < machine.sensor.low:
			_switch(machine.sensor, true)
		elif count > machine.sensor.high:
			_switch(machine.sensor, false)


func _switch(sensor: SensorState, is_on: bool) -> void:
	for id: int in sensor.machines:
		if _machines[id].is_on != is_on:
			_machines[id].is_on = is_on
			switched.emit(_machines[id])


## How many of its item are in the building it watches, wherever inside.
func get_count(machine: MachineState) -> int:
	var watched: MachineState = _machines.get(machine.sensor.watched)
	if watched == null:
		return 0
	var count: int = watched.input.get_count(machine.sensor.item_id)
	return count if watched.is_storage() else count + watched.output.get_count(machine.sensor.item_id)


## The sensor that switches a machine, or null.
func get_sensor_of(id: int) -> MachineState:
	for machine: MachineState in _sensors.values():
		if machine.sensor.machines.has(id):
			return machine
	return null


func get_watch_problem(machine: MachineState, building: PlacedBuilding) -> Problem:
	if not _machines.has(building.id) or get_items(_machines[building.id]).is_empty():
		return Problem.NO_ITEMS
	return Problem.NONE if _is_in_range(machine, building) else Problem.TOO_FAR


## Only one sensor can switch a machine, so that they never disagree.
func get_switch_problem(machine: MachineState, building: PlacedBuilding) -> Problem:
	if not _machines.has(building.id) or _machines[building.id].is_storage() or _machines[building.id].sensor != null:
		return Problem.NO_MACHINE
	if not _is_in_range(machine, building):
		return Problem.TOO_FAR
	var other: MachineState = get_sensor_of(building.id)
	return Problem.TAKEN if other != null and other != machine else Problem.NONE


## Items that belong in a building, in the order of the catalog. For most storage
## that is every item, without gear.
static func get_items(machine: MachineState) -> Array[StringName]:
	var ids: Array[StringName] = []
	for item: ItemDefinition in ItemCatalog.get_all():
		if machine.can_hold(item.id) and not (machine.is_storage() and item.is_rare()) or machine.produces.has(item.id):
			ids.append(item.id)
	return ids


## Keeps the item if it can be in there, too, and takes the only one there is.
func watch(machine: MachineState, building: PlacedBuilding) -> void:
	if get_watch_problem(machine, building) != Problem.NONE:
		return
	machine.sensor.watched = building.id
	var items: Array[StringName] = get_items(_machines[building.id])
	if not items.has(machine.sensor.item_id):
		machine.sensor.item_id = items[0] if items.size() == 1 else &""


## Adds a machine to those it switches, or takes it away again.
func toggle(machine: MachineState, building: PlacedBuilding) -> void:
	if machine.sensor.machines.has(building.id):
		machine.sensor.machines.erase(building.id)
	elif get_switch_problem(machine, building) == Problem.NONE:
		machine.sensor.machines.append(building.id)


## Changing one moves the other out of its way.
func set_low(machine: MachineState, amount: int) -> void:
	machine.sensor.low = clampi(amount, 0, machine.definition.sensor_most)
	machine.sensor.high = maxi(machine.sensor.high, machine.sensor.low)


func set_high(machine: MachineState, amount: int) -> void:
	machine.sensor.high = clampi(amount, 0, machine.definition.sensor_most)
	machine.sensor.low = mini(machine.sensor.low, machine.sensor.high)


## Takes over what was set at another sensor, without what this one can't reach or
## what others switch.
func apply(machine: MachineState, settings: SensorState) -> void:
	var sensor: SensorState = machine.sensor
	sensor.low = settings.low
	sensor.high = settings.high
	sensor.item_id = settings.item_id
	sensor.watched = SensorState.NOTHING
	sensor.machines.clear()
	if _machines.has(settings.watched):
		watch(machine, _machines[settings.watched].building)
	for id: int in settings.machines:
		if _machines.has(id):
			toggle(machine, _machines[id].building)


## Whether every loaded sensor only refers to buildings that fit.
func is_valid() -> bool:
	var seen: Dictionary[int, bool] = {}
	for machine: MachineState in _sensors.values():
		if machine.sensor.watched != SensorState.NOTHING and not _machines.has(machine.sensor.watched):
			return false
		for id: int in machine.sensor.machines:
			if not _machines.has(id) or _machines[id].is_storage() or _machines[id].sensor != null or seen.has(id):
				return false
			seen[id] = true
	return true


static func _is_in_range(machine: MachineState, building: PlacedBuilding) -> bool:
	var area: Rect2i = machine.building.get_footprint().grow(machine.definition.sensor_range)
	return area.intersects(building.get_footprint())
