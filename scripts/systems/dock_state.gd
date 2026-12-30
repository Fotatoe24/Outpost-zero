class_name DockState
extends RefCounted
## What the player set at one loading dock, and what it does now. Depots moves the
## items, which are in the dock's MachineState.

const FUEL := &"fuel"

## Shown to the player, to tell docks apart. Never two with the same.
var number: int = 0
## Whether it loads vehicles, from conveyors, or unloads them, to conveyors.
var is_loading: bool = true
## The only item it moves. Empty for all.
var filter: StringName
## Ticks until the next item.
var wait_ticks: int = 0
## Who it serves now, or null. Not saved.
var vehicle: Vehicle


## Whether it moves an item to or from vehicles.
func is_wanted(item_id: StringName) -> bool:
	return filter.is_empty() or filter == item_id


## Whether a conveyor can bring one of an item. With a filter, there is always some
## room left for Fuel, which then only fills tanks.
func accepts(item_id: StringName, inside: Inventory, reserve: int) -> bool:
	if not is_loading or not inside.has_space_for(1):
		return false
	if filter.is_empty() or filter == FUEL:
		return is_wanted(item_id)
	var fuel: int = inside.get_count(FUEL)
	if item_id == FUEL:
		return fuel < reserve
	return item_id == filter and inside.get_total() - fuel < inside.capacity - reserve


func copy_from(other: DockState) -> void:
	number = other.number
	is_loading = other.is_loading
	filter = other.filter
	wait_ticks = other.wait_ticks


func to_dictionary() -> Dictionary:
	return {"number": number, "is_loading": is_loading, "filter": String(filter), "wait": wait_ticks}


## Returns false if the saved values are invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("is_loading") is bool or not saved.get("filter") is String:
		return false
	for key: String in ["number", "wait"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0:
			return false
	number = int(saved["number"])
	is_loading = saved["is_loading"]
	filter = StringName(saved["filter"])
	wait_ticks = int(saved["wait"])
	return filter.is_empty() or ItemCatalog.find(filter) != null
