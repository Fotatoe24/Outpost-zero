class_name WorldData
extends RefCounted
## Terrain for the whole map, stored per chunk. Plain data: it knows nothing
## about scenes, visuals or which chunks are currently loaded.

enum Terrain { DIRT, CONCRETE }

## Placeholder layout: a concrete yard in the middle of the dirt.
const YARD := Rect2i(48, 48, 32, 32)

## Chunk coordinate -> one terrain ID per tile, row by row.
var _chunks: Dictionary[Vector2i, PackedByteArray] = {}


func _init() -> void:
	for y: int in Grid.MAP_CHUNKS.y:
		for x: int in Grid.MAP_CHUNKS.x:
			var chunk := Vector2i(x, y)
			_chunks[chunk] = _create_chunk(chunk)


## The tile must be inside the map.
func get_terrain(tile: Vector2i) -> Terrain:
	var chunk: Vector2i = Grid.tile_to_chunk(tile)
	var local: Vector2i = tile - Grid.chunk_to_tile(chunk)
	return _chunks[chunk][local.y * Grid.CHUNK_SIZE + local.x] as Terrain


func _create_chunk(chunk: Vector2i) -> PackedByteArray:
	var origin: Vector2i = Grid.chunk_to_tile(chunk)
	var terrain := PackedByteArray()
	terrain.resize(Grid.CHUNK_SIZE * Grid.CHUNK_SIZE)
	for y: int in Grid.CHUNK_SIZE:
		for x: int in Grid.CHUNK_SIZE:
			var in_yard: bool = YARD.has_point(origin + Vector2i(x, y))
			terrain[y * Grid.CHUNK_SIZE + x] = Terrain.CONCRETE if in_yard else Terrain.DIRT
	return terrain
