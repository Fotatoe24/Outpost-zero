class_name FactoryOverview
extends Control
## Tab screen: item rates with graphs, power networks, the threat and stopped machines. Clicking a
## stopped machine moves the camera to it.

const REFRESH_SECONDS := 0.25
const ICON_SIDE := 24.0

@export var runner: SimulationRunner
@export var player: Player

var _until_refresh: float = 0.0
## Item ID -> labels for the amount made and used.
var _item_labels: Dictionary[StringName, Array] = {}
## Item ID -> graph below its name.
var _item_graphs: Dictionary[StringName, ProductionGraph] = {}
## One row for each power network, with a line below for what else there is to say.
var _network_rows: Array[StatRow] = []
var _network_notes: Array[Label] = []
## Hidden in peaceful games.
var _threat_row := StatRow.new("Smoke", UiColors.RED)
var _stopped_buttons: Dictionary[int, Button] = {}

@onready var _measuring: Label = %Measuring
@onready var _items: GridContainer = %Items
@onready var _power: Label = %Power
@onready var _networks: VBoxContainer = %Networks
@onready var _threat: VBoxContainer = %Threat
@onready var _stopped_title: Label = %StoppedTitle
@onready var _stopped: VBoxContainer = %Stopped


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
	for item: ItemDefinition in Diagnostics.get_machine_items():
		var icon := ItemIcon.new(item, ICON_SIDE)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_items.add_child(icon)
		_add_item_name(item)
		_item_labels[item.id] = [_add_item_label("", UiColors.GREEN), _add_item_label("", UiColors.ORANGE)]
	_threat.add_child(_threat_row)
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
		_item_graphs[item_id].amounts = simulation.production.get_series(item_id)
	_refresh_power(simulation.get_power_networks())
	_threat.visible = simulation.combat.difficulty.has_enemies
	_threat_row.show_value("%d%%" % roundi(simulation.combat.get_threat_share() * 100.0), simulation.combat.get_threat_share())
	_refresh_stopped(simulation)


func _refresh_power(networks: Array[PowerSolver.Network]) -> void:
	_power.visible = networks.is_empty()
	while _network_rows.size() < networks.size():
		_add_network_row()
	for index: int in _network_rows.size():
		_network_rows[index].visible = index < networks.size()
		_network_notes[index].visible = _network_rows[index].visible
		if index >= networks.size():
			continue
		var network: PowerSolver.Network = networks[index]
		var share: float = float(network.used_kw) / network.capacity_kw if network.capacity_kw > 0 else 0.0
		_network_rows[index].show_value("%d / %d kW" % [network.used_kw, network.capacity_kw], share)
		var notes: Array[String] = []
		if network.needed_kw > network.get_available_kw():
			notes.append("Needs %d kW" % network.needed_kw)
		if not network.batteries.is_empty():
			notes.append("Batteries %d%% full" % roundi(network.get_charge_share() * 100.0))
		_network_notes[index].text = ", ".join(notes)
		_network_notes[index].visible = not notes.is_empty()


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


func _add_item_name(item: ItemDefinition) -> void:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 0)
	var label := Label.new()
	label.text = item.display_name
	cell.add_child(label)
	_item_graphs[item.id] = ProductionGraph.new()
	cell.add_child(_item_graphs[item.id])
	_items.add_child(cell)


func _add_item_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"StrongLabel"
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = 64.0
	_items.add_child(label)
	return label


func _add_network_row() -> void:
	var row := StatRow.new("Network %d" % (_network_rows.size() + 1), UiColors.BLUE)
	_networks.add_child(row)
	_network_rows.append(row)
	var note := Label.new()
	note.theme_type_variation = &"DimLabel"
	_networks.add_child(note)
	_network_notes.append(note)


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
