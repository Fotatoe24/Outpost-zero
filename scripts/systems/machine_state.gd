class_name MachineState
extends RefCounted
## Contents, progress and status of one building that holds items.

## Saved as numbers, so only add new ones at the end.
enum Status {
	IDLE, WORKING, NO_POWER, NO_INPUT, OUTPUT_FULL, NO_DEPOSIT, NOTHING_TO_GATHER, SWITCHED_OFF, LIMIT_REACHED,
	DAMAGED
}

## Statuses that mean something is wrong.
const PROBLEMS: Array[Status] = [
	Status.NO_POWER, Status.NO_INPUT, Status.OUTPUT_FULL, Status.NO_DEPOSIT, Status.NOTHING_TO_GATHER,
	Status.DAMAGED
]
## History keys: ticks spent working, and completed cycles.
const BUSY := &"busy"
const CYCLES := &"cycles"
## For `output_limit`.
const NO_LIMIT := 0

## Used in save files.
const PRIORITY_NAMES: Dictionary[BuildingDefinition.Priority, String] = {
	BuildingDefinition.Priority.HIGH: "high",
	BuildingDefinition.Priority.NORMAL: "normal",
	BuildingDefinition.Priority.LOW: "low",
}

var building: PlacedBuilding
var definition: BuildingDefinition
## Kept because it is asked for all the time.
var _is_storage: bool
var input: Inventory
## The same inventory as `input` for storage buildings.
var output: Inventory
var status: Status = Status.IDLE
## Ticks done in the current cycle. Kept while the machine is stopped.
var progress: int = 0
## Ticks per cycle, or 0 for storage buildings.
var duration: int = 0

## What the player set in the machine's panel.
var is_on: bool = true
var priority: BuildingDefinition.Priority
## Stops while it holds this many products.
var output_limit: int = NO_LIMIT
## The recipe in use. Null for machines without one.
var recipe: RecipeDefinition

## What the products per cycle are multiplied by.
var output_factor: int = 1
## Compared to normal. Only matters for machines that make items.
var speed: float = 1.0
## Batteries: what is stored, in kW times ticks, what it gives (above 0) or takes
## (below 0) now, and whether it ran empty and has to charge first.
var charge: int = 0
var flow_kw: int = 0
var is_recovering: bool = true
## Set if it is a Research Station. Its input is then what the current technology
## has received, which stays there when the building is removed.
var research: Research

## Beacons: whether someone answered. It has nothing left to do then.
var has_called: bool = false
## Beacons: whether damage or an attack only pauses it. Set by Combat.
var is_excused: bool = false

## Turrets, repair stations and garages: whether there is something to shoot at or
## repair. Set by Defenses and Depots. Defenses also sets the column of the sheet and the number of shots so far.
var has_task: bool = false
var aim: int = 0
var shots: int = 0

## Null if it isn't a loading dock.
var dock: DockState
## Null if it isn't a sensor.
var sensor: SensorState

## What it gathers from, or null.
var gather_area: GatherArea
## What a drill stands on. Null for other buildings.
var deposit: DepositDefinition

## Item ID -> how many of the inputs came by conveyor. Those are used up first.
var conveyed_input: Dictionary[StringName, int] = {}
## Whether the inputs used last all came by conveyor.
var was_conveyor_fed: bool = false

## ID of the belt that last took a product, so that belts take turns.
var last_output: int = 0

## What happened in the last minute. Unused for storage buildings.
var history := RateHistory.new()
## Ticks since it last worked or was idle.
var stopped_ticks: int = 0

## Item ID -> amount per cycle.
var consumes: Dictionary[StringName, int] = {}
var produces: Dictionary[StringName, int] = {}

## Problem -> history key, prepared because it is needed every tick.
static var _stop_keys: Dictionary[Status, StringName] = {
	Status.NO_POWER: get_stop_key(Status.NO_POWER),
	Status.NO_INPUT: get_stop_key(Status.NO_INPUT),
	Status.OUTPUT_FULL: get_stop_key(Status.OUTPUT_FULL),
	Status.NO_DEPOSIT: get_stop_key(Status.NO_DEPOSIT),
	Status.NOTHING_TO_GATHER: get_stop_key(Status.NOTHING_TO_GATHER),
	Status.DAMAGED: get_stop_key(Status.DAMAGED),
}


