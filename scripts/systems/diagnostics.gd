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


## Cycles per minute of the current recipe in the measured time. Recipes that take longer than that are
## counted by the time they worked, or else the rate would jump up and down.
static func get_cycles(machine: MachineState) -> float:
	if _is_long(machine):
		return float(machine.history.get_total(MachineState.BUSY)) / machine.duration
	if not machine.definition.other_recipes.is_empty():
		return machine.history.get_total(MachineState.get_recipe_key(machine.recipe))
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
	var is_waiting: bool = machine.status in [MachineState.Status.NO_INPUT, MachineState.Status.NOTHING_TO_GATHER]
	return not is_waiting or not _has_worked(machine)


## Items that some machine can make or use, in display order. Without gear
## and vehicle parts, which are only made now and then.
static func get_machine_items() -> Array[ItemDefinition]:
	var ids: Array[StringName] = []
	for deposit: DepositDefinition in DepositCatalog.get_all():
		ids.append(deposit.item_id)
	for building: BuildingDefinition in BuildingCatalog.get_all():
		for recipe: RecipeDefinition in building.get_recipes():
			ids.append_array(recipe.inputs.keys())
			ids.append_array(recipe.outputs.keys())
	return ItemCatalog.get_all().filter(
		func(item: ItemDefinition) -> bool: return not item.is_rare() and ids.has(item.id)
	)


## Amount of an item all current machines made in the last minute.
static func get_total_made(simulation: Simulation, item_id: StringName) -> float:
	var total: float = 0.0
	for machine: MachineState in simulation.machines.values():
		total += _get_rate(machine, item_id, true)
	return total


## Amount of an item all current machines used in the last minute.
static func get_total_used(simulation: Simulation, item_id: StringName) -> float:
	var total: float = 0.0
	for machine: MachineState in simulation.machines.values():
		total += _get_rate(machine, item_id, false)
	return total


## How much a building could gather per minute in the long run with this many
## trees. They take turns, so while one grows back the others are cut.
static func get_gather_rate(
	building: BuildingDefinition, gatherable: GatherableDefinition, count: int, speed: float = 1.0
) -> float:
	var item_seconds: float = building.gather_seconds / speed
	var round_seconds: float = gatherable.return_seconds + gatherable.amount * item_seconds
	return minf(60.0 / item_seconds, 60.0 * count * gatherable.amount / round_seconds)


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
	if machine.is_on and not machine.building.is_broken() and (machine.is_battery() or machine.definition.needs_daylight):
		var problem: String = _explain_unconnected(simulation, machine)
		return problem if not problem.is_empty() else _explain_weather(simulation, machine)
	match machine.status:
		MachineState.Status.NO_DEPOSIT:
			return "No deposit: a drill must stand on a deposit"
		MachineState.Status.NO_POWER:
			return _explain_no_power(simulation, machine)
		MachineState.Status.NO_INPUT:
			return _explain_no_input(machine)
		MachineState.Status.OUTPUT_FULL:
			return _explain_output_full(machine)
		MachineState.Status.NOTHING_TO_GATHER:
			return _explain_nothing_to_gather(machine)
		MachineState.Status.DAMAGED:
			return "Damaged: needs repairs"
		MachineState.Status.WORKING:
			return _explain_slow(machine)
	return ""


## What the player can do about what `explain` says. Empty if that says nothing.
static func get_tip(simulation: Simulation, machine: MachineState) -> String:
	if explain(simulation, machine).is_empty():
		return ""
	if machine.building.is_broken():
		return "hold E beside it with a Mechanical Component"
	if machine.is_battery() or machine.definition.needs_daylight:
		if _explain_unconnected(simulation, machine).is_empty():
			return "add batteries, or a generator with fuel"
		return "place a power pole nearby"
	var problem: MachineState.Status = machine.status
	if problem == MachineState.Status.WORKING:
		problem = _get_worst_stop(machine)
	match problem:
		MachineState.Status.NO_DEPOSIT:
			return "remove it with X and place it on a deposit"
		MachineState.Status.NO_POWER:
			return _get_no_power_tip(simulation, machine)
		MachineState.Status.NO_INPUT:
			return _get_no_input_tip(machine)
		MachineState.Status.OUTPUT_FULL:
			return "click Take all, or lead a conveyor away"
		MachineState.Status.NOTHING_TO_GATHER:
			return "place it where more %ss are in range" % machine.gather_area.definition.display_name.to_lower()
	return ""


## How many minutes a shelter's supplies of an item last while awake.
static func get_supply_minutes(simulation: Simulation, shelter: MachineState, item: ItemDefinition) -> float:
	var settings: SurvivalSettings = simulation.survival_settings
	var seconds: float = item.food / 100.0 * settings.food_seconds + item.water / 100.0 * settings.water_seconds
	return shelter.input.get_count(item.id) * seconds / 60.0


