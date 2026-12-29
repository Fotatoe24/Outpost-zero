class_name ConfirmPanel
extends Control
## Asks a yes or no question on top of everything else.

var _on_confirmed: Callable

@onready var _question: Label = %Question
@onready var _yes: Button = %Yes


func _ready() -> void:
	_yes.pressed.connect(_confirm)
	(%No as Button).pressed.connect(hide)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause_menu"):
		hide()
		get_viewport().set_input_as_handled()


## `action` names the button that calls `on_confirmed`.
func ask(question: String, action: String, on_confirmed: Callable) -> void:
	_question.text = question
	_yes.text = action
	_on_confirmed = on_confirmed
	show()


func _confirm() -> void:
	hide()
	_on_confirmed.call()