## `p_deposit` is what lies under the building, or null.
func _init(
	p_building: PlacedBuilding, p_deposit: DepositDefinition,
	p_gather_area: GatherArea = null, p_research: Research = null
) -> void:
	building = p_building
	definition = building.definition
	_is_storage = definition.is_storage()
	priority = definition.default_priority
	gather_area = p_gather_area
	if is_storage():
		input = Inventory.new(definition.storage_capacity, definition.supply_capacity)
		output = input
		if definition.is_dock():
			dock = DockState.new()
		return
	input = Inventory.new(definition.input_capacity)
	if definition.is_garage():
		input = Inventory.new(Inventory.UNLIMITED, definition.service_capacity)
	# Any fuel will do, but the inputs of one recipe are all needed.
	input.is_shared = definition.uses_any_recipe
	output = Inventory.new(definition.output_capacity)
	if definition.is_research_station:
		research = p_research
		follow_research()
	elif definition.is_drill():
		deposit = p_deposit
		duration = _get_duration(definition.mining_seconds)
		if deposit != null:
			produces[deposit.item_id] = 1
	elif definition.is_gatherer():
		duration = _get_duration(definition.gather_seconds)
		produces[gather_area.definition.item_id] = 1
	elif definition.recipe != null:
		_use_recipe(definition.recipe)
	elif definition.acts():
		duration = maxi(1, roundi(definition.action_seconds * Simulation.TICKS_PER_SECOND))
		if not definition.action_item.is_empty():
			consumes[definition.action_item] = 1
	elif definition.is_garage():
		duration = maxi(1, roundi(definition.service_seconds * Simulation.TICKS_PER_SECOND))
	elif definition.is_sensor():
		sensor = SensorState.new(definition)
		duration = 1
	else:
		duration = 1


## Starts over with another recipe. The inputs must have been taken out.
func set_recipe(new_recipe: RecipeDefinition) -> void:
	_use_recipe(new_recipe)
	progress = 0
	conveyed_input.clear()


## What the player set, to give it to another machine of the same type.
func get_settings() -> Dictionary:
	var settings: Dictionary = {
		"is_on": is_on, "priority": priority, "output_limit": output_limit, "recipe": recipe if has_recipe_choice() else null
	}
	if dock != null:
		settings["is_loading"] = dock.is_loading
		settings["filter"] = dock.filter
	if sensor != null:
		# A copy, because this one can change.
		settings["sensor"] = SensorState.new(definition)
		settings["sensor"].copy_from(sensor)
	return settings


## Call when the current technology changes.
func follow_research() -> void:
	var technology: TechnologyDefinition = research.current
	input = research.get_items(technology) if technology != null else Inventory.new(0)
	var needed: Dictionary[StringName, int] = {}
	consumes = technology.cost if technology != null else needed
	duration = Research.get_duration(technology) if technology != null else 1
	progress = research.get_ticks(technology) if technology != null else 0


## Those of the research and the weather. The current cycle stays as far as it is.
func set_effects(p_output_factor: int, p_speed: float) -> void:
	if p_output_factor == output_factor and p_speed == speed:
		return
	var share: float = _get_progress_share()
	var used: Dictionary[StringName, int] = _get_inputs_used()
	output_factor = p_output_factor
	speed = p_speed
	if recipe != null:
		_use_recipe(recipe)
	_update_duration(share, used)


## Call after an upgrade. The current cycle stays as far as it is.
func update_duration() -> void:
	_update_duration(_get_progress_share(), _get_inputs_used())


func _get_progress_share() -> float:
	return float(progress) / maxi(duration, 1)


## `share` and `used` are from before the change.
func _update_duration(share: float, used: Dictionary[StringName, int]) -> void:
	if definition.is_drill():
		duration = _get_duration(definition.mining_seconds)
	elif definition.is_gatherer():
		duration = _get_duration(definition.gather_seconds)
	elif recipe != null:
		duration = _get_duration(recipe.seconds)
	progress = mini(int(share * duration), maxi(duration - 1, 0))
	if uses_inputs_gradually():
		_keep_inputs_used(used)


## How much of its inputs this cycle has already used, if it does so gradually.
func _get_inputs_used() -> Dictionary[StringName, int]:
	var used: Dictionary[StringName, int] = {}
	if uses_inputs_gradually():
		for item_id: StringName in consumes:
			used[item_id] = progress * consumes[item_id] / duration
	return used


## So that rounding never uses an item twice or not at all.
func _keep_inputs_used(used: Dictionary[StringName, int]) -> void:
	for item_id: StringName in used:
		var least: int = ceili(float(used[item_id] * duration) / consumes[item_id])
		var most: int = ceili(float((used[item_id] + 1) * duration) / consumes[item_id]) - 1
		progress = clampi(progress, least, most)


