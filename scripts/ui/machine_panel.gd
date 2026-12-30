class_name MachinePanel
extends Control
## Opens when a nearby building is clicked. Shows its status and moves items
## between it and the player. Ctrl+C and Ctrl+V copy settings from the machine under
## the mouse, or the one that is open, to another, also those of filter splitters.

## The player wants to see the research screen.
signal research_requested
## The player wants to see what they wear.
signal gear_requested
## The player wants to click what a sensor watches or switches.
signal links_requested(sensor: MachineState, mode: SensorLinker.Mode)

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
	MachineState.Status.DAMAGED: "Damaged",
}
## Slots in a row, for storage and for the inputs of a machine.
const STORAGE_COLUMNS := 6
## With more items than this, storage gets more slots in a row to stay low enough.
const MANY_ITEMS := 18
const MANY_COLUMNS := 8
const INPUT_COLUMNS := 2
## Those of a machine are larger than usual.
const MACHINE_SLOT_SIDE := 54.0

@export var runner: SimulationRunner
@export var building_manager: BuildingManager
@export var player: Player
@export var placer: BuildingPlacer
@export var build_bar: BuildBar
@export var range_outline: PowerRangeOutline

## Null while closed.
var _machine: MachineState
## Slots by item ID. Those of a storage are inputs.
var _input_slots: Dictionary[StringName, ItemSlot] = {}
var _output_slots: Dictionary[StringName, ItemSlot] = {}
## The player's items, only shown for storage.
var _player_slots: Dictionary[StringName, ItemSlot] = {}
## What was copied, and from what type of machine. Null if nothing was.
var _copied_settings: Dictionary = {}
var _copied_from: BuildingDefinition

@onready var _title: TitleBar = %Title
@onready var _picture: TextureRect = %Picture
@onready var _dot: Panel = %Dot
@onready var _status: Label = %Status
@onready var _reason: Label = %Reason
@onready var _detail: Label = %Detail
@onready var _tip: Label = %Tip
@onready var _recipe_row: Control = %RecipeRow
@onready var _inputs: GridContainer = %Inputs
@onready var _outputs: GridContainer = %Outputs
@onready var _cycle: Label = %Cycle
@onready var _progress: ColorBar = %Progress
@onready var _storage: Control = %Storage
@onready var _inside_title: Label = %InsideTitle
@onready var _inside: GridContainer = %Inside
@onready var _player_items: GridContainer = %PlayerItems
@onready var _rate: StatRow = %Rate
@onready var _busy: StatRow = %Busy
@onready var _charge: StatRow = %Charge
@onready var _power: StatRow = %Power
@onready var _network: StatRow = %Network
@onready var _notes: Label = %Notes
@onready var _research_button: Button = %ResearchButton
@onready var _gear_button: Button = %GearButton
@onready var _status_tab: Control = %StatusTab
@onready var _settings_tab: MachineSettings = %SettingsTab
@onready var _take_all_button: Button = %TakeAll
@onready var _fill_button: Button = %Fill
@onready var _settings_button: Button = %SettingsButton


func _ready() -> void:
	_title.closed.connect(close)
	_inputs.columns = INPUT_COLUMNS
	_take_all_button.pressed.connect(_take_all)
	_fill_button.pressed.connect(_fill)
	_settings_button.toggled.connect(_show_settings)
	_research_button.pressed.connect(research_requested.emit)
	_gear_button.pressed.connect(gear_requested.emit)
	_settings_tab.links_requested.connect(func(mode: SensorLinker.Mode) -> void: links_requested.emit(_machine, mode))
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
	elif event.is_action_pressed("copy_settings", false, true):
		_copy_settings()
	elif event.is_action_pressed("paste_settings", false, true):
		_paste_settings()
	elif event.is_action_pressed("cancel_build"):
		close()


func close() -> void:
	if _machine != null:
		_machine = null
		range_outline.hide()
		hide()


## The sensor that is open, or null.
func get_sensor() -> MachineState:
	return _machine if _machine != null and _machine.sensor != null else null


