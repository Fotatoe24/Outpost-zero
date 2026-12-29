class_name EndingPanel
extends Control
## Appears when someone answers the Beacon. The game goes on.

@export var runner: SimulationRunner

@onready var _time: Label = %Time


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
	(%Continue as Button).pressed.connect(hide)
	runner.simulation.help_called.connect(_open)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel_build"):
		hide()
		get_viewport().set_input_as_handled()


func _open() -> void:
	var summary := SaveSlots.Summary.new()
	summary.day = runner.simulation.clock.get_day()
	summary.playtime = runner.simulation.playtime
	summary.is_readable = true
	_time.text = summary.get_text()
	show()
