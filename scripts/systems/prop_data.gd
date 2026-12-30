class_name PropData
extends RefCounted
## Every prop on the map that hasn't been dismantled or repaired. They are solid, can't be
## built on and never return.

signal removed(prop: Prop)
## Everything was replaced by a saved state.
signal replaced


class Prop:
	var definition: PropDefinition
	## First tile (lowest X and Y).
	var tile: Vector2i
	var is_turned: bool = false
	## Row of the sheet, for fences.
	var damage: int = 0

	func get_footprint() -> Rect2i:
		return Rect2i(tile, definition.get_footprint(is_turned))

	func get_sprite() -> Texture2D:
		return definition.turned_sprite if is_turned else definition.sprite

	## In pixels.
	func get_height() -> int:
		return get_sprite().get_height() / maxi(definition.sheet_rows, 1)


var _world_data: WorldData
var _by_tile: Dictionary[Vector2i, Prop] = {}
## Chunk of the first tile -> props.
var _by_chunk: Dictionary[Vector2i, Array] = {}
var _harmful: Array[Prop] = []
## First tiles of those that are gone.
var _removed: Dictionary[Vector2i, bool] = {}


func _init(world_data: WorldData) -> void:
	change_world(world_data)


## Replaces everything with what a new game in that world has.
func change_world(world_data: WorldData) -> void:
	_world_data = world_data
	_removed.clear()
	_add_all()


## Null if there is none on this tile.
func get_at(tile: Vector2i) -> Prop:
	return _by_tile.get(tile)


## Those whose first tile is in a chunk.
func get_in(chunk: Vector2i) -> Array[Prop]:
	var found: Array[Prop] = []
	found.assign(_by_chunk.get(chunk, []))
	return found


## Which sides of a fence go on: 1 down-right, 2 down-left, 4 up-left, 8 up-right.
func get_neighbors(prop: Prop) -> int:
	var sides: int = 0
	for index: int in Grid.DIRECTIONS.size():
		var neighbor: Prop = get_at(prop.tile + Grid.DIRECTIONS[index])
		if neighbor != null and neighbor.definition == prop.definition:
			sides |= 1 << index
	return sides


## The nearby one that hurts whoever stands at a grid position, or null.
func get_harmful_at(position: Vector2) -> Prop:
	for prop: Prop in _harmful:
		if prop.definition.harm > 0.0 and Grid.get_distance(position, prop.get_footprint()) <= prop.definition.harm_radius:
			return prop
	return null


## Those that hurt or radiate.
func get_harmful() -> Array[Prop]:
	return _harmful


func remove(prop: Prop) -> void:
	_removed[prop.tile] = true
	for tile: Vector2i in Grid.get_footprint_tiles(prop.get_footprint()):
		_by_tile.erase(tile)
	_by_chunk[Grid.tile_to_chunk(prop.tile)].erase(prop)
	_harmful.erase(prop)
	removed.emit(prop)


## Both must be of the same world.
func copy_from(other: PropData) -> void:
	_removed = other._removed.duplicate()
	_add_all()
	replaced.emit()


## First tiles of those that are gone, because the world has the rest.
func to_array() -> Array[Array]:
	var tiles: Array[Vector2i] = _removed.keys()
	tiles.sort()
	var entries: Array[Array] = []
	for tile: Vector2i in tiles:
		entries.append([tile.x, tile.y])
	return entries


## Returns false if the saved values are invalid.
func read(saved: Variant, buildings: BuildingData) -> bool:
	if not saved is Array:
		return false
	_removed.clear()
	for place: Variant in saved:
		if not place is Array or place.size() != 2:
			return false
		if not JsonValues.is_whole_number(place[0]) or not JsonValues.is_whole_number(place[1]):
			return false
		var tile := Vector2i(int(place[0]), int(place[1]))
		if not _world_data.props.has(tile) or _removed.has(tile):
			return false
		_removed[tile] = true
	_add_all()
	return buildings.get_all().all(func(building: PlacedBuilding) -> bool:
		return Grid.get_footprint_tiles(building.get_footprint()).all(func(tile: Vector2i) -> bool: return not _by_tile.has(tile)))


func _add_all() -> void:
	_by_tile.clear()
	_by_chunk.clear()
	_harmful.clear()
	for tile: Vector2i in _world_data.props:
		if _removed.has(tile):
			continue
		var kind: Vector2i = _world_data.props[tile]
		var prop := Prop.new()
		prop.definition = PropCatalog.get_all()[kind.x]
		prop.tile = tile
		if prop.definition.sheet_rows > 0:
			prop.damage = kind.y
		else:
			prop.is_turned = kind.y == 1
		for covered: Vector2i in Grid.get_footprint_tiles(prop.get_footprint()):
			_by_tile[covered] = prop
		_by_chunk.get_or_add(Grid.tile_to_chunk(tile), []).append(prop)
		if prop.definition.harm_radius > 0.0 or prop.definition.radiation > 0.0:
			_harmful.append(prop)