func _copy_settings() -> void:
	var building: PlacedBuilding = _get_pointed_building()
	if building == null:
		build_bar.show_error("Point at a machine to copy its settings")
		return
	_copied_settings = runner.simulation.get_building_settings(building.id)
	_copied_from = building.definition
	build_bar.show_status("Copied the settings of the %s" % _copied_from.display_name)


func _paste_settings() -> void:
	var building: PlacedBuilding = _get_pointed_building()
	if _copied_from == null:
		build_bar.show_error("Copy settings with Ctrl+C first")
	elif building == null or building.definition != _copied_from:
		build_bar.show_error("These settings are for a %s" % _copied_from.display_name)
	elif not _is_in_reach(building):
		build_bar.show_error("Too far away")
	else:
		runner.simulation.apply_building_settings(building.id, _copied_settings)
		build_bar.show_status("Pasted the settings")


## The building under the mouse, or else the one that is open. Null if it has no
## settings.
func _get_pointed_building() -> PlacedBuilding:
	var pointed: PlacedBuilding = _machine.building if _machine != null else null
	if get_viewport().gui_get_hovered_control() == null:
		var building: PlacedBuilding = building_manager.get_building_at_point(placer.get_global_mouse_position())
		if building != null:
			pointed = building
	return pointed if pointed != null and not runner.simulation.get_building_settings(pointed.id).is_empty() else null


func _open_under_mouse() -> void:
	close()
	var building: PlacedBuilding = building_manager.get_building_at_point(placer.get_global_mouse_position())
	if building == null or not building.definition.holds_items():
		return
	if not _is_in_reach(building):
		build_bar.show_error("Too far away")
		return
	_open(runner.simulation.machines[building.id])


func _open(machine: MachineState) -> void:
	_machine = machine
	var definition: BuildingDefinition = machine.definition
	_title.title = definition.display_name if machine.dock == null else "%s %d" % [definition.display_name, machine.dock.number]
	var is_source: bool = definition.power_output_kw > 0
	# Solar panels and batteries make and burn no items.
	var has_items: bool = not machine.is_storage() and (definition.recipe != null or not is_source)
	if definition.acts() or definition.only_at_night:
		has_items = not definition.action_item.is_empty()
	has_items = has_items and machine.sensor == null
	_recipe_row.visible = has_items
	_storage.visible = machine.is_storage()
	_rate.visible = has_items and machine.research == null and not definition.is_beacon and not definition.acts() and not definition.is_garage()
	_rate.title = "Output" if machine.has_output() else "Burned"
	_busy.visible = _rate.visible
	_charge.visible = machine.is_battery()
	_power.visible = definition.power_use_kw > 0 or is_source
	_network.visible = is_source
	_research_button.visible = machine.research != null
	_gear_button.visible = definition.repairs_gear and runner.simulation.gear.has_wear
	_take_all_button.visible = machine.is_storage() or _rate.visible or ((definition.acts() or definition.is_garage()) and has_items)
	_fill_button.visible = machine.is_storage() or definition.input_capacity > 0 or machine.research != null
	_settings_button.visible = not machine.is_storage() or machine.dock != null
	if _settings_button.visible:
		_settings_tab.setup(runner.simulation, machine)
	range_outline.hide()
	if definition.get_range() > 0:
		range_outline.show_range(machine.building.get_footprint(), definition.get_range())
	# A new sensor needs some first.
	var needs_settings: bool = machine.sensor != null and not machine.sensor.is_ready()
	_settings_button.set_pressed_no_signal(needs_settings)
	_show_settings(needs_settings)
	_refresh()
	show()


func _show_settings(is_settings: bool) -> void:
	_status_tab.visible = not is_settings
	_settings_tab.visible = is_settings


## The slot to click to put an item in, or null.
func get_insert_slot(item_id: StringName) -> ItemSlot:
	return (_player_slots if _machine.is_storage() else _input_slots).get(item_id)


## The slot to click to take an item out, or null.
func get_take_slot(item_id: StringName) -> ItemSlot:
	return (_input_slots if _machine.is_storage() else _output_slots).get(item_id)


