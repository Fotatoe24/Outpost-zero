class_name MachinePanel
extends Control
## Opens when a nearby building is clicked. Shows its status and moves items
## between it and the player.

## The player wants to see the research screen.
signal research_requested

const STATUS_TEXT: Dictionary[MachineState.Status, String] = {
	MachineState.Status.IDLE: "Idle, no power needed",
	MachineState.Status.WORKING: "Working",
	MachineState.Status.NO_POWER: "No power",
	MachineState.Status.NO_INPUT: "No input",
	MachineState.Status.OUTPUT_FULL: "Output full",
	MachineState.Status.NO_DEPOSIT: "No deposit",
	MachineState.Status.NOTHING_TO_GATHER: "Nothing to cut",
	MachineState.Status.SWITCHED_OFF: "Off",
	MachineState.Status.LIMIT_REACHED: "Limit reached",
}
## Longer lists scroll.
const MAX_ROWS_HEIGHT := 212.0
const WORKING_COLOR := Color("7be07b")
const IDLE_COLOR := Color("c8c8c8")
const PROBLEM_COLOR := Color("ff8a5c")

@export var runner: SimulationRunner
@export var building_manager: BuildingManager
@export var player: Player
@export var placer: BuildingPlacer
@export var build_bar: BuildBar
@export var range_outline: PowerRangeOutline

## Null while closed.
var _machine: MachineState
var _rows: Array[ItemRow] = []
## The recipe the rows are for.
var _shown_recipe: RecipeDefinition
## The technology the rows are for, in a Research Station.
var _shown_technology: TechnologyDefinition

@onready var _title: Label = %Title
@onready var _status: Label = %Status
@onready var _progress: ProgressBar = %Progress
@onready var _reason: Label = %Reason
@onready var _rate: Label = %Rate
@onready var _busy: Label = %Busy
@onready var _supplies: Label = %Supplies
@onready var _power: Label = %Power
@onready var _network: Label = %Network
@onready var _trees: Label = %Trees
@onready var _research_button: Button = %ResearchButton
@onready var _status_tab: Control = %StatusTab
@onready var _settings_tab: MachineSettings = %SettingsTab
@onready var _status_button: Button = %StatusButton
@onready var _settings_button: Button = %SettingsButton
@onready var _scroll: ScrollContainer = %Scroll
@onready var _row_parent: VBoxContainer = %Rows


func _ready() -> void:
	(%Close as Button).pressed.connect(close)
	_status_button.pressed.connect(_show_tab.bind(false))
	_settings_button.pressed.connect(_show_tab.bind(true))
	_research_button.pressed.connect(research_requested.emit)
	runner.simulation.buildings.building_removed.connect(_on_building_removed)
	hide()


func _process(_delta: float) -> void:
	if _machine == null:
		return
	if placer.is_active() or not _is_in_reach(_machine.building):
		close()
	else:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if placer.is_active():
		return
	if event.is_action_pressed("interact"):
		_open_under_mouse()
	elif event.is_action_pressed("cancel_build"):
		close()


func close() -> void:
	if _machine != null:
		_machine = null
		range_outline.hide()
		hide()


func _open_under_mouse() -> void:
	close()
	var building: PlacedBuilding = building_manager.get_building_at_point(placer.get_global_mouse_position())
	if building == null or not building.definition.holds_items():
		return
	if not _is_in_reach(building):
		build_bar.show_status("Too far away")
		return
	_open(runner.simulation.machines[building.id])


func _open(machine: MachineState) -> void:
	_machine = machine
	var definition: BuildingDefinition = machine.definition
	_title.text = definition.display_name
	_progress.visible = not machine.is_storage() and not definition.needs_daylight
	var is_source: bool = definition.power_output_kw > 0
	_power.visible = definition.power_use_kw > 0 or is_source
	_network.visible = is_source
	# Solar panels and batteries make and burn no items.
	var has_rates: bool = not machine.is_storage() and (definition.recipe != null or not is_source)
	_rate.visible = has_rates
	_busy.visible = has_rates and machine.research == null
	_research_button.visible = machine.research != null
	_supplies.visible = not definition.supply_capacity.is_empty()
	range_outline.hide()
	if definition.get_range() > 0:
		range_outline.show_range(machine.building.get_footprint(), definition.get_range())
	_trees.visible = machine.gather_area != null
	_status_button.visible = not machine.is_storage()
	_settings_button.visible = not machine.is_storage()
	if not machine.is_storage():
		_settings_tab.setup(runner.simulation, machine)
	_show_tab(false)
	_create_rows()
	_refresh()
	show()


