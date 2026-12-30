class_name RadiationEdge
extends TextureRect
## The edges of the screen glow while the player is in radiation, brighter the
## stronger it is. Works without a detector.

const COLOR := Color("b7d02c")
## Where the glow begins, from the middle (0) to the corners (1).
const START := 0.5
const LEAST_ALPHA := 0.3
const MOST_ALPHA := 0.75
## Radiation per second that looks strongest.
const STRONGEST := 2.0
const FADE_SECONDS := 0.4
const PULSES_PER_SECOND := 0.8
const PULSE := 0.15

@export var runner: SimulationRunner

var _alpha: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([START, 1.0])
	gradient.colors = PackedColorArray([Color(COLOR, 0.0), COLOR])
	var glow := GradientTexture2D.new()
	glow.gradient = gradient
	glow.width = 320
	glow.height = 180
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 1.0)
	texture = glow
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	hide()


func _process(delta: float) -> void:
	var rate: float = runner.simulation.radiation.get_rate(runner.simulation.player_position)
	var wanted: float = lerpf(LEAST_ALPHA, MOST_ALPHA, minf(rate / STRONGEST, 1.0)) if rate > 0.0 else 0.0
	_alpha = move_toward(_alpha, wanted, delta / FADE_SECONDS)
	_time += delta
	visible = _alpha > 0.0
	modulate.a = _alpha * (1.0 + PULSE * sin(_time * PULSES_PER_SECOND * TAU))