func _insert(item_id: StringName, amount: int) -> void:
	var simulation: Simulation = runner.simulation
	var item_name: String = ItemCatalog.find(item_id).display_name.to_lower()
	if simulation.player_inventory.get_count(item_id) == 0:
		build_bar.show_error("You have no %s" % item_name)
	elif not _machine.input.has_space_for_item(item_id):
		build_bar.show_error("No room for more %s" % item_name)
	else:
		simulation.insert_items(_machine, item_id, amount)


func _take(from: Inventory, item_id: StringName, amount: int) -> void:
	if from.get_count(item_id) == 0:
		build_bar.show_error("Nothing to take")
	else:
		from.move_to(runner.simulation.player_inventory, item_id, amount)


## What the machine made. Everything inside if it makes nothing.
func _take_all() -> void:
	var from: Inventory = _machine.output if _machine.has_output() and not _machine.is_storage() else _machine.input
	if from.get_total() == 0:
		build_bar.show_error("Nothing to take")
	else:
		from.move_all_to(runner.simulation.player_inventory)


## Puts in as much as fits of everything the machine can use.
func _fill() -> void:
	var player_inventory: Inventory = runner.simulation.player_inventory
	var before: int = player_inventory.get_total()
	for item_id: StringName in _get_insertable_items():
		runner.simulation.insert_items(_machine, item_id, player_inventory.get_count(item_id))
	if player_inventory.get_total() == before:
		build_bar.show_error("Nothing to put in")


func _get_insertable_items() -> Array[StringName]:
	var limits: Dictionary[StringName, int] = _machine.input.item_limits
	return _filter_items(func(id: StringName) -> bool:
		return _machine.can_use(id) or (_machine.is_storage() and (limits.is_empty() or limits.has(id)))
	)


## Item IDs in display order.
func _filter_items(is_wanted: Callable) -> Array[StringName]:
	var ids: Array[StringName] = []
	for item: ItemDefinition in ItemCatalog.get_all():
		if is_wanted.call(item.id):
			ids.append(item.id)
	return ids


## Storage has a slot for every item the player ever had, so that slots don't move
## while items do. Gear and vehicle parts only have one while there are some.
func _refresh_slots() -> void:
	var player_inventory: Inventory = runner.simulation.player_inventory
	var seen: Dictionary[StringName, bool] = runner.simulation.progress.seen_items
	var limits: Dictionary[StringName, int] = _machine.input.item_limits
	var insertable: Array[StringName] = _get_insertable_items()
	_fill_button.disabled = insertable.is_empty()
	if _machine.is_storage():
		var shown: Array[StringName] = insertable.filter(func(id: StringName) -> bool:
			return not limits.is_empty() or seen.has(id) or _machine.input.get_count(id) > 0
		)
		var inside: Array[StringName] = _leave_out_missing(shown, _machine.input)
		var held: Array[StringName] = _leave_out_missing(shown, player_inventory)
		var columns: int = STORAGE_COLUMNS if maxi(inside.size(), held.size()) <= MANY_ITEMS else MANY_COLUMNS
		_inside.columns = columns
		_player_items.columns = columns
		_update_slots(_input_slots, _inside, inside, _on_storage_slot_clicked, "Click: take 1\nShift+click: take all")
		_update_slots(_player_slots, _player_items, held, _on_input_slot_clicked, "Click: put in 1\nShift+click: put in all")
	else:
		var hint: String = "Click: put in 1\nShift+click: put in all"
		if _machine.research == null:
			hint += "\nRight click: take 1 back"
		_update_slots(_input_slots, _inputs, insertable, _on_input_slot_clicked, hint)
		# Products of an earlier recipe that are still inside get a slot too.
		var products: Array[StringName] = _filter_items(func(id: StringName) -> bool:
			return _machine.produces.has(id) or _machine.output.get_count(id) > 0
		)
		_update_slots(_output_slots, _outputs, products, _on_output_slot_clicked, "Click: take 1\nShift+click: take all")
	for item_id: StringName in _input_slots:
		_input_slots[item_id].show_count(_machine.input.get_count(item_id), limits.get(item_id, 0))
	for item_id: StringName in _output_slots:
		_output_slots[item_id].show_count(_machine.output.get_count(item_id))
	for item_id: StringName in _player_slots:
		_player_slots[item_id].show_count(player_inventory.get_count(item_id))


