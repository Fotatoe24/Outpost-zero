class_name FogView
extends Sprite2D
## Darkens the ground where the player hasn't been. The texture has one pixel per
## tile, and is stretched so that each covers its diamond. Lies above the ground
## and below everything that stands on it, which is hidden there instead.

const COLOR := Color("0f1115")

@export var runner: SimulationRunner

var _image: Image


func _ready() -> void:
	# Outside the map it is as dark, so its edge doesn't show from far away.
	RenderingServer.set_default_clear_color(COLOR)
	centered = false
	transform = Transform2D(
		Vector2(Grid.HALF_TILE.x, Grid.HALF_TILE.y), Vector2(-Grid.HALF_TILE.x, Grid.HALF_TILE.y),
		Grid.grid_to_screen(Vector2.ZERO)
	)
	_image = Image.create(Grid.MAP_SIZE.x, Grid.MAP_SIZE.y, false, Image.FORMAT_RGBA8)
	texture = ImageTexture.create_from_image(_image)
	runner.simulation.exploration.revealed.connect(_on_revealed)
	runner.simulation.exploration.replaced.connect(_draw_all)
	_draw_all()


func _draw_all() -> void:
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, Grid.MAP_SIZE)):
		_image.set_pixelv(tile, Color.TRANSPARENT if runner.simulation.exploration.is_explored(tile) else COLOR)
	(texture as ImageTexture).update(_image)


func _on_revealed(tiles: Array[Vector2i]) -> void:
	for tile: Vector2i in tiles:
		_image.set_pixelv(tile, Color.TRANSPARENT)
	(texture as ImageTexture).update(_image)
