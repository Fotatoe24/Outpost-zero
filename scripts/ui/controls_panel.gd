class_name ControlsPanel
extends Control
## F1 screen: a list of all controls.

const CONTROLS: Array[Array] = [
	["WASD or arrow keys", "Walk"],
	["E (hold)", "Gather, or sleep beside a shelter at night"],
	["1 / 2", "Eat / drink"],
	["Left click", "Place a building, or open one nearby"],
	["Left click and drag", "Place a line of conveyors"],
	["R", "Rotate conveyors"],
	["X", "Remove the building under the mouse"],
	["Right click or Esc", "Stop building, close panels"],
	["Esc", "Pause, if nothing is open"],
	["Mouse wheel", "Zoom"],
	["Tab", "Factory overview"],
	["Y", "Research"],
	["O", "Hide or show the objectives"],
	["F6 / F9", "Save / load"],
	["F1", "Hide or show this list"],
]
## Only in debug builds.
const TESTING_CONTROLS: Array[Array] = [
	["T", "Switch 10x speed on or off"],
	["F2", "Switch free building on or off"],
]

@export var runner: SimulationRunner

@onready var _list: GridContainer = %List


func _ready() -> void:
	for control: Array in CONTROLS:
		_add_control(control[0], control[1])
	if runner.allows_testing:
		for control: Array in TESTING_CONTROLS:
			_add_control(control[0], control[1])
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_controls"):
		visible = not visible
	elif visible and event.is_action_pressed("cancel_build"):
		hide()
		get_viewport().set_input_as_handled()


func _add_control(input: String, action: String) -> void:
	for text: String in [input, action]:
		var label := Label.new()
		label.text = text
		_list.add_child(label)