func _leave_out_missing(ids: Array[StringName], inventory: Inventory) -> Array[StringName]:
	return ids.filter(
		func(id: StringName) -> bool: return not ItemCatalog.find(id).is_rare() or inventory.get_count(id) > 0
	)


## Only replaces the slots when other items are shown.
func _update_slots(
	slots: Dictionary[StringName, ItemSlot], parent: Control, ids: Array[StringName], on_clicked: Callable, hint: String
) -> void:
	parent.visible = not ids.is_empty()
	if slots.keys() == ids and (slots.is_empty() or slots.values()[0].tooltip_text.ends_with(hint)):
		return
	for slot: ItemSlot in slots.values():
		# Not always `parent`, because storage has its slots elsewhere.
		slot.get_parent().remove_child(slot)
		slot.queue_free()
	slots.clear()
	for id: StringName in ids:
		var side: float = ItemSlot.SIDE if _machine.is_storage() else MACHINE_SLOT_SIDE
		var slot := ItemSlot.new(ItemCatalog.find(id), true, side)
		slot.tooltip_text += "\n" + hint
		slot.clicked.connect(on_clicked.bind(id))
		parent.add_child(slot)
		slots[id] = slot


func _on_input_slot_clicked(button: MouseButton, is_all: bool, item_id: StringName) -> void:
	if button == MOUSE_BUTTON_LEFT:
		_insert(item_id, runner.simulation.player_inventory.get_count(item_id) if is_all else 1)
	elif _machine.research == null and not _machine.is_storage():
		_take(_machine.input, item_id, _machine.input.get_count(item_id) if is_all else 1)


func _on_storage_slot_clicked(_button: MouseButton, is_all: bool, item_id: StringName) -> void:
	_take(_machine.input, item_id, _machine.input.get_count(item_id) if is_all else 1)


func _on_output_slot_clicked(_button: MouseButton, is_all: bool, item_id: StringName) -> void:
	_take(_machine.output, item_id, _machine.output.get_count(item_id) if is_all else 1)


func _refresh() -> void:
	_picture.texture = BuildingPicture.get_current(_machine)
	_status.text = _get_status_text()
	_dot.modulate = _get_status_color()
	_status.modulate = _dot.modulate
	_refresh_reason()
	_refresh_slots()
	_notes.text = "\n".join(_get_notes())
	_notes.visible = not _notes.text.is_empty()
	if _machine.is_storage():
		var total: int = _machine.input.get_total()
		_inside_title.text = "Inside" if not _machine.definition.supply_capacity.is_empty() else "Inside: %d / %d" % [total, _machine.input.capacity]
		if _machine.dock != null:
			_settings_tab.refresh()
		return
	_progress.value = float(_machine.progress) / _machine.duration
	var seconds: String = "%s s" % Diagnostics.format_number(float(_machine.duration) / Simulation.TICKS_PER_SECOND)
	_cycle.text = seconds
	if _machine.research != null:
		_cycle.text = "%d%% of %s" % [100 * _machine.progress / _machine.duration, seconds]
		_cycle.visible = _machine.research.current != null
		_progress.visible = _cycle.visible
	else:
		if _machine.definition.is_beacon:
			_cycle.text = "%d%% of %s" % [100 * _machine.progress / _machine.duration, seconds]
		_cycle.visible = not _machine.has_called and not _machine.definition.is_turret()
		_progress.visible = _cycle.visible
	if _rate.visible:
		_refresh_rates()
	_refresh_power()
	_settings_tab.refresh()