## Whether the player can choose what it makes.
func has_recipe_choice() -> bool:
	return not definition.other_recipes.is_empty() and not definition.uses_any_recipe


func is_storage() -> bool:
	return _is_storage


## Whether it supplies power, from fuel or sunlight.
func is_generator() -> bool:
	return definition.power_output_kw > 0 and not is_battery()


func is_battery() -> bool:
	return definition.is_battery()


## In kW times ticks.
func get_charge_capacity() -> int:
	return roundi(definition.power_output_kw * definition.battery_seconds * Simulation.TICKS_PER_SECOND)


## What a battery can give in this tick.
func get_available_kw() -> int:
	return 0 if is_recovering else mini(definition.power_output_kw, charge)


## Gives (above 0) or takes (below 0) power for one tick.
func use_charge(kw: int) -> void:
	flow_kw = kw
	charge -= kw
	if charge <= 0:
		is_recovering = true
	elif charge >= get_charge_capacity() * definition.battery_restart_share:
		is_recovering = false


## What a drone does to a battery.
func drain(amount: int) -> void:
	charge = maxi(charge - amount, 0)
	is_recovering = is_recovering or charge == 0


## Whether its light and warmth are on. Buildings that only keep items always are.
func is_running() -> bool:
	return is_storage() and not building.is_broken() or status == Status.WORKING


func uses_inputs_gradually() -> bool:
	return recipe != null and recipe.uses_inputs_gradually


## Whether it makes items at all. Generators and campfires only burn some.
func has_output() -> bool:
	return not definition.is_garage() and (consumes.is_empty() or not produces.is_empty())


## Whether it makes items that belts can carry away, or unloads some.
func has_products() -> bool:
	if dock != null:
		return not dock.is_loading
	return not is_storage() and not building.is_hand_loaded() and not produces.is_empty()


## Whether a belt can deliver one of this item now.
func accepts(item_id: StringName) -> bool:
	if building.is_hand_loaded() or building.is_broken():
		return false
	if dock != null:
		return dock.accepts(item_id, input, definition.fuel_reserve)
	return (is_storage() or can_use(item_id)) and input.has_space_for_item(item_id)


## Whether an operator can make it faster.
func can_have_operator() -> bool:
	return not is_storage() and research == null and not produces.is_empty() and not definition.is_farm and not definition.is_beacon


## Whether an item belongs inside, even if there is no room now.
func can_hold(item_id: StringName) -> bool:
	if is_storage():
		return input.item_limits.is_empty() or input.item_limits.has(item_id)
	return can_use(item_id)


## Puts in what a worker brings, and returns how many fitted.
func add_by_hand(item_id: StringName, amount: int) -> int:
	var added: int = input.add(item_id, amount)
	if added > 0 and not is_storage():
		history.record(get_delivery_key(item_id), added)
	return added


## Whether an item is an input of the recipe, or of any if it uses them all.
func can_use(item_id: StringName) -> bool:
	if definition.uses_any_recipe:
		return definition.get_recipes().any(
			func(candidate: RecipeDefinition) -> bool: return candidate.inputs.has(item_id)
		)
	if definition.is_garage():
		return definition.service_capacity.has(item_id)
	return consumes.has(item_id)


## What stops the machine, leaving power aside. WORKING means nothing does.
func get_readiness() -> Status:
	if building.is_broken():
		return Status.DAMAGED
	if not is_on:
		return Status.SWITCHED_OFF
	if has_called:
		return Status.IDLE
	if sensor != null:
		return Status.WORKING if sensor.is_ready() else Status.IDLE
	if definition.acts() or definition.is_garage():
		return _get_action_readiness()
	if research != null:
		if research.current == null:
			return Status.IDLE
		return Status.WORKING if research.is_ready() else Status.NO_INPUT
	if definition.uses_any_recipe:
		_find_recipe()
	if definition.is_drill() and produces.is_empty():
		return Status.NO_DEPOSIT
	if output_limit != NO_LIMIT and output.get_total() >= output_limit:
		return Status.LIMIT_REACHED
	var produced: int = 0
	for amount: int in produces.values():
		produced += amount
	if produced > 0 and not output.has_space_for(produced):
		return Status.IDLE if definition.fills_up else Status.OUTPUT_FULL
	if gather_area != null and gather_area.find_next() == null:
		return Status.NOTHING_TO_GATHER
	for item_id: StringName in consumes:
		if input.get_count(item_id) < (1 if uses_inputs_gradually() else consumes[item_id]):
			return Status.IDLE if building.is_hand_loaded() else Status.NO_INPUT
	return Status.WORKING