## Formats a rate without needless decimals.
static func format_rate(per_minute: float) -> String:
	return "%s/min" % format_number(per_minute)


static func format_number(number: float) -> String:
	return String.num(number, 1).trim_suffix(".0")


## Names items with their amounts, in small letters.
static func describe_items(amounts: Dictionary[StringName, int]) -> String:
	var parts: Array[String] = []
	for item_id: StringName in amounts:
		parts.append("%s x%d" % [_get_item_name(item_id), amounts[item_id]])
	return ", ".join(parts)


static func _explain_no_power(simulation: Simulation, machine: MachineState) -> String:
	var network: PowerSolver.Network = simulation.get_reachable_network(machine)
	if network != null:
		return "No power: network needs %d kW, has %d kW" % [network.needed_kw, network.get_available_kw()]
	for other: MachineState in simulation.machines.values():
		if other.is_generator() and PowerSolver.get_range(other.building).intersects(machine.building.get_footprint()):
			return "No power: the generator in range %s" % ("has no coal or fuel" if other.is_on else "is off")
	for pole: PlacedBuilding in simulation.get_power_poles():
		if PowerSolver.get_range(pole).intersects(machine.building.get_footprint()):
			return "No power: nothing supplies the pole in range"
	return "No power: no generator in range"


## Solar panels and batteries only work as part of a network that has a range.
static func _explain_unconnected(simulation: Simulation, machine: MachineState) -> String:
	for other: PlacedBuilding in simulation.get_joined_power_buildings(machine.definition, machine.building.get_footprint()):
		if other.definition.power_range > 0:
			return ""
	return "Not connected: needs a generator or power pole nearby"


## Only solar panels get slower.
static func _explain_weather(simulation: Simulation, machine: MachineState) -> String:
	var share: float = simulation.weather.get_solar_share()
	if not machine.definition.needs_daylight or share >= 1.0 or simulation.clock.is_night():
		return ""
	return "%s: solar panels make %d%%" % [simulation.weather.current.definition.display_name, roundi(share * 100.0)]


static func _explain_no_input(machine: MachineState) -> String:
	if machine.definition.acts():
		return "Waiting for %s" % _get_item_name(machine.definition.action_item)
	if machine.definition.is_garage():
		return "Waiting for %s" % _get_item_name(machine.consumes.keys()[0])
	if machine.research != null:
		return "Waiting for %s" % describe_items(machine.research.get_missing_items(machine.research.current))
	var item_id: StringName = _get_scarcest_input(machine)
	var needed: float = machine.consumes[item_id] * get_max_cycles(machine)
	var inputs: Array[StringName] = [item_id]
	if machine.definition.uses_any_recipe:
		inputs.clear()
		for recipe: RecipeDefinition in machine.definition.get_recipes():
			inputs.append_array(recipe.inputs.keys())
	var text: String = "Waiting for %s" % " or ".join(inputs.map(_get_item_name))
	if _is_long(machine) or not machine.history.is_complete():
		return "%s: needs %s" % [text, format_rate(needed)]
	var getting: int = 0
	for input_id: StringName in inputs:
		getting += machine.history.get_total(MachineState.get_delivery_key(input_id))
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


static func _explain_nothing_to_gather(machine: MachineState) -> String:
	var text: String = "No %ss in range" % machine.gather_area.definition.display_name.to_lower()
	var ticks: int = machine.gather_area.get_return_ticks()
	if ticks < 0:
		return text
	return "%s: the next one returns in %d s" % [text, ceili(float(ticks) / Simulation.TICKS_PER_SECOND)]


## Names what stopped a working machine most in the measured time.
static func _explain_slow(machine: MachineState) -> String:
	if machine.definition.acts() or machine.definition.is_garage() or machine.sensor != null or get_busy_share(machine) >= SLOW_BELOW:
		return ""
	var worst: MachineState.Status = _get_worst_stop(machine)
	if worst == MachineState.Status.WORKING:
		return ""
	var most_ticks: int = machine.history.get_total(MachineState.get_stop_key(worst))
	var duration: String = "%d of the last %d seconds" % [
		roundi(float(most_ticks) / Simulation.TICKS_PER_SECOND), machine.history.seconds
	]
	match worst:
		MachineState.Status.NO_INPUT:
			return _explain_no_input(machine) if machine.research == null else ""
		MachineState.Status.NO_POWER:
			return "Slow: had no power for %s" % duration
		MachineState.Status.DAMAGED:
			return "Slow: was damaged for %s" % duration
		MachineState.Status.OUTPUT_FULL:
			return "Slow: output was full for %s" % duration
		MachineState.Status.NOTHING_TO_GATHER:
			return "Slow: all %ss were cut for %s" % [machine.gather_area.definition.display_name.to_lower(), duration]
	return ""


