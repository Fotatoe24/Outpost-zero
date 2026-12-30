class_name Exploration
extends RefCounted
## Which tiles the player has seen. Explored ones stay explored. Only holds the
## chunks where something is explored.

signal revealed(tiles: Array[Vector2i])
## Everything was replaced by a saved state.
signal replaced

const TILES_PER_CHUNK := Grid.CHUNK_SIZE * Grid.CHUNK_SIZE

## In tiles. Set by the simulation.
var map_size: Vector2i

## Chunk coordinate -> one byte per tile, row by row: 1 if explored.
var _chunks: Dictionary[Vector2i, PackedByteArray] = {}
var _count: int = 0


## False outside the map.
func is_explored(tile: Vector2i) -> bool:
	var chunk: Vector2i = Grid.tile_to_chunk(tile)
	return _chunks.has(chunk) and _chunks[chunk][Grid.get_index_in_chunk(tile)] == 1


## One byte per tile, row by row: 1 if explored. Empty if nothing in it is.
func get_chunk(chunk: Vector2i) -> PackedByteArray:
	return _chunks.get(chunk, PackedByteArray())


## The area must not be larger than a chunk.
func is_any_explored(area: Rect2i) -> bool:
	# Most areas on a large map are far from everything explored.
	for tile: Vector2i in [area.position, Vector2i(area.end.x - 1, area.position.y), Vector2i(area.position.x, area.end.y - 1), area.end - Vector2i.ONE]:
		if _chunks.has(Grid.tile_to_chunk(tile)):
			return Grid.get_footprint_tiles(area).any(is_explored)
	return false


## Every explored tile.
func get_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for chunk: Vector2i in _chunks:
		tiles.append_array(Grid.get_footprint_tiles(Grid.get_chunk_area(chunk)).filter(is_explored))
	return tiles


## From 0 to 1.
func get_share() -> float:
	return float(_count) / (map_size.x * map_size.y)


## Explores a circle around a tile.
func reveal(center: Vector2i, radius: int) -> void:
	var map := Rect2i(Vector2i.ZERO, map_size)
	var tiles: Array[Vector2i] = []
	for y: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			var tile: Vector2i = center + Vector2i(x, y)
			# A bit more than the radius looks rounder.
			if x * x + y * y <= radius * (radius + 1) and map.has_point(tile) and not is_explored(tile):
				var chunk: Vector2i = Grid.tile_to_chunk(tile)
				if not _chunks.has(chunk):
					_chunks[chunk] = _create_chunk()
				_chunks[chunk][Grid.get_index_in_chunk(tile)] = 1
				tiles.append(tile)
	if not tiles.is_empty():
		_count += tiles.size()
		revealed.emit(tiles)


func copy_from(other: Exploration) -> void:
	map_size = other.map_size
	_chunks = other._chunks.duplicate(true)
	_count = other._count
	replaced.emit()


## The chunks where something is explored, with one bit per tile as Base64.
func to_array() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var chunks: Array[Vector2i] = _chunks.keys()
	chunks.sort()
	for chunk: Vector2i in chunks:
		var bits := PackedByteArray()
		bits.resize(TILES_PER_CHUNK / 8)
		for index: int in TILES_PER_CHUNK:
			if _chunks[chunk][index] == 1:
				bits[index / 8] |= 1 << (index % 8)
		entries.append({"x": chunk.x, "y": chunk.y, "tiles": Marshalls.raw_to_base64(bits)})
	return entries


## Returns false if the saved value is invalid.
func read(saved: Variant) -> bool:
	if not saved is Array:
		return false
	_chunks.clear()
	_count = 0
	for entry: Variant in saved:
		if not entry is Dictionary:
			return false
		if not JsonValues.is_whole_number(entry.get("x")) or not JsonValues.is_whole_number(entry.get("y")):
			return false
		var chunk := Vector2i(int(entry["x"]), int(entry["y"]))
		var bits: PackedByteArray = JsonValues.read_base64(entry.get("tiles"))
		if _chunks.has(chunk) or bits.size() != TILES_PER_CHUNK / 8:
			return false
		if not Rect2i(Vector2i.ZERO, map_size).has_point(Grid.chunk_to_tile(chunk)):
			return false
		var tiles: PackedByteArray = _create_chunk()
		for index: int in TILES_PER_CHUNK:
			tiles[index] = (bits[index / 8] >> (index % 8)) & 1
			_count += tiles[index]
		_chunks[chunk] = tiles
	return true


func _create_chunk() -> PackedByteArray:
	var tiles := PackedByteArray()
	tiles.resize(TILES_PER_CHUNK)
	return tiles
