class_name WorldManager
extends Node2D
## Shows the chunks around a target node, one TileMapLayer per loaded chunk.

## Chunks kept loaded in each direction around the target's chunk. The player's
## minimum zoom relies on this: zooming out further would reveal unloaded chunks.
const LOAD_RADIUS := 1

const TERRAIN_COLORS: Dictionary[WorldData.Terrain, Color] = {
	WorldData.Terrain.DIRT: Color("6b5d4a"),
	WorldData.Terrain.CONCRETE: Color("74777a"),
}
## Alternate chunks are darkened so their boundaries are visible.
const ALTERNATE_CHUNK_TINT := Color(0.88, 0.88, 0.88)

@export var target: Node2D

var world_data := WorldData.new()

var _tile_set: TileSet
var _loaded_chunks: Dictionary[Vector2i, TileMapLayer] = {}
var _center_chunk: Vector2i


func _ready() -> void:
	_tile_set = _create_placeholder_tile_set()
	_center_chunk = _get_target_chunk()
	_refresh_chunks()


func _process(_delta: float) -> void:
	var chunk: Vector2i = _get_target_chunk()
	if chunk != _center_chunk:
		_center_chunk = chunk
		_refresh_chunks()


func _get_target_chunk() -> Vector2i:
	return Grid.tile_to_chunk(Grid.screen_to_tile(target.global_position))


func _refresh_chunks() -> void:
	for chunk: Vector2i in _loaded_chunks.keys():
		var distance: Vector2i = (chunk - _center_chunk).abs()
		if maxi(distance.x, distance.y) > LOAD_RADIUS:
			_loaded_chunks[chunk].queue_free()
			_loaded_chunks.erase(chunk)

	for y: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for x: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var chunk: Vector2i = _center_chunk + Vector2i(x, y)
			if Grid.is_chunk_in_map(chunk) and not _loaded_chunks.has(chunk):
				_load_chunk(chunk)


func _load_chunk(chunk: Vector2i) -> void:
	var origin: Vector2i = Grid.chunk_to_tile(chunk)
	var layer := TileMapLayer.new()
	layer.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	layer.tile_set = _tile_set
	layer.position = Grid.tile_to_screen(origin) - Grid.tile_to_screen(Vector2i.ZERO)
	if (chunk.x + chunk.y) % 2 != 0:
		layer.modulate = ALTERNATE_CHUNK_TINT
	for y: int in Grid.CHUNK_SIZE:
		for x: int in Grid.CHUNK_SIZE:
			var cell := Vector2i(x, y)
			layer.set_cell(cell, 0, Vector2i(world_data.get_terrain(origin + cell), 0))
	add_child(layer)
	_loaded_chunks[chunk] = layer


## Builds a tileset of flat diamonds, one atlas column per terrain ID.
func _create_placeholder_tile_set() -> TileSet:
	var size: Vector2i = Grid.TILE_SIZE
	var image := Image.create_empty(size.x * TERRAIN_COLORS.size(), size.y, false, Image.FORMAT_RGBA8)
	for terrain: WorldData.Terrain in TERRAIN_COLORS:
		_draw_diamond(image, terrain * size.x, TERRAIN_COLORS[terrain])

	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = size
	for terrain: WorldData.Terrain in TERRAIN_COLORS:
		source.create_tile(Vector2i(terrain, 0))

	var tile_set := TileSet.new()
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tile_set.tile_size = size
	tile_set.add_source(source, 0)
	return tile_set


func _draw_diamond(image: Image, left: int, color: Color) -> void:
	var size: Vector2i = Grid.TILE_SIZE
	var edge_color: Color = color.darkened(0.2)
	for y: int in size.y:
		# These row widths make neighboring diamonds meet with no gap or overlap.
		var half_width: int = 2 * mini(y, size.y - 1 - y) + 1
		var start: int = left + size.x / 2 - half_width
		image.fill_rect(Rect2i(start, y, half_width * 2, 1), color)
		# Only the top edges are outlined, so shared edges stay thin.
		if y < size.y / 2:
			var edge_width: int = mini(2, half_width)
			image.fill_rect(Rect2i(start, y, edge_width, 1), edge_color)
			image.fill_rect(Rect2i(start + half_width * 2 - edge_width, y, edge_width, 1), edge_color)
