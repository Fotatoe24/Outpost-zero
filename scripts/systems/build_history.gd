class_name BuildHistory
extends RefCounted
## What the player placed and removed last, so that it can be undone.
##
## Undoing uses the normal costs and refunds, so it never creates or loses items.
## What was inside a removed building stays with the player.

const MAX_STEPS := 20


class Step:
	## Buildings placed together, such as a line of conveyors.
	var placed: Array[PlacedBuilding] = []
	## Null if the step placed something.
	var removed: PlacedBuilding
	## Of the removed building, if it is a machine.
	var settings: Dictionary = {}


## Oldest first.
var _steps: Array[Step] = []


func is_empty() -> bool:
	return _steps.is_empty()


func clear() -> void:
	_steps.clear()


## `is_same_step` adds it to what was placed just before.
func add_placed(building: PlacedBuilding, is_same_step: bool = false) -> void:
	if not is_same_step or _steps.is_empty() or _steps[-1].removed != null:
		_add(Step.new())
	_steps[-1].placed.append(building)


## Call before the building is removed.
func add_removed(simulation: Simulation, building: PlacedBuilding) -> void:
	var step := Step.new()
	step.removed = building
	if simulation.machines.has(building.id):
		step.settings = simulation.machines[building.id].get_settings()
	_add(step)


## The building that undoing would bring back, or null if it would remove some.
func get_next_restored() -> PlacedBuilding:
	return _steps[-1].removed if not _steps.is_empty() else null


## Undoes the last step. Returns false, and changes nothing, if a removed building
## can't be placed again.
func undo(simulation: Simulation) -> bool:
	if _steps.is_empty():
		return false
	var step: Step = _steps[-1]
	if step.removed != null:
		if simulation.restore_building(step.removed, step.settings) == null:
			return false
	else:
		for index: int in range(step.placed.size() - 1, -1, -1):
			# It has another ID if it was removed and brought back in the meantime.
			var building: PlacedBuilding = simulation.buildings.get_at(step.placed[index].tile)
			if building != null and building.definition == step.placed[index].definition:
				simulation.remove_building(building.id)
	_steps.pop_back()
	return true


func _add(step: Step) -> void:
	_steps.append(step)
	if _steps.size() > MAX_STEPS:
		_steps.pop_front()
