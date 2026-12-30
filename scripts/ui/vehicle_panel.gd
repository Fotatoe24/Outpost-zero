class_name VehiclePanel
extends Control
## Opens when a nearby vehicle is clicked, or E is pressed beside one that is
## broken. One tab shows its fuel, and moves cargo between it and the player. The
## other shows its parts, and installs and repairs them. Trucks have a third one for
## driving by themselves.

const PROBLEMS: Dictionary[Vehicles.Problem, String] = {
	Vehicles.Problem.NO_FUEL: "The tank is empty. Click the vehicle to add Fuel.",
	Vehicles.Problem.COLD_BATTERY: "The old battery is too cold. Keep trying.",
}
const COLUMNS := 6
## With more kinds of items than this, there are more slots in a row.
const MANY_ITEMS := 18
const MANY_COLUMNS := 8
const TAKE_HINT := "Click: take 1\nShift+click: take all"
const PUT_HINT := "Click: put in 1\nShift+click: put in all"

const PART_ICON_SIDE := 32.0
const PART_WIDTH := 190.0
const CONDITION_WIDTH := 70.0


## What changes in the row of a part.
class Row:
	var icon: TextureRect
	var title: Label
	var condition: ColorBar
	var percent: Label
	var effect: Label
	var cost: Label
	var button: Button


@export var runner: SimulationRunner
@export var manager: VehicleManager
@export var player: Player
@export var placer: BuildingPlacer
@export var build_bar: BuildBar
@export var machine_panel: MachinePanel
## Open ones close this.
@export var screens: Array[Control] = []

## Null while closed.
var _vehicle: Vehicle
var _picture_frame := AtlasTexture.new()
## Slots by item ID.
var _cargo_slots: Dictionary[StringName, ItemSlot] = {}
var _player_slots: Dictionary[StringName, ItemSlot] = {}
var _rows: Dictionary[VehiclePart, Row] = {}

@onready var _title: TitleBar = %Title
@onready var _picture: TextureRect = %Picture
@onready var _status: Label = %Status
@onready var _detail: Label = %Detail
@onready var _fuel: StatRow = %Fuel
@onready var _add_fuel: Button = %AddFuel
@onready var _cargo_title: Label = %CargoTitle
@onready var _cargo: GridContainer = %Cargo
@onready var _nothing: Label = %Nothing
@onready var _player_title: Label = %PlayerTitle
@onready var _player_items: GridContainer = %PlayerItems
@onready var _take_all: Button = %TakeAll
@onready var _show_cargo: Button = %ShowCargo
@onready var _show_parts: Button = %ShowParts
@onready var _cargo_tab: Control = %CargoTab
@onready var _parts_tab: VBoxContainer = %PartsTab
@onready var _show_route: Button = %ShowRoute
@onready var _route_tab: RouteTab = %RouteTab


func _ready() -> void:
	_title.closed.connect(close)
	_picture.texture = _picture_frame
	_add_fuel.pressed.connect(_refuel)
	_take_all.pressed.connect(func() -> void: _vehicle.cargo.move_all_to(runner.simulation.player_inventory))
	_show_cargo.pressed.connect(_show_tab.bind(_cargo_tab))
	_show_parts.pressed.connect(_show_tab.bind(_parts_tab))
	_show_route.pressed.connect(_show_tab.bind(_route_tab))
	for part: VehiclePart in runner.simulation.vehicles.settings.parts:
		_add_row(part)
	player.wreck_used.connect(open)
	runner.simulation.vehicles.changed.connect(_on_vehicles_changed)
	runner.simulation.trucks.stopped.connect(_on_truck_stopped)
	runner.simulation.vehicles.refused.connect(
		func(problem: Vehicles.Problem) -> void: build_bar.show_error(PROBLEMS[problem])
	)
	hide()


func _process(_delta: float) -> void:
	if _vehicle == null:
		return
	var is_covered: bool = machine_panel.visible or screens.any(func(screen: Control) -> bool: return screen.visible)
	if placer.is_active() or is_covered or not runner.simulation.is_vehicle_in_reach(_vehicle):
		close()
	else:
		_refresh()


## Gets clicks before the MachinePanel does.
func _unhandled_input(event: InputEvent) -> void:
	if placer.is_active():
		return
	if event.is_action_pressed("interact"):
		var vehicle: Vehicle = manager.get_vehicle_at_point(placer.get_global_mouse_position())
		close()
		if vehicle != null:
			get_viewport().set_input_as_handled()
			if runner.simulation.is_vehicle_in_reach(vehicle):
				open(vehicle)
			else:
				build_bar.show_error("Too far away")
	elif event.is_action_pressed("cancel_build"):
		close()


## Wrecks open with their parts, and automatic trucks with their route.
func open(vehicle: Vehicle) -> void:
	machine_panel.close()
	_vehicle = vehicle
	var tab: Control = _route_tab if vehicle.route != null else _cargo_tab
	_show_tab(_parts_tab if vehicle.is_wreck() else tab)
	_refresh()
	show()


