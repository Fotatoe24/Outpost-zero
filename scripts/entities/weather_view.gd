class_name WeatherView
extends Node2D
## Rain, dust, snow and heat, drawn over the visible part of the world. Only
## displays the simulation.

const FADE_SECONDS := 3.0
## Particles come in from outside the screen, in pixels.
const MARGIN := 64.0
## Sways per second.
const SWAY_SPEED := 0.3
## Slowest and fastest particles compared to the average.
const SPEEDS := Vector2(0.75, 1.25)

@export var runner: SimulationRunner

## What is shown, which stays until it has faded out.
var _shown: WeatherDefinition = null
## From 0 to 1.
var _strength: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	hide()


func _process(delta: float) -> void:
	_time += delta
	var current: Weather.Event = runner.simulation.weather.current
	var definition: WeatherDefinition = current.definition if current != null else null
	if _strength == 0.0:
		_shown = definition
	var target: float = 1.0 if _shown != null and _shown == definition else 0.0
	_strength = move_toward(_strength, target, delta / FADE_SECONDS)
	visible = _shown != null
	if visible:
		queue_redraw()


func get_shown() -> WeatherDefinition:
	return _shown


func _draw() -> void:
	var area: Rect2 = Grid.get_visible_area(self, MARGIN)
	draw_rect(area, Color(_shown.tint, _shown.tint.a * _strength))
	var streak: Vector2 = _shown.particle_velocity.normalized() * _shown.particle_length
	var points := PackedVector2Array()
	for index: int in roundi(_shown.particle_count * _strength):
		var place := Vector2(_get_share(index, 1), _get_share(index, 2)) * area.size
		place += _shown.particle_velocity * lerpf(SPEEDS.x, SPEEDS.y, _get_share(index, 3)) * _time
		place.x += sin((_time * SWAY_SPEED + _get_share(index, 4)) * TAU) * _shown.particle_sway
		# Fixed to the ground, not to the screen, so they pass by when the camera moves.
		place = area.position + (place - area.position).posmodv(area.size)
		points.append(place)
		points.append(place + streak)
	if not points.is_empty():
		draw_multiline(points, _shown.particle_color, _shown.particle_width)


## A number from 0 to 1 that is always the same.
static func _get_share(index: int, salt: int) -> float:
	return (Grid.hash_tile(Vector2i(index, 0), salt) % 10000) / 10000.0
