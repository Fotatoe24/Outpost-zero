class_name ControlsPanel
extends Control
## F1 screen: a list of all controls.

const CONTROLS: Array[Array] = [
	["WASD or arrow keys", "Walk"],
	["E (hold)", "Gather, search, dismantle, fight, repair, sleep"],
	["F / G / H", "Eat / drink / use medicine"],
	["Click the health bar", "Use a medkit"],
	["E", "Get into a vehicle, and out again"],
	["W / S / A / D", "In a vehicle: drive / brake, go back / steer"],
	["H / L", "In a vehicle: honk / lights"],
	["1 to 9", "Pick a building from the open tab"],
	["Left click", "Place a building, or open one nearby"],
	["Left click and drag", "Place a line of conveyors"],
	["Click a slot", "Move 1 item, in a machine's window"],
	["Shift+click a slot", "Move all of them"],
	["Right click a slot", "Take an item back out of a machine"],
	["R", "Rotate conveyors and gates"],
	["Q", "Pick the building under the mouse"],
	["X", "Remove the building under the mouse"],
	["Ctrl+Z", "Undo the last placing or removing"],
	["Ctrl+C / Ctrl+V", "Copy / paste a machine's settings"],
	["Right click or Esc", "Stop building, close panels"],
	["Esc", "Pause, if nothing is open"],
	["Mouse wheel", "Zoom"],
	["Tab", "Factory overview"],
	["Y", "Research"],
	["M", "Map: travel, drag, zoom, right click to mark"],
	["J / P / I", "Journal / workers / gear"],
	["O", "Hide or show the objectives"],
	["F6 / F9", "Save / load"],
	["F1", "Hide or show this list"],
]
## Only in debug builds.
const TESTING_CONTROLS: Array[Array] = [
	["T", "Switch 10x speed on or off"],
	["F2", "Switch free building on or off"],
	["F3", "Find the next log"],
	["F4", "Play the ending"],
]

@export var runner: SimulationRunner

@onready var _list: GridContainer = %List


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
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
	var key := Label.new()
	key.text = input
	key.theme_type_variation = &"AccentLabel"
	_list.add_child(key)
	var description := Label.new()
	description.text = action
	_list.add_child(description)
