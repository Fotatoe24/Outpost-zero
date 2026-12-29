class_name Diagnostics
extends RefCounted
## Explains the simulation in numbers and plain words. Only reads it.

## A machine below this share of its maximum counts as slow.
const SLOW_BELOW := 0.95
## Stops shorter than this many game seconds are not reported.
const STOP_DELAY_SECONDS := 1.0


## Cycles the machine could complete per minute.
static func get_max_cycles(machine: MachineState) -> float:
	return 60.0 * Simulation.TICKS_PER_SECOND / machine.duration


## Cycles per minute in the measured time. Recipes that take longer than that are
## counted by the time they worked, or else the rate would jump up and down.
static func get_cycles(machine: MachineState) -> float:
	if _is_long(machine):
		return float(machine.history.get_total(MachineState.BUSY)) / machine.duration
	return machine.history.get_total(MachineState.CYCLES)


## Share of the measured time spent working, from 0 to 1.
static func get_busy_share(machine: MachineState) -> float:
	var ticks: int = machine.history.seconds * Simulation.TICKS_PER_SECOND
	return float(machine.history.get_total(MachineState.BUSY)) / ticks if ticks > 0 else 0.0


## Whether to report a machine as stopped. One that waits for input between
## items is only slow, so it must have finished nothing in the last minute.
static func is_stopped(machine: MachineState) -> bool:
	if machine.stopped_ticks < STOP_DELAY_SECONDS * Simulation.TICKS_PER_SECOND:
		return false
	return machine.status != MachineState.Status.NO_INPUT or not _has_worked(machine)


## Items that some machine can make or use, in display order.
static func get_machine_items() -> Array[ItemDefinition]:
	var ids: Array[StringName] = []
	for deposit: DepositDefinition in DepositCatalog.get_all():
		ids.append(deposit.item_id)
	for building: BuildingDefinition in BuildingCatalog.get_all():
		if building.recipe != null:
			ids.append_array(building.recipe.inputs.keys())
			ids.append_array(building.recipe.outputs.keys())
	return ItemCatalog.get_all().filter(func(item: ItemDefinition) -> bool: return ids.has(item.id))


## Amount of an item all current machines made in the last minute.
static func get_total_made(simulation: Simulation, item_id: StringName) -> float:
	var total: float = 0.0
	for machine: MachineState in simulation.machines.values():
		total += get_cycles(machine) * machine.produces.get(item_id, 0)
	return total


## Amount of an item all current machines used in the last minute.
static func get_total_used(simulation: Simulation, item_id: StringName) -> float:
	var total: float = 0.0
	for machine: MachineState in simulation.machines.values():
		total += get_cycles(machine) * machine.consumes.get(item_id, 0)
	return total


## Seconds measured by the machine that has been measured longest.
static func get_measured_seconds(simulation: Simulation) -> int:
	var seconds: int = 0
	for machine: MachineState in simulation.machines.values():
		seconds = maxi(seconds, machine.history.seconds)
	return seconds


static func get_stopped_machines(simulation: Simulation) -> Array[MachineState]:
	var stopped: Array[MachineState] = []
	for machine: MachineState in simulation.machines.values():
		if is_stopped(machine):
			stopped.append(machine)
	return stopped


## Why a machine is stopped or slow. Empty if there is nothing to explain.
static func explain(simulation: Simulation, machine: MachineState) -> String:
	match machine.status:
		MachineState.Status.NO_DEPOSIT:
			return "No deposit: a drill must stand on iron or coal"
		MachineState.Status.NO_POWER:
			return _explain_no_power(simulation, machine)
		MachineState.Status.NO_INPUT:
			return _explain_no_input(machine)
		MachineState.Status.OUTPUT_FULL:
			return _explain_output_full(machine)
		MachineState.Status.WORKING:
			return _explain_slow(machine)
	return ""


