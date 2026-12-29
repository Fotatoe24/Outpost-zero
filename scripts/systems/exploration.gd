class_name Exploration
extends RefCounted
## Which tiles the player has seen. Explored ones stay explored.

signal revealed(tiles: Array[Vector2i])
## Everything was replaced by a saved state.
signal replaced

## One byte per tile, row by row: 1 if explored.
var _explored := PackedByteArray()
var _count: int = 0


func _init() -> void:
	_explored.resize(Grid.MAP_SIZE.x * Grid.MAP_SIZE.y)


## False outside the map.
func is_explored(tile: Vector2i) -> bool:
	return Grid.is_tile_in_map(tile) and _explored[_get_index(tile)] == 1


func is_any_explored(area: Rect2i) -> bool:
	return Grid.get_footprint_tiles(area).any(is_explored)


## From 0 to 1.
func get_share() -> float:
	return float(_count) / _explored.size()


## Explores a circle around a tile.
func reveal(center: Vector2i, radius: int) -> void:
	var tiles: Array[Vector2i] = []
	for y: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			var tile: Vector2i = center + Vector2i(x, y)
			# A bit more than the radius looks rounder.
			if x * x + y * y <= radius * (radius + 1) and Grid.is_tile_in_map(tile) and not is_explored(tile):
				_explored[_get_index(tile)] = 1
				tiles.append(tile)
	if not tiles.is_empty():
		_count += tiles.size()
		revealed.emit(tiles)


func copy_from(other: Exploration) -> void:
	_explored = other._explored.duplicate()
	_count = other._count
	replaced.emit()


## One bit per tile, as Base64.
func to_text() -> String:
	var bits := PackedByteArray()
	bits.resize(_explored.size() / 8)
	for index: int in _explored.size():
		if _explored[index] == 1:
			bits[index / 8] |= 1 << (index % 8)
	return Marshalls.raw_to_base64(bits)


## Returns false if the saved value is invalid.
func read(saved: Variant) -> bool:
	# Checked first, because decoding anything else reports an error.
	if not saved is String or RegEx.create_from_string("^[A-Za-z0-9+/]+=*$").search(saved) == null or saved.length() % 4 != 0:
		return false
	var bits: PackedByteArray = Marshalls.base64_to_raw(saved)
	if bits.size() != _explored.size() / 8:
		return false
	_count = 0
	for index: int in _explored.size():
		_explored[index] = (bits[index / 8] >> (index % 8)) & 1
		_count += _explored[index]
	return true


func _get_index(tile: Vector2i) -> int:
	return tile.y * Grid.MAP_SIZE.x + tile.x