func close() -> void:
	_vehicle = null
	hide()


## The slot to click to put an item in, or null.
func get_insert_slot(item_id: StringName) -> ItemSlot:
	return _player_slots.get(item_id)


## The slot to click to take an item out, or null.
func get_take_slot(item_id: StringName) -> ItemSlot:
	return _cargo_slots.get(item_id)


func _refresh() -> void:
	_title.title = _vehicle.definition.display_name
	_picture_frame.atlas = _vehicle.definition.sheet
	_show_route.visible = _vehicle.route != null or not _vehicle.definition.automatic_form.is_empty()
	if _show_route.visible:
		_route_tab.refresh(runner.simulation, _vehicle)
	var is_driven: bool = runner.simulation.vehicles.driven == _vehicle
	var side: Vector2i = VehicleView.get_frame_size(_vehicle.definition)
	_picture_frame.region = Rect2(Vector2(side) * Vector2(1, VehicleView.get_row(_vehicle, is_driven)), side)
	_refresh_status()
	_fuel.show_value(
		"%s / %d" % [Diagnostics.format_number(_vehicle.fuel), _vehicle.definition.fuel_capacity],
		_vehicle.fuel / _vehicle.definition.fuel_capacity
	)
	_add_fuel.disabled = _vehicle.get_fuel_room() == 0 or runner.simulation.player_inventory.get_count(&"fuel") == 0
	_refresh_cargo()
	for part: VehiclePart in _rows:
		_refresh_row(part, _rows[part])


func _refresh_status() -> void:
	var missing: Array[String] = []
	for part: VehiclePart in _vehicle.get_missing_parts():
		missing.append(part.display_name.to_lower())
	_status.text = "Ready"
	_status.modulate = UiColors.GREEN
	_detail.text = "E gets in and out"
	if not missing.is_empty():
		_status.text = "Broken"
		_status.modulate = UiColors.RED
		_detail.text = "Missing: %s" % ", ".join(missing)
	elif _vehicle.route != null:
		var has_problem: bool = AutoTrucks.has_problem(_vehicle)
		_status.text = "Stopped" if has_problem else "On its route"
		_status.modulate = UiColors.RED if has_problem else UiColors.GREEN
		_detail.text = _vehicle.settings.truck_texts.get(_vehicle.route.status, "")
	elif _vehicle.fuel == 0.0:
		_status.text = "No fuel"
		_status.modulate = UiColors.RED
		_detail.text = "Add Fuel by hand"


## Kinds that neither the vehicle nor the player has get no slot.
func _refresh_cargo() -> void:
	var inventory: Inventory = runner.simulation.player_inventory
	var cargo: CargoInventory = _vehicle.cargo
	_cargo_title.text = "Cargo: %s / %d kg" % [Diagnostics.format_number(cargo.get_weight()), roundi(cargo.most_kg)]
	var inside: Array[StringName] = _get_kinds(cargo)
	var held: Array[StringName] = _get_kinds(inventory)
	var columns: int = COLUMNS if maxi(inside.size(), held.size()) <= MANY_ITEMS else MANY_COLUMNS
	_cargo.columns = columns
	_player_items.columns = columns
	_update_slots(_cargo_slots, _cargo, inside, _on_cargo_clicked, TAKE_HINT)
	_update_slots(_player_slots, _player_items, held, _on_player_clicked, PUT_HINT)
	_nothing.visible = inside.is_empty()
	_player_title.visible = not held.is_empty()
	_take_all.disabled = inside.is_empty()
	for id: StringName in inside:
		_cargo_slots[id].show_count(cargo.get_count(id))
	for id: StringName in held:
		_player_slots[id].show_count(inventory.get_count(id))


static func _get_kinds(inventory: Inventory) -> Array[StringName]:
	var ids: Array[StringName] = []
	for item: ItemDefinition in ItemCatalog.get_all():
		if inventory.get_count(item.id) > 0:
			ids.append(item.id)
	return ids


## Only replaces the slots when other items are shown.
func _update_slots(
	slots: Dictionary[StringName, ItemSlot], parent: Control, ids: Array[StringName], on_clicked: Callable, hint: String
) -> void:
	parent.visible = not ids.is_empty()
	if slots.keys() == ids:
		return
	for slot: ItemSlot in slots.values():
		parent.remove_child(slot)
		slot.queue_free()
	slots.clear()
	for id: StringName in ids:
		var slot := ItemSlot.new(ItemCatalog.find(id), true)
		slot.tooltip_text += "\n%s kg each\n%s" % [Diagnostics.format_number(slot.item.weight), hint]
		slot.clicked.connect(on_clicked.bind(id))
		parent.add_child(slot)
		slots[id] = slot


func _on_player_clicked(_button: MouseButton, is_all: bool, item_id: StringName) -> void:
	var inventory: Inventory = runner.simulation.player_inventory
	if _vehicle.cargo.has_space_for_item(item_id):
		inventory.move_to(_vehicle.cargo, item_id, inventory.get_count(item_id) if is_all else 1)
	else:
		build_bar.show_error("Too heavy: it carries %d kg" % roundi(_vehicle.cargo.most_kg))