## How many minutes a shelter's supplies of an item last while awake.
static func get_supply_minutes(simulation: Simulation, shelter: MachineState, item: ItemDefinition) -> float:
	var settings: SurvivalSettings = simulation.survival_settings
	var seconds: float = item.food / 100.0 * settings.food_seconds + item.water / 100.0 * settings.water_seconds
	return shelter.input.get_count(item.id) * seconds / 60.0


## Formats a rate without needless decimals.
static func format_rate(per_minute: float) -> String:
	return "%s/min" % String.num(per_minute, 1).trim_suffix(".0")


static func _explain_no_power(simulation: Simulation, machine: MachineState) -> String:
	var network: PowerSolver.Network = simulation.get_reachable_network(machine)
	if network != null:
		return "No power: network needs %d kW, has %d kW" % [network.needed_kw, network.capacity_kw]
	for other: MachineState in simulation.machines.values():
		if other.is_generator() and PowerSolver.get_range(other).intersects(machine.building.get_footprint()):
			return "No power: the generator in range has no coal"
	return "No power: no generator in range"


static func _explain_no_input(machine: MachineState) -> String:
	var item_id: StringName = _get_scarcest_input(machine)
	var needed: float = machine.consumes[item_id] * get_max_cycles(machine)
	var text: String = "Waiting for %s" % _get_item_name(item_id)
	if _is_long(machine) or not machine.history.is_complete():
		return "%s: needs %s" % [text, format_rate(needed)]
	var getting: int = machine.history.get_total(MachineState.get_delivery_key(item_id))
	if getting >= needed:
		return text
	return "%s: getting %s, needs %s" % [text, format_rate(getting) if getting > 0 else "none", format_rate(needed)]


## The input a machine has too little of, or else the one delivered slowest.
static func _get_scarcest_input(machine: MachineState) -> StringName:
	var scarcest: StringName
	var lowest: float = INF
	for item_id: StringName in machine.consumes:
		if machine.input.get_count(item_id) < machine.consumes[item_id]:
			return item_id
		var delivered: int = machine.history.get_total(MachineState.get_delivery_key(item_id))
		var share: float = float(delivered) / machine.consumes[item_id]
		if share < lowest:
			lowest = share
			scarcest = item_id
	return scarcest


static func _explain_output_full(machine: MachineState) -> String:
	var item_name: String = _get_item_name(machine.produces.keys()[0])
	if _has_worked(machine):
		return "Output full: %s isn't being taken away fast enough" % item_name
	return "Output full: nothing is taking %s away" % item_name


## Names what stopped a working machine most in the measured time.
static func _explain_slow(machine: MachineState) -> String:
	if get_busy_share(machine) >= SLOW_BELOW:
		return ""
	var worst := MachineState.Status.WORKING
	var most_ticks: int = 0
	for status: MachineState.Status in MachineState.PROBLEMS:
		var ticks: int = machine.history.get_total(MachineState.get_stop_key(status))
		if ticks > most_ticks:
			most_ticks = ticks
			worst = status
	if most_ticks < STOP_DELAY_SECONDS * Simulation.TICKS_PER_SECOND:
		return ""
	var duration: String = "%d of the last %d seconds" % [
		roundi(float(most_ticks) / Simulation.TICKS_PER_SECOND), machine.history.seconds
	]
	match worst:
		MachineState.Status.NO_INPUT:
			return _explain_no_input(machine)
		MachineState.Status.NO_POWER:
			return "Slow: had no power for %s" % duration
		MachineState.Status.OUTPUT_FULL:
			return "Slow: output was full for %s" % duration
	return ""


## Whether one cycle takes longer than the time that is measured.
static func _is_long(machine: MachineState) -> bool:
	return machine.duration > RateHistory.WINDOW_SECONDS * Simulation.TICKS_PER_SECOND


## Whether it completed something in the measured time, or was busy with it.
static func _has_worked(machine: MachineState) -> bool:
	return machine.history.has_any(MachineState.BUSY if _is_long(machine) else MachineState.CYCLES)


static func _get_item_name(item_id: StringName) -> String:
	return ItemCatalog.find(item_id).display_name.to_lower()
