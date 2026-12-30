class_name EndingView
extends Control
## The horizon at night, with a light for every outpost that is online.

const SKY_TOP := Color("05070d")
const SKY_BOTTOM := Color("141b2e")
const GROUND := Color("030406")
const HAZE := Color("c8683a")
## Where the horizon is, as a share of the height.
const HORIZON := 0.62
const HAZE_HEIGHT := 150.0
const HAZE_ALPHA := 0.4
const LIGHT_SIDE := 3.0
const GLOW_SIDE := 34.0
## How far below the horizon lights can be, in pixels.
const DEPTH := 26.0

## How many there are, and how many there can be.
var lights: int = 0:
	set(value):
		if lights != value:
			lights = value
			queue_redraw()
var most_lights: int = 1


func _draw() -> void:
	var line: float = size.y * HORIZON
	_draw_blend(Rect2(0.0, 0.0, size.x, line), SKY_TOP, SKY_BOTTOM)
	var share: float = float(lights) / most_lights
	_draw_blend(Rect2(0.0, line - HAZE_HEIGHT, size.x, HAZE_HEIGHT), Color(HAZE, 0.0), Color(HAZE, HAZE_ALPHA * share))
	draw_rect(Rect2(0.0, line, size.x, size.y - line), GROUND)
	for index: int in lights:
		var place: Vector2 = _get_place(index, line)
		draw_texture_rect(Building.get_light_texture(), Rect2(place - Vector2.ONE * GLOW_SIDE / 2.0, Vector2.ONE * GLOW_SIDE), false, Color(Building.LIGHT_COLOR, 0.5))
		draw_rect(Rect2(place - Vector2.ONE * LIGHT_SIDE / 2.0, Vector2.ONE * LIGHT_SIDE), Building.LIGHT_COLOR)


## The first one is right of the middle, where the text doesn't draw the eye.
func _get_place(index: int, line: float) -> Vector2:
	if index == 0:
		return Vector2(size.x * 0.64, line).round()
	var across: float = (Grid.hash_tile(Vector2i(index, 0), 1) % 1000) / 1000.0
	var down: float = (Grid.hash_tile(Vector2i(index, 0), 2) % 1000) / 1000.0
	return Vector2(size.x * across, line + DEPTH * down * down).round()


func _draw_blend(area: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(
		PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]),
		PackedColorArray([top, top, bottom, bottom])
	)
