class_name FogView
extends Node2D
## Darkens the ground where the player hasn't been, in loaded chunks. One pixel
## per tile is stretched so that it covers its diamond. Lies above the ground and
## below everything that stands on it, which is hidden there instead.

const COLOR := Color("0f1115")

@export var runner: SimulationRunner
@export var world_manager: WorldManager

## Only has the chunks where something is explored.
var _pictures := ChunkTextures.new(COLOR, Image.FORMAT_RGBA8)


func _ready() -> void:
	# Outside the map it is as dark, so its edge doesn't show from far away.
	RenderingServer.set_default_clear_color(COLOR)
	transform = Transform2D(
		Vector2(Grid.HALF_TILE.x, Grid.HALF_TILE.y), Vector2(-Grid.HALF_TILE.x, Grid.HALF_TILE.y),
		Grid.grid_to_screen(Vector2.ZERO)
	)
	runner.simulation.exploration.revealed.connect(_on_revealed)
	runner.simulation.exploration.replaced.connect(_draw_all)
	world_manager.chunk_loaded.connect(queue_redraw.unbind(1))
	world_manager.chunk_unloaded.connect(queue_redraw.unbind(1))
	_draw_all()


func is_dark(tile: Vector2i) -> bool:
	return _pictures.get_pixel(tile).a > 0.0


func _draw() -> void:
	for chunk: Vector2i in world_manager.get_loaded_chunks():
		_pictures.draw_chunk(self, chunk)


func _draw_all() -> void:
	_pictures.clear()
	_on_revealed(runner.simulation.exploration.get_tiles())


func _on_revealed(tiles: Array[Vector2i]) -> void:
	_pictures.draw_tiles(tiles, func(_tile: Vector2i) -> Color: return Color.TRANSPARENT)
	queue_redraw()