func _on_cargo_clicked(_button: MouseButton, is_all: bool, item_id: StringName) -> void:
	_vehicle.cargo.move_to(runner.simulation.player_inventory, item_id, _vehicle.cargo.get_count(item_id) if is_all else 1)


func _refuel() -> void:
	var added: int = runner.simulation.vehicles.refuel(_vehicle, runner.simulation.player_inventory, _vehicle.get_fuel_room())
	build_bar.show_status("Added %d Fuel" % added)


func _show_tab(tab: Control) -> void:
	_cargo_tab.visible = tab == _cargo_tab
	_parts_tab.visible = tab == _parts_tab
	_route_tab.visible = tab == _route_tab
	_show_cargo.set_pressed_no_signal(tab == _cargo_tab)
	_show_parts.set_pressed_no_signal(tab == _parts_tab)
	_show_route.set_pressed_no_signal(tab == _route_tab)


## Wherever the player is. The choice of docks isn't news while they make it.
func _on_truck_stopped(vehicle: Vehicle, problem: StringName) -> void:
	if problem not in [AutoTrucks.NO_ROUTE, AutoTrucks.WRONG_DOCKS] or vehicle != _vehicle:
		# Only the first sentence, because messages must stay short.
		var text: String = vehicle.settings.truck_texts[problem].get_slice(". ", 0)
		build_bar.show_error("%s: %s" % [vehicle.definition.display_name, text])


func _refresh_row(part: VehiclePart, row: Row) -> void:
	var simulation: Simulation = runner.simulation
	var is_there: bool = _vehicle.has_part(part.id)
	var condition: float = _vehicle.get_condition(part.id)
	var is_bad: bool = condition < _vehicle.settings.good_condition
	row.icon.modulate.a = 1.0 if is_there else ItemSlot.EMPTY_ALPHA
	row.title.modulate = Color.WHITE if is_there else UiColors.DIM
	row.condition.value = condition / Vehicle.FULL
	row.condition.color = UiColors.RED if is_bad else UiColors.GREEN
	# 100% only when nothing needs a repair.
	row.percent.text = "%d%%" % floori(condition) if is_there else "-"
	var is_felt: bool = is_bad or (part.is_gradual and condition < Vehicle.FULL)
	row.effect.text = part.bad_effect if is_felt else "Good"
	row.effect.modulate = Color.WHITE
	var cost: Dictionary[StringName, int] = _vehicle.get_repair_cost(part)
	row.cost.text = Diagnostics.describe_items(cost)
	row.button.text = "Repair"
	if not is_there:
		cost = {part.item.id: 1}
		row.effect.text = "Missing"
		row.effect.modulate = UiColors.RED
		var held: int = simulation.player_inventory.get_count(part.item.id)
		row.cost.text = "You have %d" % held if held > 0 else "Made in an Assembler"
		row.button.text = "Install"
	var can_pay: bool = simulation.get_missing_items(cost).is_empty()
	row.cost.modulate = Color.WHITE if can_pay else UiColors.RED
	row.cost.visible = not cost.is_empty()
	row.button.visible = not cost.is_empty()
	row.button.disabled = not can_pay


func _use_button(part: VehiclePart) -> void:
	var part_name: String = part.display_name.to_lower()
	if _vehicle.has_part(part.id):
		if runner.simulation.repair_part(_vehicle, part):
			build_bar.show_status("Repaired the %s" % part_name)
	elif runner.simulation.install_part(_vehicle, part):
		build_bar.show_status("Installed the %s" % part_name)


func _add_row(part: VehiclePart) -> void:
	var row := Row.new()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	row.icon = TextureRect.new()
	row.icon.texture = part.item.icon
	row.icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	row.icon.custom_minimum_size = Vector2.ONE * PART_ICON_SIDE
	row.icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(row.icon)
	var texts := VBoxContainer.new()
	texts.custom_minimum_size.x = PART_WIDTH
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	box.add_child(texts)
	var top := HBoxContainer.new()
	texts.add_child(top)
	row.title = _add_label(top, part.display_name, &"StrongLabel")
	row.title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.condition = ColorBar.new()
	row.condition.custom_minimum_size.x = CONDITION_WIDTH
	top.add_child(row.condition)
	row.percent = _add_label(top, "", &"StrongLabel")
	row.percent.custom_minimum_size.x = 40.0
	row.percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.effect = _add_label(texts, "", &"DimLabel")
	row.cost = _add_label(texts, "", &"DimLabel")
	row.button = Button.new()
	row.button.focus_mode = Control.FOCUS_NONE
	row.button.custom_minimum_size.x = 70.0
	row.button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.button.pressed.connect(_use_button.bind(part))
	box.add_child(row.button)
	_parts_tab.add_child(box)
	_rows[part] = row


func _add_label(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	parent.add_child(label)
	return label


func _on_vehicles_changed() -> void:
	if _vehicle != null and not runner.simulation.vehicles.get_all().has(_vehicle):
		close()
