class_name BeltState
extends RefCounted
## The items on one belt. BeltSystem moves them.

## Length of a belt in position units. Whole numbers avoid rounding errors.
const LENGTH := 1000


class Item:
	var id: StringName
	## 0 is where items enter the tile, and LENGTH is where they leave it.
	var position: int
	## Direction of travel when it entered, as an index into Grid.DIRECTIONS.
	var entry: int
	## Distance covered in the last tick. Only used to draw smooth movement.
	var moved: int = 0

	func _init(p_id: StringName, p_position: int, p_entry: int) -> void:
		id = p_id
		position = p_position
		entry = p_entry


var building: PlacedBuilding
## Front item first.
var items: Array[Item] = []
## ID of the building that last put an item here, so that feeders take turns.
var last_feeder: int = 0
## Distance per tick.
var step: int
## Most items it can hold, and the distance they keep from each other.
var capacity: int
var spacing: int


func _init(p_building: PlacedBuilding) -> void:
	building = p_building
	var definition: BuildingDefinition = building.definition
	step = maxi(1, roundi(definition.belt_tiles_per_second * LENGTH / Simulation.TICKS_PER_SECOND))
	capacity = definition.belt_items_per_tile
	spacing = LENGTH / capacity


## Whether any item moved in the last tick.
func is_moving() -> bool:
	for item: Item in items:
		if item.moved > 0:
			return true
	return false


func has_room_at(position: int) -> bool:
	if items.is_empty():
		return true
	return items.size() < capacity and items[-1].position - position >= spacing


## Where an item that comes from a machine or splitter enters. As far as a moving
## one gets in a tick, or behind the last item. Not above 0 if there is no room.
func get_entry_position() -> int:
	if items.is_empty():
		return step
	return mini(step, items[-1].position - spacing) if items.size() < capacity else 0


## Whether the front item reaches the end in this tick.
func is_front_ready() -> bool:
	return not items.is_empty() and items[0].moved == 0 and items[0].position + step > LENGTH


## Moves every item as far as the one ahead allows.
func advance() -> void:
	var limit: int = LENGTH
	for item: Item in items:
		if item.moved == 0:
			var target: int = maxi(item.position, mini(item.position + step, limit))
			item.moved = target - item.position
			item.position = target
		limit = item.position - spacing


func move_all_to(target: Inventory) -> void:
	for item: Item in items:
		target.add(item.id, 1)
	items.clear()


func copy_from(other: BeltState) -> void:
	items = other.items
	last_feeder = other.last_feeder


func to_dictionary() -> Dictionary:
	var entries: Array[Dictionary] = []
	for item: Item in items:
		entries.append({"type": String(item.id), "position": item.position, "entry": item.entry})
	return {"id": building.id, "items": entries, "last_feeder": last_feeder}


## Returns false if the saved values are invalid.
func read(saved: Dictionary) -> bool:
	if not JsonValues.is_whole_number(saved.get("last_feeder")) or not saved.get("items") is Array:
		return false
	last_feeder = int(saved["last_feeder"])
	var ahead: int = LENGTH + 1
	for entry: Variant in saved["items"]:
		if not entry is Dictionary:
			return false
		var type: Variant = entry.get("type")
		var position: Variant = entry.get("position")
		var direction: Variant = entry.get("entry")
		if not type is String or ItemCatalog.find(type) == null:
			return false
		if not JsonValues.is_whole_number(position) or position < 0 or position >= ahead:
			return false
		if not JsonValues.is_whole_number(direction) or direction < 0 or direction >= Grid.DIRECTIONS.size():
			return false
		ahead = int(position)
		items.append(Item.new(StringName(type), ahead, int(direction)))
	return true