func _show_tab(is_settings: bool) -> void:
	_status_tab.visible = not is_settings
	_settings_tab.visible = is_settings
	_status_button.set_pressed_no_signal(not is_settings)
	_settings_button.set_pressed_no_signal(is_settings)


## Products of an earlier recipe that are still inside get a row too.
func _create_rows() -> void:
	_shown_recipe = _machine.recipe
	_shown_technology = _machine.research.current if _machine.research != null else null
	for row: ItemRow in _rows:
		_row_parent.remove_child(row)
		row.queue_free()
	_rows.clear()
	for item: ItemDefinition in ItemCatalog.get_all():
		var limits: Dictionary[StringName, int] = _machine.input.item_limits
		var is_stored: bool = _machine.is_storage() and (limits.is_empty() or limits.has(item.id))
		if is_stored or _machine.can_use(item.id):
			_add_row(item, _machine.input, true, _machine.research == null)
		if not _machine.is_storage() and (_machine.produces.has(item.id) or _machine.output.get_count(item.id) > 0):
			_add_row(item, _machine.output, false, true)
	var height: float = _row_parent.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(height, MAX_ROWS_HEIGHT)
	_scroll.scroll_vertical = 0


func _add_row(item: ItemDefinition, items: Inventory, can_insert: bool, can_take: bool) -> void:
	var row := ItemRow.new(item, items, runner.simulation.player_inventory, can_insert, can_take)
	var simulation: Simulation = runner.simulation
	row.insert_requested.connect(
		func(amount: int) -> void: simulation.insert_items(_machine, item.id, amount)
	)
	_row_parent.add_child(row)
	_rows.append(row)


func _refresh() -> void:
	if not _machine.definition.supply_capacity.is_empty():
		_refresh_supplies()
	elif _machine.is_storage():
		_status.text = "Holding %d / %d items" % [_machine.input.get_total(), _machine.input.capacity]
		_status.modulate = IDLE_COLOR
	else:
		_status.text = STATUS_TEXT[_machine.status]
		if _machine.status == MachineState.Status.IDLE and _machine.building.is_hand_loaded():
			_status.text = "Idle, insert items to start"
		elif _machine.status == MachineState.Status.IDLE and _machine.definition.fills_up:
			_status.text = "Full"
		elif _machine.status == MachineState.Status.IDLE and _machine.research != null:
			_status.text = "Idle, choose a technology"
		elif _machine.is_battery() and _machine.is_on:
			_status.text = _describe_battery()
		elif _machine.definition.needs_daylight and runner.simulation.clock.is_night():
			_status.text = "Idle, no sunlight"
		match _machine.status:
			MachineState.Status.WORKING:
				_status.modulate = WORKING_COLOR
			MachineState.Status.IDLE, MachineState.Status.SWITCHED_OFF, MachineState.Status.LIMIT_REACHED:
				_status.modulate = IDLE_COLOR
			_:
				_status.modulate = PROBLEM_COLOR
		_progress.value = float(_machine.progress) / _machine.duration
		if _machine.is_battery():
			_progress.value = float(_machine.charge) / _machine.get_charge_capacity()
		_refresh_power()
		if _machine.research != null:
			_refresh_research()
		elif _rate.visible:
			_refresh_rates()
		_settings_tab.refresh()
	if _machine.gather_area != null:
		_trees.text = "%ss in range: %d, cut down: %d" % [
			_machine.gather_area.definition.display_name,
			_machine.gather_area.get_count(), _machine.gather_area.get_empty_count()
		]
	if _machine.recipe != _shown_recipe and not _machine.definition.uses_any_recipe:
		_create_rows()
	var reason: String = Diagnostics.explain(runner.simulation, _machine)
	_reason.text = reason
	_reason.visible = not reason.is_empty()
	if _network.visible:
		_refresh_network()
	for row: ItemRow in _rows:
		row.refresh()


