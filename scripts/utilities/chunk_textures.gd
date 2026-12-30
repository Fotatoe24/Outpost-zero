class_name ChunkTextures
extends RefCounted
## A picture of the map with one pixel per tile, which only holds the chunks that
## something was drawn in.

var _fill: Color
var _format: Image.Format
var _images: Dictionary[Vector2i, Image] = {}
var _textures: Dictionary[Vector2i, ImageTexture] = {}


## `fill` is the color of every tile that nothing was drawn on.
func _init(fill: Color, format: Image.Format) -> void:
	_fill = fill
	_format = format


func clear() -> void:
	_images.clear()
	_textures.clear()


func has_chunk(chunk: Vector2i) -> bool:
	return _textures.has(chunk)


func get_chunks() -> Array[Vector2i]:
	return _textures.keys()


func get_pixel(tile: Vector2i) -> Color:
	var chunk: Vector2i = Grid.tile_to_chunk(tile)
	return _images[chunk].get_pixelv(tile - Grid.chunk_to_tile(chunk)) if _images.has(chunk) else _fill


## Gives each tile the color that `get_color` returns for it.
func draw_tiles(tiles: Array[Vector2i], get_color: Callable) -> void:
	var changed: Dictionary[Vector2i, bool] = {}
	for tile: Vector2i in tiles:
		var chunk: Vector2i = Grid.tile_to_chunk(tile)
		if not _images.has(chunk):
			_images[chunk] = Image.create(Grid.CHUNK_SIZE, Grid.CHUNK_SIZE, false, _format)
			_images[chunk].fill(_fill)
		_images[chunk].set_pixelv(tile - Grid.chunk_to_tile(chunk), get_color.call(tile))
		changed[chunk] = true
	for chunk: Vector2i in changed:
		if _textures.has(chunk):
			_textures[chunk].update(_images[chunk])
		else:
			_textures[chunk] = ImageTexture.create_from_image(_images[chunk])


## Draws one chunk where a tile is one unit wide. Chunks drawn with the same
## transform have no gaps between them.
func draw_chunk(canvas: CanvasItem, chunk: Vector2i) -> void:
	var area := Rect2(Grid.get_chunk_area(chunk))
	if _textures.has(chunk):
		canvas.draw_texture_rect(_textures[chunk], area, false)
	else:
		canvas.draw_rect(area, _fill)
