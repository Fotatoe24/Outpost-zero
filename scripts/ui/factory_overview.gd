class_name FactoryOverview
extends Control
## Tab screen: item rates, power networks and stopped machines. Clicking a
## stopped machine moves the camera to it.

const REFRESH_SECONDS := 0.25

@export var runner: SimulationRunner
@export var player: Player

var _until_refresh: float = 0.0
## Item ID -> labels for the amount made and used.
var _item_labels: Dictionary[StringName, Array] = {}
var _stopped_buttons: Dictionary[int, Button] = {}

@onready var _measuring: Label = %Measuring
@onready var _items: GridContainer = %Items
@onready var _power: Label = %Power
@onready var _stopped_title: Label = %StoppedTitle
@onready var _stopped: VBoxContainer = %Stopped


func _ready() -> void:
	for item: ItemDefinition in Diagnostics.get_machine_items():
		_add_item_label(item.display_name)
		_item_labels[item.id] = [_add_item_label(""), _add_item_label("")]
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_until_refresh -= delta
	if _until_refresh <= 0.0:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_overview"):
		visible = not visible
		if visible:
			_refresh()
	elif event.is_action_pressed("cancel_build"):
		hide()


func _refresh() -> void:
	_until_refresh = REFRESH_SECONDS
	var simulation: Simulation = runner.simulation
	var seconds: int = Diagnostics.get_measured_seconds(simulation)
	_measuring.visible = seconds < RateHistory.WINDOW_SECONDS
	_measuring.text = "Still measuring: %d of %d seconds" % [seconds, RateHistory.WINDOW_SECONDS]
	for item_id: StringName in _item_labels:
		var made: int = Diagnostics.get_total_made(simulation, item_id)
		var used: int = Diagnostics.get_total_used(simulation, item_id)
		_item_labels[item_id][0].text = Diagnostics.format_rate(made)
		_item_labels[item_id][1].text = Diagnostics.format_rate(used)
	_refresh_power(simulation.get_power_networks())
	_refresh_stopped(simulation)


func _refresh_power(networks: Array[PowerSolver.Network]) -> void:
	var lines: Array[String] = []
	for index: int in networks.size():
		var network: PowerSolver.Network = networks[index]
		var line: String = "Network %d: made %d kW, used %d kW" % [index + 1, network.capacity_kw, network.used_kw]
		if not network.batteries.is_empty():
			line += ", batteries %d%%" % roundi(network.get_charge_share() * 100.0)
		if network.needed_kw > network.get_available_kw():
			line += ", needs %d kW" % network.needed_kw
		lines.append(line)
	_power.text = "\n".join(lines) if not lines.is_empty() else "No generator is ready to run"


func _refresh_stopped(simulation: Simulation) -> void:
	var stopped: Array[MachineState] = Diagnostics.get_stopped_machines(simulation)
	_stopped_title.text = "Stopped machines: %d" % stopped.size()
	var ids: Array[int] = []
	for machine: MachineState in stopped:
		ids.append(machine.building.id)
	# Buttons are only replaced when the list changes, so clicks aren't lost.
	if ids != _stopped_buttons.keys():
		for button: Button in _stopped_buttons.values():
			button.queue_free()
		_stopped_buttons.clear()
		for id: int in ids:
			_stopped_buttons[id] = _add_stopped_button(id)
	for machine: MachineState in stopped:
		var text: String = "%s: %s" % [machine.definition.display_name, Diagnostics.explain(simulation, machine)]
		_stopped_buttons[machine.building.id].text = text


func _add_item_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items.add_child(label)
	return label


func _add_stopped_button(id: int) -> Button:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_show_machine.bind(id))
	_stopped.add_child(button)
	return button


func _show_machine(id: int) -> void:
	# It may have been removed since the last refresh.
	if runner.simulation.machines.has(id):
		var building: PlacedBuilding = runner.simulation.machines[id].building
		player.show_point(Grid.get_footprint_center(building.get_footprint()))
