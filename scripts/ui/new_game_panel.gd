class_name NewGamePanel
extends Control
## Shows the seed of the world of a new game, and whether it has weather. The
## player can change both.

signal chosen(world_seed: int, has_weather: bool)

var _has_weather: bool = true

@onready var _seed: LineEdit = %Seed
@onready var _weather: Button = %Weather
@onready var _start: Button = %Start


func _ready() -> void:
	_seed.max_length = str(GeneratedWorld.MAX_NEW_SEED).length()
	_seed.text_changed.connect(_on_text_changed)
	_seed.text_submitted.connect(_choose.unbind(1))
	_start.pressed.connect(_choose)
	(%Random as Button).pressed.connect(_pick_random)
	_weather.pressed.connect(func() -> void: _set_weather(not _has_weather))
	(%Cancel as Button).pressed.connect(hide)
	(%Title as TitleBar).closed.connect(hide)
	hide()


## Before the text field gets the key, which would only stop typing.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause_menu"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	_pick_random()
	_set_weather(true)
	show()


func _set_weather(is_on: bool) -> void:
	_has_weather = is_on
	_weather.text = "Weather: %s" % ("On" if is_on else "Off")


func _pick_random() -> void:
	_seed.text = str(GeneratedWorld.get_random_seed())
	_start.disabled = false


## Leaves out everything but digits.
func _on_text_changed(text: String) -> void:
	var digits: String = ""
	for letter: String in text:
		if letter >= "0" and letter <= "9":
			digits += letter
	if digits != text:
		var caret: int = _seed.caret_column - (text.length() - digits.length())
		_seed.text = digits
		_seed.caret_column = maxi(caret, 0)
	_start.disabled = digits.is_empty()


func _choose() -> void:
	if not _seed.text.is_empty():
		hide()
		chosen.emit(int(_seed.text), _has_weather)
