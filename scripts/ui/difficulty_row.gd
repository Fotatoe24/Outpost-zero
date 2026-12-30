class_name DifficultyRow
extends HBoxContainer
## A button for each difficulty, one of which is chosen.

signal chosen(id: StringName)

var _buttons: Dictionary[StringName, Button] = {}


func _ready() -> void:
	var title := Label.new()
	title.text = "Enemies"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(title)
	for difficulty: Difficulty in (load("res://data/combat.tres") as CombatSettings).difficulties:
		var button := Button.new()
		button.text = difficulty.display_name
		button.tooltip_text = difficulty.description
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_choose.bind(difficulty.id))
		add_child(button)
		_buttons[difficulty.id] = button


func show_chosen(id: StringName) -> void:
	for other: StringName in _buttons:
		_buttons[other].set_pressed_no_signal(other == id)


func _choose(id: StringName) -> void:
	show_chosen(id)
	chosen.emit(id)