## Turrets always need ammo and power, and the others only something when there is
## damage.
func _get_action_readiness() -> Status:
	if not has_task and not definition.is_turret():
		return Status.IDLE
	for item_id: StringName in consumes:
		if input.get_count(item_id) < consumes[item_id]:
			return Status.NO_INPUT
	return Status.WORKING if has_task or building.get_power_use() > 0 else Status.IDLE


## History key for ticks lost to a problem.
static func get_stop_key(problem: Status) -> StringName:
	return StringName("stop_%d" % problem)


## History key for completed cycles of one recipe, for machines with several.
static func get_recipe_key(used: RecipeDefinition) -> StringName:
	return StringName("cycles_%s" % used.id)


## History key for items delivered by belts.
static func get_delivery_key(item_id: StringName) -> StringName:
	return StringName("delivered_%s" % item_id)


## Puts in an item that a belt delivers. It must be accepted.
func add_from_belt(item_id: StringName) -> void:
	input.add(item_id, 1)
	if not is_storage():
		history.record(get_delivery_key(item_id), 1)
		if research == null:
			conveyed_input[item_id] = conveyed_input.get(item_id, 0) + 1


## Advances one tick if working, and records what happened. Items are exchanged
## when a cycle completes. Returns whether one did.
func tick() -> bool:
	if status == Status.WORKING and gather_area != null and gather_area.find_next() == null:
		# Another machine took the last item in this very tick.
		status = Status.NOTHING_TO_GATHER
	if status != Status.WORKING:
		if definition.is_beacon and (not is_excused or status == Status.SWITCHED_OFF):
			progress = 0
		if not PROBLEMS.has(status):
			stopped_ticks = 0
		else:
			stopped_ticks += 1
			history.record(_stop_keys[status], 1)
		return false
	stopped_ticks = 0
	history.record(BUSY, 1)
	if research != null:
		if research.work():
			return true
		progress = research.get_ticks(research.current)
		return false
	if recipe == null and produces.is_empty() and not has_task:
		return false
	progress += 1
	if uses_inputs_gradually():
		_use_inputs_due()
	if progress < duration:
		return false
	progress = 0
	has_called = definition.is_beacon
	history.record(CYCLES, 1)
	if not definition.other_recipes.is_empty():
		history.record(get_recipe_key(recipe), 1)
	if gather_area != null:
		gather_area.take()
	if not uses_inputs_gradually():
		_use_inputs(consumes)
	for item_id: StringName in produces:
		output.add(item_id, produces[item_id])
	return true


func _use_recipe(new_recipe: RecipeDefinition) -> void:
	recipe = new_recipe
	consumes = recipe.inputs
	produces = recipe.outputs
	if output_factor != 1:
		produces = produces.duplicate()
		for item_id: StringName in produces:
			produces[item_id] *= output_factor
	duration = _get_duration(recipe.seconds)
	progress = mini(progress, duration - 1)


## Takes the first recipe that has its inputs, or else keeps the current one.
func _find_recipe() -> void:
	for candidate: RecipeDefinition in definition.get_recipes():
		var has_inputs: bool = true
		for item_id: StringName in candidate.inputs:
			has_inputs = has_inputs and input.get_count(item_id) >= candidate.inputs[item_id]
		if has_inputs:
			if candidate != recipe:
				_use_recipe(candidate)
			return


## `seconds` is without upgrades.
func _get_duration(seconds: float) -> int:
	var normal: float = building.get_cycle_seconds(seconds) * Simulation.TICKS_PER_SECOND
	if deposit != null:
		normal /= deposit.drill_speed
	return maxi(1, roundi(normal if produces.is_empty() else normal / speed))


## Uses what is due at this point of the cycle, the last of it at the end.
func _use_inputs_due() -> void:
	var due: Dictionary[StringName, int] = {}
	for item_id: StringName in consumes:
		var amount: int = consumes[item_id]
		var used: int = progress * amount / duration - (progress - 1) * amount / duration
		if used > 0:
			due[item_id] = used
	if not due.is_empty():
		_use_inputs(due)


func _use_inputs(amounts: Dictionary[StringName, int]) -> void:
	was_conveyor_fed = not amounts.is_empty()
	for item_id: StringName in amounts:
		var conveyed: int = conveyed_input.get(item_id, 0)
		was_conveyor_fed = was_conveyor_fed and conveyed >= amounts[item_id]
		conveyed_input[item_id] = maxi(conveyed - amounts[item_id], 0)
		input.remove(item_id, amounts[item_id])


