class_name OpeningScreen
extends CanvasLayer
## A few lines on black before a new game begins. Any key skips them. The game is
## paused until then.

## Set by the main menu before the scene is added. Loaded games have no opening.
var is_wanted: bool = false

var _settings: StorySettings = load("res://data/story.tres")
var _tween: Tween
var _is_over: bool = false

@onready var _black: ColorRect = %Black
@onready var _text: Label = %Text


func _ready() -> void:
	visible = is_wanted and GameSettings.has_story()
	if not visible:
		return
	get_tree().paused = true
	_text.modulate.a = 0.0
	_tween = create_tween()
	for line: String in _settings.opening:
		_tween.tween_callback(_text.set_text.bind(line))
		_tween.tween_property(_text, ^"modulate:a", 1.0, _settings.opening_fade_seconds)
		_tween.tween_interval(_settings.opening_line_seconds)
		_tween.tween_property(_text, ^"modulate:a", 0.0, _settings.opening_fade_seconds)
	_tween.tween_callback(_finish)


func _input(event: InputEvent) -> void:
	if not visible or _is_over:
		return
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_finish()
	get_viewport().set_input_as_handled()


## Shows the game, which goes on at once.
func _finish() -> void:
	_is_over = true
	_tween.kill()
	get_tree().paused = false
	_tween = create_tween()
	_tween.tween_property(_black, ^"modulate:a", 0.0, _settings.opening_fade_seconds)
	_tween.tween_callback(hide)
