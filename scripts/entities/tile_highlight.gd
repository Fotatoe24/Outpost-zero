class_name TileHighlight
extends Node2D
## Outlines the tile under the mouse. Hidden outside the map and in build mode.

const COLOR := Color("ffd84a")

@export var runner: SimulationRunner

var enabled: bool = true


func _process(_delta: float) -> void:
	var tile: Vector2i = Grid.screen_to_tile(get_global_mouse_position())
	visible = enabled and runner.simulation.world_data.has_tile(tile)
	position = Grid.tile_to_screen(tile)


func _draw() -> void:
	var half: Vector2 = Grid.HALF_TILE
	var diamond := PackedVector2Array([
		Vector2(0.0, -half.y), Vector2(half.x, 0.0), Vector2(0.0, half.y), Vector2(-half.x, 0.0),
	])
	draw_colored_polygon(diamond, Color(COLOR, 0.2))
	diamond.append(diamond[0])
	draw_polyline(diamond, COLOR, 2.0)
