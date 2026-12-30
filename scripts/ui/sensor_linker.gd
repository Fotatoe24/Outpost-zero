class_name SensorLinker
extends Control
## Shows what the sensor whose window is open watches and switches, as lines. Also
## lets the player click other buildings for that.

enum Mode { NONE, WATCH, SWITCH }

const PROMPTS: Dictionary[Mode, String] = {
	Mode.WATCH: "Click the building to watch, within %d tiles",
	Mode.SWITCH: "Click machines within %d tiles. Right click when done",
}
const PROBLEMS: Dictionary[Sensors.Problem, String] = {
	Sensors.Problem.NO_ITEMS: "There are no items to watch in it",
	Sensors.Problem.TOO_FAR: "Too far from the sensor",
	Sensors.Problem.NO_MACHINE: "It can't be switched on and off",
	Sensors.Problem.TAKEN: "Another sensor switches it",
}
const LINE_WIDTH := 3.0
const DOT_RADIUS := 5.0

@export var runner: SimulationRunner
@export var building_manager: BuildingManager
@export var build_bar: BuildBar
@export var machine_panel: MachinePanel

var _mode := Mode.NONE
var _sensor: MachineState
## The building under the mouse, or null.
var _pointed: PlacedBuilding

@onready var _panel: Control = %Panel
@onready var _prompt: Label = %Prompt


func _ready() -> void:
	machine_panel.links_requested.connect(start)
	_panel.hide()


func _process(_delta: float) -> void:
	var sensor: MachineState = machine_panel.get_sensor()
	if sensor == null and _sensor == null:
		return
	if sensor != _sensor:
		stop()
	_sensor = sensor
	_pointed = null
	if _mode != Mode.NONE and get_viewport().gui_get_hovered_control() == null:
		_pointed = building_manager.get_building_at_point(building_manager.get_global_mouse_position())
	queue_redraw()


## Before the building placer and the machine's window, which would use the click.
func _unhandled_input(event: InputEvent) -> void:
	if _mode == Mode.NONE:
		return
	if event is InputEventMouseButton and event.is_action_pressed("interact"):
		var click: Vector2 = (event as InputEventMouseButton).position
		_pick(building_manager.get_building_at_point(building_manager.get_canvas_transform().affine_inverse() * click))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel_build"):
		stop()
		get_viewport().set_input_as_handled()


func start(sensor: MachineState, mode: Mode) -> void:
	_sensor = sensor
	_mode = mode
	_prompt.text = PROMPTS[mode] % sensor.definition.sensor_range
	_panel.show()


func stop() -> void:
	_mode = Mode.NONE
	_panel.hide()


func _pick(building: PlacedBuilding) -> void:
	if building == null:
		return
	var problem: Sensors.Problem = _get_problem(building)
	if problem != Sensors.Problem.NONE:
		build_bar.show_error(PROBLEMS[problem])
	elif _mode == Mode.WATCH:
		runner.simulation.sensors.watch(_sensor, building)
		stop()
	else:
		runner.simulation.sensors.toggle(_sensor, building)


func _get_problem(building: PlacedBuilding) -> Sensors.Problem:
	var sensors: Sensors = runner.simulation.sensors
	if _mode == Mode.WATCH:
		return sensors.get_watch_problem(_sensor, building)
	return sensors.get_switch_problem(_sensor, building)


## Machines that are off have another color than those that are on.
func _draw() -> void:
	if _sensor == null:
		return
	var machines: Dictionary[int, MachineState] = runner.simulation.machines
	for id: int in _sensor.sensor.machines:
		_draw_link(machines[id].building, UiColors.GREEN if machines[id].is_on else UiColors.ORANGE)
	if _sensor.sensor.watched != SensorState.NOTHING:
		_draw_link(machines[_sensor.sensor.watched].building, UiColors.BLUE)
	if _pointed != null:
		var is_possible: bool = _get_problem(_pointed) == Sensors.Problem.NONE
		_draw_outline(_pointed, UiColors.GOLD if is_possible else UiColors.RED)


func _draw_link(building: PlacedBuilding, color: Color) -> void:
	_draw_outline(building, color)
	var to_view: Transform2D = building_manager.get_canvas_transform()
	var from: Vector2 = to_view * Grid.get_footprint_center(_sensor.building.get_footprint())
	var to: Vector2 = to_view * Grid.get_footprint_center(building.get_footprint())
	draw_line(from, to, color, LINE_WIDTH)
	draw_circle(to, DOT_RADIUS, color)


func _draw_outline(building: PlacedBuilding, color: Color) -> void:
	FootprintOutline.draw(self, building_manager.get_canvas_transform(), building.get_footprint(), color)
