class_name BuildingData
extends RefCounted
## Every placed building on the map. Knows nothing about scenes or which chunks
## are loaded. Visuals follow along through the signals.

signal building_added(building: PlacedBuilding)
signal building_removed(building: PlacedBuilding)
signal building_rotated(building: PlacedBuilding)
signal building_upgraded(building: PlacedBuilding)

## Buildings must be inside its map. Set by the simulation.
var world_data: WorldData

## IDs are never reused, even after a building is removed.
var _next_id: int = 1
var _buildings: Dictionary[int, PlacedBuilding] = {}
## Occupied tile -> ID of the building on it.
var _occupied: Dictionary[Vector2i, int] = {}


func get_all() -> Array[PlacedBuilding]:
	return _buildings.values()


## The building must exist.
func get_by_id(id: int) -> PlacedBuilding:
	return _buildings[id]


## Returns null if the tile is empty.
func get_at(tile: Vector2i) -> PlacedBuilding:
	return _buildings[_occupied[tile]] if _occupied.has(tile) else null


func can_place(definition: BuildingDefinition, tile: Vector2i) -> bool:
	for covered: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, definition.footprint)):
		if not world_data.has_tile(covered) or _occupied.has(covered):
			return false
	return true


## Returns null if the building doesn't fit. Costs are up to Simulation.
func place(
	definition: BuildingDefinition, tile: Vector2i, rotation: int, is_free: bool = false
) -> PlacedBuilding:
	if not can_place(definition, tile):
		return null
	var building := PlacedBuilding.new(_next_id, definition, tile, rotation, is_free)
	_next_id += 1
	_add(building)
	return building


func remove(id: int) -> void:
	var building: PlacedBuilding = _buildings[id]
	_buildings.erase(id)
	for covered: Vector2i in Grid.get_footprint_tiles(building.get_footprint()):
		_occupied.erase(covered)
	building_removed.emit(building)


func rotate(id: int, rotation: int) -> void:
	_buildings[id].rotation = rotation
	building_rotated.emit(_buildings[id])


## Adds the next upgrade, which must exist. Costs are up to Simulation.
func upgrade(id: int, is_free: bool) -> void:
	_buildings[id].upgrades.append(is_free)
	building_upgraded.emit(_buildings[id])


func to_dictionary() -> Dictionary:
	var entries: Array[Dictionary] = []
	for building: PlacedBuilding in get_all():
		entries.append({
			"id": building.id,
			"type": String(building.definition.id),
			"x": building.tile.x,
			"y": building.tile.y,
			"rotation": building.rotation,
			"free": building.is_free,
			"upgrades": building.upgrades,
			"damage": building.damage,
		})
	return {"next_id": _next_id, "buildings": entries}


## Replaces all buildings with saved ones. If anything in `saved` is invalid,
## returns false and changes nothing.
func load_dictionary(saved: Dictionary) -> bool:
	var loaded := BuildingData.new()
	loaded.world_data = world_data
	if not loaded._read(saved):
		return false
	replace_with(loaded)
	return true


func clear() -> void:
	for id: int in _buildings.keys():
		remove(id)


## Takes over all buildings of `other`, in ID order.
func replace_with(other: BuildingData) -> void:
	clear()
	var ids: Array[int] = other._buildings.keys()
	ids.sort()
	for id: int in ids:
		_add(other._buildings[id])
	_next_id = other._next_id


func _add(building: PlacedBuilding) -> void:
	_buildings[building.id] = building
	for covered: Vector2i in Grid.get_footprint_tiles(building.get_footprint()):
		_occupied[covered] = building.id
	building_added.emit(building)


func _read(saved: Dictionary) -> bool:
	if not JsonValues.is_whole_number(saved.get("next_id")) or not saved.get("buildings") is Array:
		return false
	_next_id = int(saved["next_id"])
	for entry: Variant in saved["buildings"]:
		if not entry is Dictionary or not _read_building(entry):
			return false
	return true


func _read_building(entry: Dictionary) -> bool:
	for key: String in ["id", "x", "y", "rotation"]:
		if not JsonValues.is_whole_number(entry.get(key)):
			return false
	# Missing in saves from before version 5.
	var is_free: Variant = entry.get("free", false)
	if not entry.get("type") is String or not is_free is bool:
		return false
	var id := int(entry["id"])
	var definition: BuildingDefinition = BuildingCatalog.find(entry["type"])
	var tile := Vector2i(int(entry["x"]), int(entry["y"]))
	var rotation := int(entry["rotation"])
	if id < 1 or id >= _next_id or _buildings.has(id):
		return false
	if definition == null or not can_place(definition, tile):
		return false
	if rotation < 0 or rotation >= definition.get_rotation_count():
		return false
	# Missing in saves from before version 9.
	var upgrades: Variant = entry.get("upgrades", [])
	if not upgrades is Array or upgrades.size() > definition.upgrades.size():
		return false
	var building := PlacedBuilding.new(id, definition, tile, rotation, is_free)
	for is_upgrade_free: Variant in upgrades:
		if not is_upgrade_free is bool:
			return false
		building.upgrades.append(is_upgrade_free)
	# Missing in saves from before version 23.
	var damage: Variant = entry.get("damage", 0.0)
	if not JsonValues.is_whole_number(damage) or damage < 0:
		return false
	building.damage = mini(int(damage), definition.max_health)
	_add(building)
	return true
