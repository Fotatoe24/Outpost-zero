class_name TravelFade
extends CanvasLayer
## Turns the screen black while the player travels to another shelter, and keeps
## every key and click from the game meanwhile.

## Frames at the new place before it is shown, in which its chunks load.
const LOADING_FRAMES := 3

@export var runner: SimulationRunner
@export var build_bar: BuildBar

var _loading_frames: int = 0
var _start_ticks: int = 0
var _has_arrived: bool = false

@onready var _black: Control = %Black


func _ready() -> void:
	runner.simulation.travel_started.connect(_on_started)
	runner.simulation.travel_finished.connect(func() -> void: _has_arrived = true)
	set_process(false)
	hide()


func _input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()


## Only while the screen is black. The trip can also end with the player's death.
func _process(_delta: float) -> void:
	if runner.simulation.is_travelling():
		return
	_loading_frames += 1
	if _loading_frames < LOADING_FRAMES:
		return
	set_process(false)
	if _has_arrived:
		var minutes: float = float(runner.simulation.clock.ticks - _start_ticks) / (60 * Simulation.TICKS_PER_SECOND)
		build_bar.show_status("You arrived after %.1f min." % minutes)
	_fade(0.0).finished.connect(hide)


func _on_started() -> void:
	runner.is_held = true
	_start_ticks = runner.simulation.clock.ticks
	_has_arrived = false
	_loading_frames = 0
	_black.modulate.a = 0.0
	show()
	_fade(1.0).finished.connect(_on_black)


func _on_black() -> void:
	runner.is_held = false
	set_process(true)


func _fade(alpha: float) -> Tween:
	var tween: Tween = create_tween()
	tween.tween_property(_black, ^"modulate:a", alpha, runner.simulation.player_settings.travel_fade_seconds)
	return tween