func _get_status_text() -> String:
	if not _machine.definition.supply_capacity.is_empty():
		return "Used within %d tiles" % runner.simulation.survival_settings.supply_reach
	if _machine.dock != null:
		return _describe_dock(_machine.dock)
	if _machine.is_storage():
		return "Full" if not _machine.input.has_space_for(1) else "Ready"
	if _machine.is_battery() and _machine.is_on and not _machine.building.is_broken():
		return _describe_battery()
	if _machine.definition.is_turret():
		if _machine.status == MachineState.Status.NO_INPUT:
			return "No ammo"
		if _machine.status in [MachineState.Status.IDLE, MachineState.Status.WORKING]:
			return "Firing" if _machine.has_task else "Ready"
	if _machine.definition.is_beacon and _machine.status == MachineState.Status.WORKING:
		return "Calling for help"
	if _machine.status == MachineState.Status.IDLE:
		if _machine.sensor != null:
			return "Idle, choose what it does"
		if _machine.definition.acts():
			return "Idle, nothing to repair"
		if _machine.definition.is_garage():
			return "Idle, no parked vehicle needs it"
		if _machine.definition.only_at_night:
			return "Idle, only on at night"
		if _machine.has_called:
			return "Done, help is on the way"
		if _machine.building.is_hand_loaded():
			return "Idle, insert items to start"
		if _machine.definition.fills_up:
			return "Full"
		if _machine.research != null:
			return "Idle, choose a technology"
		if _machine.definition.needs_daylight and runner.simulation.clock.is_night():
			return "Idle, no sunlight"
	return STATUS_TEXT[_machine.status]


func _get_status_color() -> Color:
	if _machine.is_storage():
		return UiColors.DIM
	match _machine.status:
		MachineState.Status.WORKING:
			return UiColors.GREEN
		MachineState.Status.IDLE, MachineState.Status.SWITCHED_OFF, MachineState.Status.LIMIT_REACHED:
			return UiColors.DIM
	return UiColors.RED


## The part before the colon is the reason, unless the status already says it, and
## the rest is smaller print.
func _refresh_reason() -> void:
	var parts: PackedStringArray = Diagnostics.explain(runner.simulation, _machine).split(": ", true, 1)
	_reason.text = parts[0] if parts[0] != _status.text else ""
	_detail.text = parts[1].left(1).to_upper() + parts[1].substr(1) if parts.size() > 1 else ""
	var tip: String = Diagnostics.get_tip(runner.simulation, _machine)
	_tip.text = "Tip: %s" % tip if not tip.is_empty() else ""
	for label: Label in [_reason, _detail, _tip]:
		label.visible = not label.text.is_empty()


func _describe_battery() -> String:
	if _machine.flow_kw > 0:
		return "Supplying %d kW" % _machine.flow_kw
	if _machine.flow_kw < 0:
		return "Charging with %d kW" % -_machine.flow_kw
	return "Full" if _machine.charge == _machine.get_charge_capacity() else "Not in use"


func _describe_dock(dock: DockState) -> String:
	if _machine.building.is_broken():
		return STATUS_TEXT[MachineState.Status.DAMAGED]
	if dock.vehicle == null:
		return "Ready to %s, no vehicle parked" % ("load" if dock.is_loading else "unload")
	return "%s the %s" % ["Loading" if dock.is_loading else "Unloading", dock.vehicle.definition.display_name.to_lower()]


