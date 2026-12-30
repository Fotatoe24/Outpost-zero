class_name Grid
extends RefCounted
## Shared coordinate rules for the isometric diamond grid.
##
## Every grid/screen conversion goes through here. "Screen" means unzoomed 2D
## world pixels. Tile (0, 0) is centered at (32, 16), matching TileMapLayer.
## Grid X runs down-right and grid Y runs down-left.

const TILE_SIZE := Vector2i(64, 32)
const HALF_TILE := Vector2(32.0, 16.0)
const CHUNK_SIZE := 32
const MAP_CHUNKS := Vector2i(4, 4)
const MAP_SIZE := MAP_CHUNKS * CHUNK_SIZE
## Tile steps in building rotation order, clockwise on screen: down-right,
## down-left, up-left, up-right.
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]


## Screen position of a fractional grid position. Whole numbers are tile
## corners, so the center of tile (x, y) is (x + 0.5, y + 0.5).
static func grid_to_screen(grid_position: Vector2) -> Vector2:
	return Vector2(
		(grid_position.x - grid_position.y + 1.0) * HALF_TILE.x,
		(grid_position.x + grid_position.y) * HALF_TILE.y
	)


static func screen_to_grid(screen_position: Vector2) -> Vector2:
	var across: float = screen_position.x / HALF_TILE.x - 1.0
	var down: float = screen_position.y / HALF_TILE.y
	return Vector2(down + across, down - across) * 0.5


## Screen position of the center of a tile.
static func tile_to_screen(tile: Vector2i) -> Vector2:
	return grid_to_screen(Vector2(tile) + Vector2(0.5, 0.5))


static func screen_to_tile(screen_position: Vector2) -> Vector2i:
	return Vector2i(screen_to_grid(screen_position).floor())


static func tile_to_chunk(tile: Vector2i) -> Vector2i:
	return Vector2i((Vector2(tile) / CHUNK_SIZE).floor())


## First tile (lowest X and Y) of a chunk.
static func chunk_to_tile(chunk: Vector2i) -> Vector2i:
	return chunk * CHUNK_SIZE


static func is_tile_in_map(tile: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, MAP_SIZE).has_point(tile)


static func is_chunk_in_map(chunk: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, MAP_CHUNKS).has_point(chunk)


## Moves a screen position inside the map, staying `margin` tiles from the edge.
static func clamp_to_map(screen_position: Vector2, margin: float) -> Vector2:
	var low := Vector2(margin, margin)
	return grid_to_screen(screen_to_grid(screen_position).clamp(low, Vector2(MAP_SIZE) - low))


## The part of the world that a node's viewport shows, and `margin` pixels around.
static func get_visible_area(node: CanvasItem, margin: float) -> Rect2:
	return (node.get_canvas_transform().affine_inverse() * node.get_viewport_rect()).grow(margin)


## Distance in tiles from a grid position to the nearest edge of a footprint, or
## 0 inside it. Diagonals count like straight lines.
static func get_distance(grid_position: Vector2, footprint: Rect2i) -> float:
	var area := Rect2(footprint)
	var distance: Vector2 = (grid_position - grid_position.clamp(area.position, area.end)).abs()
	return maxf(distance.x, distance.y)


## Scrambles a tile coordinate into a non-negative number that is always the
## same for that tile. Different salts give unrelated numbers.
static func hash_tile(tile: Vector2i, salt: int = 0) -> int:
	var value: int = (tile.x * 73856093) ^ (tile.y * 19349663) ^ (salt * 83492791)
	value = ((value ^ (value >> 13)) * 1274126177) & 0x7fffffff
	return value ^ (value >> 16)


## Every tile inside a footprint.
static func get_footprint_tiles(footprint: Rect2i) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for y: int in range(footprint.position.y, footprint.end.y):
		for x: int in range(footprint.position.x, footprint.end.x):
			tiles.append(Vector2i(x, y))
	return tiles


## Screen position of the center of a footprint.
static func get_footprint_center(footprint: Rect2i) -> Vector2:
	return grid_to_screen(Vector2(footprint.position) + Vector2(footprint.size) * 0.5)


## Corners of a footprint's diamond relative to its center, clockwise from the
## back: back, right, front, left.
static func get_footprint_outline(size: Vector2i) -> PackedVector2Array:
	var center: Vector2 = grid_to_screen(Vector2(size) * 0.5)
	return PackedVector2Array([
		grid_to_screen(Vector2.ZERO) - center,
		grid_to_screen(Vector2(size.x, 0.0)) - center,
		grid_to_screen(Vector2(size)) - center,
		grid_to_screen(Vector2(0.0, size.y)) - center,
	])
