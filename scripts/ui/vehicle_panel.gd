class_name VehiclePanel
extends Control
## Opens when a nearby vehicle is clicked, or E is pressed beside one that is
## broken. Shows its fuel, and moves cargo between it and the player.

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


func _ready() -> void:
	_title.closed.connect(close)
	_picture.texture = _picture_frame
	_add_fuel.pressed.connect(_refuel)
	_take_all.pressed.connect(func() -> void: _vehicle.cargo.move_all_to(runner.simulation.player_inventory))
	player.wreck_used.connect(open)
	runner.simulation.vehicles.changed.connect(_on_vehicles_changed)
	runner.simulation.vehicles.refused.connect(
		func(problem: Vehicles.Problem) -> void: build_bar.show_error(PROBLEMS[problem])
	)
	hide()


func _process(_delta: float) -> void:
	if _vehicle == null:
		return
	var is_covered: bool = machine_panel.visible or screens.any(func(screen: Control) -> bool: return screen.visible)
	if placer.is_active() or is_covered or not _is_in_reach(_vehicle):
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
			if _is_in_reach(vehicle):
				open(vehicle)
			else:
				build_bar.show_error("Too far away")
	elif event.is_action_pressed("cancel_build"):
		close()


func open(vehicle: Vehicle) -> void:
	machine_panel.close()
	_vehicle = vehicle
	_title.title = vehicle.definition.display_name
	_picture_frame.atlas = vehicle.definition.sheet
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


func _is_in_reach(vehicle: Vehicle) -> bool:
	return vehicle.get_distance(runner.simulation.player_position) <= runner.simulation.player_settings.reach


func _on_vehicles_changed() -> void:
	if _vehicle != null and not runner.simulation.vehicles.get_all().has(_vehicle):
		close()
