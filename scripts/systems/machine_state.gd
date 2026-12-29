class_name MachineState
extends RefCounted
## Contents, progress and status of one building that holds items.

enum Status { IDLE, WORKING, NO_POWER, NO_INPUT, OUTPUT_FULL, NO_DEPOSIT }

var building: PlacedBuilding
var definition: BuildingDefinition
var input: Inventory
## The same inventory as `input` for storage buildings.
var output: Inventory
var status: Status = Status.IDLE
## Ticks done in the current cycle. Kept while the machine is stopped.
var progress: int = 0
## Ticks per cycle, or 0 for storage buildings.
var duration: int = 0

## ID of the belt that last took a product, so that belts take turns.
var last_output: int = 0

## Item ID -> amount per cycle.
var consumes: Dictionary[StringName, int] = {}
var produces: Dictionary[StringName, int] = {}


## `deposit` is what lies under the building, or null.
func _init(p_building: PlacedBuilding, deposit: DepositDefinition) -> void:
	building = p_building
	definition = building.definition
	if is_storage():
		input = Inventory.new(definition.storage_capacity)
		output = input
		return
	input = Inventory.new(definition.input_capacity)
	output = Inventory.new(definition.output_capacity)
	var seconds: float
	if definition.is_drill():
		seconds = definition.mining_seconds
		if deposit != null:
			produces[deposit.item_id] = 1
	else:
		seconds = definition.recipe.seconds
		consumes = definition.recipe.inputs
		produces = definition.recipe.outputs
	duration = maxi(1, roundi(seconds * Simulation.TICKS_PER_SECOND))


func is_storage() -> bool:
	return definition.storage_capacity > 0


func is_generator() -> bool:
	return definition.power_output_kw > 0


## Whether it makes items that belts can carry away.
func has_products() -> bool:
	return not is_storage() and not produces.is_empty()


## Whether a belt can deliver one of this item now.
func accepts(item_id: StringName) -> bool:
	return (is_storage() or consumes.has(item_id)) and input.has_space_for(1)


## What stops the machine, leaving power aside. WORKING means nothing does.
func get_readiness() -> Status:
	if definition.is_drill() and produces.is_empty():
		return Status.NO_DEPOSIT
	var produced: int = 0
	for amount: int in produces.values():
		produced += amount
	if produced > 0 and not output.has_space_for(produced):
		return Status.OUTPUT_FULL
	for item_id: StringName in consumes:
		if input.get_count(item_id) < consumes[item_id]:
			return Status.NO_INPUT
	return Status.WORKING


## Advances one tick. Items are exchanged when the cycle completes.
func advance() -> void:
	progress += 1
	if progress < duration:
		return
	progress = 0
	for item_id: StringName in consumes:
		input.remove(item_id, consumes[item_id])
	for item_id: StringName in produces:
		output.add(item_id, produces[item_id])


func copy_from(other: MachineState) -> void:
	progress = other.progress
	last_output = other.last_output
	input.copy_from(other.input)
	if not is_storage():
		output.copy_from(other.output)


func to_dictionary() -> Dictionary:
	var saved: Dictionary = {"id": building.id, "input": input.to_dictionary()}
	if not is_storage():
		saved["output"] = output.to_dictionary()
		saved["progress"] = progress
		saved["last_output"] = last_output
	return saved


## Returns false if the saved values are invalid.
func read(saved: Dictionary) -> bool:
	if not input.read(saved.get("input")):
		return false
	if is_storage():
		return true
	var saved_progress: Variant = saved.get("progress")
	if not JsonValues.is_whole_number(saved_progress) or saved_progress < 0:
		return false
	# Missing in saves from before version 3.
	var saved_output: Variant = saved.get("last_output", 0.0)
	if not JsonValues.is_whole_number(saved_output):
		return false
	last_output = int(saved_output)
	# Clamped, so making a machine faster never breaks saves.
	progress = mini(int(saved_progress), duration - 1)
	return output.read(saved.get("output"))
