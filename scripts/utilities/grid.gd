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