## What only some buildings have to say.
func _get_notes() -> Array[String]:
	var simulation: Simulation = runner.simulation
	var notes: Array[String] = []
	var helper: Worker = simulation.workers.get_helper(_machine.building.id)
	if helper != null:
		notes.append(simulation.workers.settings.helper_note.format({
			"job": helper.job.display_name, "name": helper.person.name,
			"status": simulation.workers.describe_status(helper).to_lower()
		}))
	if _machine.building.damage > 0:
		var most: int = _machine.definition.max_health
		notes.append("Health: %d / %d" % [most - _machine.building.damage, most])
	if _machine.research != null and _machine.research.current != null:
		notes.append("Researching %s" % _machine.research.current.display_name)
	if _machine.definition.is_garage():
		var task: Depots.Task = simulation.depots.get_task(_machine)
		if task != null:
			var work: String = task.part.display_name.to_lower() if task.part != null else "Fuel"
			notes.append("%s: %s" % [task.vehicle.definition.display_name, work])
		var settings: VehicleSettings = simulation.vehicles.settings
		notes.append("Park within %d tiles. It replaces parts below %d%%" % [_machine.definition.vehicle_reach, roundi(settings.garage_replaces_below)])
	if _machine.dock != null and not _machine.dock.filter.is_empty():
		notes.append("Only moves %s" % ItemCatalog.find(_machine.dock.filter).display_name.to_lower())
	if _machine.is_battery():
		notes.append("Lasts %d s when full" % roundi(_machine.definition.battery_seconds))
	if _machine.definition.is_beacon and not _machine.has_called:
		if simulation.combat.difficulty.has_enemies:
			notes.append("Enemies will notice it, and come in %d waves. Damage only pauses it, but any other stop starts it over" % simulation.combat.settings.beacon_waves.size())
		else:
			notes.append("Starts over if it stops")
	if _machine.sensor != null and _machine.sensor.is_ready():
		notes.append_array(_describe_sensor(_machine.sensor))
	if simulation.sensors.get_sensor_of(_machine.building.id) != null:
		notes.append("A sensor switches it on and off")
	if _machine.gather_area != null:
		notes.append("%ss in range: %d, cut down: %d" % [
			_machine.gather_area.definition.display_name,
			_machine.gather_area.get_count(), _machine.gather_area.get_empty_count()
		])
	for item_id: StringName in _machine.definition.supply_capacity:
		var item: ItemDefinition = ItemCatalog.find(item_id)
		notes.append("%s lasts %d min" % [item.display_name, int(Diagnostics.get_supply_minutes(simulation, _machine, item))])
	if _rate.visible and not _machine.history.is_complete():
		notes.append("Still measuring: %d of %d s" % [_machine.history.seconds, RateHistory.WINDOW_SECONDS])
	return notes


func _describe_sensor(sensor: SensorState) -> Array[String]:
	var machines: Dictionary[int, MachineState] = runner.simulation.machines
	var on: int = sensor.machines.filter(func(id: int) -> bool: return machines[id].is_on).size()
	return [
		"%s: %d %s inside" % [
			machines[sensor.watched].definition.display_name, runner.simulation.sensors.get_count(_machine),
			ItemCatalog.find(sensor.item_id).display_name.to_lower()
		],
		"Switches on below %d, and off above %d" % [sensor.low, sensor.high],
		"%d of %d machines on" % [on, sensor.machines.size()],
	]


## Generators and campfires show what they burn, since they make no items.
func _refresh_rates() -> void:
	var amount: int = 0
	for count: int in (_machine.produces if _machine.has_output() else _machine.consumes).values():
		amount += count
	var rate: float = Diagnostics.get_cycles(_machine) * amount
	var most: float = Diagnostics.get_max_cycles(_machine) * amount
	_rate.show_value(
		"%s / %s per min" % [Diagnostics.format_number(rate), Diagnostics.format_number(most)],
		rate / most if most > 0.0 else 0.0
	)
	var busy: float = Diagnostics.get_busy_share(_machine)
	_busy.show_value("%d%%" % roundi(busy * 100.0), busy)


## The network is everything that shares power with this generator.
func _refresh_power() -> void:
	var building: PlacedBuilding = _machine.building
	var is_source: bool = building.definition.power_output_kw > 0
	var kilowatts: int = runner.simulation.get_power_output(_machine) if is_source else building.get_power_use()
	var is_active: bool = _machine.flow_kw > 0 if _machine.is_battery() else _machine.status == MachineState.Status.WORKING
	_power.show_value("%d kW" % kilowatts, 1.0 if is_active else 0.0)
	if _machine.is_battery():
		var share: float = float(_machine.charge) / _machine.get_charge_capacity()
		_charge.show_value("%d%%" % int(share * 100.0), share)
	if _network.visible:
		var network: PowerSolver.Network = runner.simulation.get_power_network(_machine)
		var made: int = network.capacity_kw if network != null else 0
		var used: int = network.used_kw if network != null else 0
		_network.show_value("%d / %d kW" % [used, made], float(used) / made if made > 0 else 0.0)


func _is_in_reach(building: PlacedBuilding) -> bool:
	var feet: Vector2 = Grid.screen_to_grid(player.global_position)
	return Grid.get_distance(feet, building.get_footprint()) <= runner.simulation.player_settings.reach


func _on_building_removed(building: PlacedBuilding) -> void:
	if _machine != null and _machine.building == building:
		close()