func copy_from(other: MachineState) -> void:
	is_on = other.is_on
	priority = other.priority
	output_limit = other.output_limit
	if other.recipe != null:
		_use_recipe(other.recipe)
	if research == null:
		progress = other.progress
	has_called = other.has_called
	charge = other.charge
	is_recovering = other.is_recovering
	last_output = other.last_output
	conveyed_input = other.conveyed_input
	history = other.history
	if research == null:
		input.copy_from(other.input)
	if not is_storage():
		output.copy_from(other.output)
	if dock != null:
		dock.copy_from(other.dock)
	if sensor != null:
		sensor.copy_from(other.sensor)


func to_dictionary() -> Dictionary:
	var saved: Dictionary = {"id": building.id, "input": input.to_dictionary() if research == null else {}}
	if dock != null:
		saved["dock"] = dock.to_dictionary()
	if sensor != null:
		saved["sensor"] = sensor.to_dictionary()
	if not is_storage():
		saved["output"] = output.to_dictionary()
		saved["progress"] = progress
		saved["last_output"] = last_output
		var conveyed: Dictionary = {}
		for item_id: StringName in conveyed_input:
			conveyed[String(item_id)] = conveyed_input[item_id]
		saved["conveyed_input"] = conveyed
		saved["history"] = history.to_dictionary()
		saved["is_on"] = is_on
		saved["priority"] = PRIORITY_NAMES[priority]
		saved["output_limit"] = output_limit
		if definition.is_beacon:
			saved["has_called"] = has_called
		if is_battery():
			saved["charge"] = charge
			saved["is_recovering"] = is_recovering
		if not definition.other_recipes.is_empty():
			saved["recipe"] = String(recipe.id)
	return saved


## Returns false if the saved values are invalid.
func read(saved: Dictionary) -> bool:
	# What a Research Station holds is saved with the research.
	if research == null and not input.read(saved.get("input")):
		return false
	if is_storage():
		return dock == null or dock.read(saved.get("dock"))
	var saved_progress: Variant = saved.get("progress")
	if not JsonValues.is_whole_number(saved_progress) or saved_progress < 0:
		return false
	# Missing in saves from before version 3.
	var saved_output: Variant = saved.get("last_output", 0.0)
	if not JsonValues.is_whole_number(saved_output):
		return false
	last_output = int(saved_output)
	# Missing in saves from before version 6.
	var saved_conveyed: Variant = saved.get("conveyed_input", {})
	if not saved_conveyed is Dictionary:
		return false
	for item_id: Variant in saved_conveyed:
		var amount: Variant = saved_conveyed[item_id]
		if not item_id is String or not JsonValues.is_whole_number(amount) or amount < 0:
			return false
		conveyed_input[StringName(item_id)] = int(amount)
	# Missing in saves from before version 4.
	if saved.has("history") and not history.read(saved["history"]):
		return false
	if not _read_settings(saved):
		return false
	if sensor != null and not sensor.read(saved.get("sensor")):
		return false
	if definition.is_beacon:
		if not saved.get("has_called") is bool:
			return false
		has_called = saved["has_called"]
	if is_battery():
		var saved_charge: Variant = saved.get("charge")
		if not JsonValues.is_whole_number(saved_charge) or saved_charge < 0 or not saved.get("is_recovering") is bool:
			return false
		charge = mini(int(saved_charge), get_charge_capacity())
		is_recovering = saved["is_recovering"]
	# Clamped, so making a machine faster never breaks saves. A Research Station
	# takes it from the research.
	if research == null:
		progress = mini(int(saved_progress), duration - 1)
	return output.read(saved.get("output"))


## Everything here is missing in saves from before version 9.
func _read_settings(saved: Dictionary) -> bool:
	var saved_is_on: Variant = saved.get("is_on", true)
	var saved_priority: Variant = PRIORITY_NAMES.find_key(saved.get("priority", PRIORITY_NAMES[priority]))
	var saved_limit: Variant = saved.get("output_limit", 0.0)
	if not saved_is_on is bool or saved_priority == null:
		return false
	if not JsonValues.is_whole_number(saved_limit) or saved_limit < 0:
		return false
	is_on = saved_is_on
	priority = saved_priority
	output_limit = mini(int(saved_limit), definition.output_capacity)
	if definition.other_recipes.is_empty():
		return true
	if not saved.has("recipe"):
		# There was only one recipe then, so all cycles were of that one.
		history.copy_series(CYCLES, get_recipe_key(recipe))
		return true
	for candidate: RecipeDefinition in definition.get_recipes():
		if saved["recipe"] is String and candidate.id == StringName(saved["recipe"]):
			_use_recipe(candidate)
			return true
	return false