## What stopped a machine most in the measured time, or WORKING if nothing did for
## long enough.
static func _get_worst_stop(machine: MachineState) -> MachineState.Status:
	var worst := MachineState.Status.WORKING
	var most_ticks: int = ceili(STOP_DELAY_SECONDS * Simulation.TICKS_PER_SECOND) - 1
	for status: MachineState.Status in MachineState.PROBLEMS:
		var ticks: int = machine.history.get_total(MachineState.get_stop_key(status))
		if ticks > most_ticks:
			most_ticks = ticks
			worst = status
	return worst


static func _get_no_power_tip(simulation: Simulation, machine: MachineState) -> String:
	if simulation.get_reachable_network(machine) != null:
		return "add a generator, or turn something off"
	var footprint: Rect2i = machine.building.get_footprint()
	for other: MachineState in simulation.machines.values():
		if other.is_generator() and PowerSolver.get_range(other.building).intersects(footprint):
			return "put coal or fuel in the generator" if other.is_on else "switch the generator on"
	for pole: PlacedBuilding in simulation.get_power_poles():
		if PowerSolver.get_range(pole).intersects(footprint):
			return "place a generator near the pole"
	return "place a generator or power pole nearby"


static func _get_no_input_tip(machine: MachineState) -> String:
	if machine.building.is_hand_loaded() or machine.research != null:
		return "click a slot to put items in"
	if machine.definition.acts():
		return "click Fill, or bring %s with a conveyor" % _get_item_name(machine.definition.action_item)
	var item_id: StringName = _get_scarcest_input(machine)
	if machine.definition.is_garage():
		return "click Fill, or bring %s with a conveyor" % _get_item_name(item_id)
	var getting: int = machine.history.get_total(MachineState.get_delivery_key(item_id))
	var needed: float = machine.consumes[item_id] * get_max_cycles(machine)
	if getting == 0 or getting >= needed or _is_long(machine) or not machine.history.is_complete():
		return "click Fill, or bring %s with a conveyor" % _get_item_name(item_id)
	for building: BuildingDefinition in BuildingCatalog.get_all():
		var made: float = _get_normal_rate(building, item_id)
		if made > 0.0:
			var count: int = ceili((needed - getting) / made)
			return "add %d more %s%s" % [count, building.display_name.to_lower(), "" if count == 1 else "s"]
	return "bring more %s" % _get_item_name(item_id)


## How much of an item a building without upgrades makes per minute at most.
static func _get_normal_rate(building: BuildingDefinition, item_id: StringName) -> float:
	if building.is_drill():
		for deposit: DepositDefinition in DepositCatalog.get_all():
			if deposit.item_id == item_id:
				return 60.0 / building.mining_seconds
	for recipe: RecipeDefinition in building.get_recipes():
		if recipe.outputs.has(item_id):
			return 60.0 * recipe.outputs[item_id] / recipe.seconds
	return 0.0


## Amount of an item made or used per minute, over all its recipes.
static func _get_rate(machine: MachineState, item_id: StringName, is_made: bool) -> float:
	if machine.research != null:
		return 0.0 if is_made else float(machine.history.get_total(MachineState.get_delivery_key(item_id)))
	if machine.definition.is_garage():
		# What it uses changes all the time.
		return 0.0
	if machine.definition.other_recipes.is_empty():
		return get_cycles(machine) * (machine.produces if is_made else machine.consumes).get(item_id, 0)
	var total: float = 0.0
	for recipe: RecipeDefinition in machine.definition.get_recipes():
		var amount: int = (recipe.outputs if is_made else recipe.inputs).get(item_id, 0)
		total += amount * (machine.output_factor if is_made else 1) * machine.history.get_total(MachineState.get_recipe_key(recipe))
	return total


## Whether one cycle takes longer than the time that is measured.
static func _is_long(machine: MachineState) -> bool:
	return machine.duration > RateHistory.WINDOW_SECONDS * Simulation.TICKS_PER_SECOND


## Whether it completed something in the measured time, or was busy with it. A
## Research Station that waits for items counts what conveyors bring.
static func _has_worked(machine: MachineState) -> bool:
	if machine.research != null:
		return machine.consumes.keys().any(
			func(item_id: StringName) -> bool:
				return machine.history.has_any(MachineState.get_delivery_key(item_id))
		)
	return machine.history.has_any(MachineState.BUSY if _is_long(machine) else MachineState.CYCLES)


static func _get_item_name(item_id: StringName) -> String:
	return ItemCatalog.find(item_id).display_name.to_lower()
