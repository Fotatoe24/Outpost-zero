class_name NewGamePanel
extends Control
## Shows the seed of the world of a new game, and whether it has weather,
## workers, enemies, weight and wear. The player can change all of them.

signal chosen(
	world_seed: int, has_weather: bool, has_workers: bool, difficulty: StringName, has_weight: bool, has_wear: bool
)

const USUAL_DIFFICULTY := &"normal"

var _has_weather: bool = true
var _has_workers: bool = true
var _difficulty: StringName = USUAL_DIFFICULTY

@onready var _seed: LineEdit = %Seed
@onready var _weather: Button = %Weather
@onready var _workers: Button = %Workers
@onready var _enemies: DifficultyRow = %Enemies
@onready var _gear: GearOptions = %Gear
@onready var _start: Button = %Start


func _ready() -> void:
	_seed.max_length = str(GeneratedWorld.MAX_NEW_SEED).length()
	_seed.text_changed.connect(_on_text_changed)
	_seed.text_submitted.connect(_choose.unbind(1))
	_start.pressed.connect(_choose)
	(%Random as Button).pressed.connect(_pick_random)
	_weather.pressed.connect(func() -> void: _set_weather(not _has_weather))
	_workers.pressed.connect(func() -> void: _set_workers(not _has_workers))
	_enemies.chosen.connect(func(id: StringName) -> void: _difficulty = id)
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
	_set_workers(true)
	_difficulty = USUAL_DIFFICULTY
	_enemies.show_chosen(_difficulty)
	_gear.show_chosen(true, true)
	show()


func _set_weather(is_on: bool) -> void:
	_has_weather = is_on
	_weather.text = "Weather: %s" % ("On" if is_on else "Off")


func _set_workers(is_on: bool) -> void:
	_has_workers = is_on
	_workers.text = "Workers: %s" % ("On" if is_on else "Off")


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
		chosen.emit(int(_seed.text), _has_weather, _has_workers, _difficulty, _gear.has_weight, _gear.has_wear)
