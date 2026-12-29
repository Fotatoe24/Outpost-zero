class_name SplitterState
extends RefCounted
## The items in one splitter. BeltSystem moves them from the belts that point at
## it to those that lead away.

## Ticks it looks busy after an item passed.
const BUSY_TICKS := 6

var building: PlacedBuilding
## The one that came first leaves first.
var items: Array[StringName] = []
## IDs of the belts used last, so that all take turns.
var last_input: int = 0
var last_output: int = 0
## Only used to animate it.
var busy_ticks: int = 0


func _init(p_building: PlacedBuilding) -> void:
	building = p_building


func has_room() -> bool:
	return items.size() < building.definition.splitter_capacity


func move_all_to(target: Inventory) -> void:
	for item_id: StringName in items:
		target.add(item_id, 1)
	items.clear()


func copy_from(other: SplitterState) -> void:
	items = other.items
	last_input = other.last_input
	last_output = other.last_output


func to_dictionary() -> Dictionary:
	var names: Array[String] = []
	for item_id: StringName in items:
		names.append(String(item_id))
	return {"id": building.id, "items": names, "last_input": last_input, "last_output": last_output}


## Returns false if the saved values are invalid.
func read(saved: Dictionary) -> bool:
	if not JsonValues.is_whole_number(saved.get("last_input")) or not saved.get("items") is Array:
		return false
	if not JsonValues.is_whole_number(saved.get("last_output")):
		return false
	last_input = int(saved["last_input"])
	last_output = int(saved["last_output"])
	for item_id: Variant in saved["items"]:
		if not item_id is String or ItemCatalog.find(item_id) == null:
			return false
		items.append(StringName(item_id))
	return true
