class_name WorldData
extends RefCounted
## Terrain and deposits for the whole map, stored per chunk. Plain data: it knows
## nothing about scenes, visuals or which chunks are currently loaded.

enum Terrain { DIRT, CONCRETE }

## Chunks store an index into DepositCatalog plus one.
const NO_DEPOSIT := 0

## Handcrafted patches near the start: area -> index into DepositCatalog.
const PATCHES: Dictionary[Rect2i, int] = {
	Rect2i(54, 60, 6, 6): 0,
	Rect2i(64, 54, 6, 6): 1,
}

## Chunk coordinate -> one terrain ID per tile, row by row.
var _terrain: Dictionary[Vector2i, PackedByteArray] = {}
## Chunk coordinate -> one deposit number per tile, row by row.
var _deposits: Dictionary[Vector2i, PackedByteArray] = {}


func _init() -> void:
	for y: int in Grid.MAP_CHUNKS.y:
		for x: int in Grid.MAP_CHUNKS.x:
			_terrain[Vector2i(x, y)] = _create_layer(Terrain.DIRT)
			_deposits[Vector2i(x, y)] = _create_layer(NO_DEPOSIT)
	for patch: Rect2i in PATCHES:
		_add_patch(patch, PATCHES[patch])


## The tile must be inside the map.
func get_terrain(tile: Vector2i) -> Terrain:
	return _terrain[Grid.tile_to_chunk(tile)][_get_index(tile)] as Terrain


## Index into DepositCatalog, or -1. The tile must be inside the map.
func get_deposit_index(tile: Vector2i) -> int:
	return _deposits[Grid.tile_to_chunk(tile)][_get_index(tile)] - 1


## The deposit covering a whole footprint, or null if any tile differs.
func get_deposit_under(footprint: Rect2i) -> DepositDefinition:
	var found: int = get_deposit_index(footprint.position)
	for tile: Vector2i in Grid.get_footprint_tiles(footprint):
		if get_deposit_index(tile) != found:
			return null
	return DepositCatalog.get_all()[found] if found >= 0 else null


## Position of a tile within its chunk's data.
func _get_index(tile: Vector2i) -> int:
	var local: Vector2i = tile - Grid.chunk_to_tile(Grid.tile_to_chunk(tile))
	return local.y * Grid.CHUNK_SIZE + local.x


func _create_layer(value: int) -> PackedByteArray:
	var layer := PackedByteArray()
	layer.resize(Grid.CHUNK_SIZE * Grid.CHUNK_SIZE)
	layer.fill(value)
	return layer


## Fills an area except for its four corner tiles.
func _add_patch(patch: Rect2i, deposit_index: int) -> void:
	var last: Vector2i = patch.end - Vector2i.ONE
	for tile: Vector2i in Grid.get_footprint_tiles(patch):
		var at_side: bool = tile.x == patch.position.x or tile.x == last.x
		var at_end: bool = tile.y == patch.position.y or tile.y == last.y
		if not (at_side and at_end):
			_deposits[Grid.tile_to_chunk(tile)][_get_index(tile)] = deposit_index + 1