func _refresh_power() -> void:
	var building: PlacedBuilding = _machine.building
	if _machine.is_battery():
		_power.text = "Holds %d kW for %d s" % [building.get_power_output(), roundi(building.definition.battery_seconds)]
	elif building.definition.needs_daylight:
		_power.text = "Supplies %d kW by day" % building.get_power_output()
	elif _machine.is_generator():
		_power.text = "Supplies %d kW within %d tiles" % [building.get_power_output(), building.definition.power_range]
	else:
		_power.text = "Uses %d kW" % building.get_power_use()


func _describe_battery() -> String:
	var percent: int = 100 * _machine.charge / _machine.get_charge_capacity()
	if _machine.flow_kw > 0:
		return "%d%% full, supplying %d kW" % [percent, _machine.flow_kw]
	if _machine.flow_kw < 0:
		return "%d%% full, charging with %d kW" % [percent, -_machine.flow_kw]
	return "%d%% full" % percent


func _refresh_research() -> void:
	var current: TechnologyDefinition = _machine.research.current
	_rate.visible = current != null
	if current != null:
		var percent: int = 100 * _machine.progress / _machine.duration
		_rate.text = "%s: %d%% of %d s" % [current.display_name, percent, roundi(current.seconds)]
	if current != _shown_technology:
		_create_rows()


func _refresh_supplies() -> void:
	var simulation: Simulation = runner.simulation
	_status.text = "Used automatically within %d tiles" % simulation.survival_settings.supply_reach
	_status.modulate = IDLE_COLOR
	var lines: Array[String] = []
	for item: ItemDefinition in ItemCatalog.get_all():
		if _machine.input.item_limits.has(item.id):
			var amount: String = "%d / %d" % [_machine.input.get_count(item.id), _machine.input.item_limits[item.id]]
			var minutes: float = Diagnostics.get_supply_minutes(simulation, _machine, item)
			lines.append("%s: %s, lasts %d min" % [item.display_name, amount, int(minutes)])
	_supplies.text = "\n".join(lines)


## Generators and campfires show what they burn, since they make no items.
func _refresh_rates() -> void:
	var history: RateHistory = _machine.history
	var items: Dictionary[StringName, int] = _machine.consumes if not _machine.has_output() else _machine.produces
	var amount: int = 0
	for count: int in items.values():
		amount += count
	_rate.text = "%s: %s of %s" % [
		"%s burned" % ItemCatalog.find(items.keys()[0]).display_name if not _machine.has_output() else "Output",
		Diagnostics.format_rate(Diagnostics.get_cycles(_machine) * amount),
		Diagnostics.format_rate(Diagnostics.get_max_cycles(_machine) * amount),
	]
	_busy.text = "Busy: %d%%" % roundi(Diagnostics.get_busy_share(_machine) * 100.0)
	if not history.is_complete():
		_busy.text += " (measuring, %d of %d s)" % [history.seconds, RateHistory.WINDOW_SECONDS]


## Totals for all running generators sharing power with this one.
func _refresh_network() -> void:
	var network: PowerSolver.Network = runner.simulation.get_power_network(_machine)
	var made: int = network.capacity_kw if network != null else 0
	var used: int = network.used_kw if network != null else 0
	_network.text = "Total power made: %d kW, used: %d kW" % [made, used]


func _is_in_reach(building: PlacedBuilding) -> bool:
	var feet: Vector2 = Grid.screen_to_grid(player.global_position)
	return Grid.get_distance(feet, building.get_footprint()) <= runner.simulation.player_settings.reach


func _on_building_removed(building: PlacedBuilding) -> void:
	if _machine != null and _machine.building == building:
		close()
