class_name HeatShimmer
extends Node2D
## Hot air that makes the ground waver. Lies above the ground and below everything
## that stands on it. WeatherView tells it what to show.


func _ready() -> void:
	hide()


## `pixels` is how far the ground moves to the sides.
func show_strength(pixels: float, seconds: float) -> void:
	visible = pixels > 0.0
	if visible:
		(material as ShaderMaterial).set_shader_parameter("strength", pixels)
		(material as ShaderMaterial).set_shader_parameter("time", seconds)
		queue_redraw()


func _draw() -> void:
	draw_rect(Grid.get_visible_area(self, 0.0), Color.WHITE)
