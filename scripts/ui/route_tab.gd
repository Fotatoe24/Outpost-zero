class_name RouteTab
extends VBoxContainer
## The part of a vehicle's window that lets a truck drive by itself, and chooses
## the docks it drives between.

const HINT := "It drives by itself between two loading docks. One must be set to load, and the other to unload."

var _simulation: Simulation
var _vehicle: Vehicle
var _hint := Label.new()
var _switch := Button.new()
var _docks := VBoxContainer.new()
## Where it is loaded, and where it is unloaded.
var _names: Array[Label] = []
var _steps: Array[Button] = []


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_make_wrapping(_hint)
	add_child(_hint)
	_docks.add_theme_constant_override("separation", 6)
	add_child(_docks)
	for title: String in ["Load at", "Unload at"]:
		_add_row(title)
	_switch.focus_mode = Control.FOCUS_NONE
	_switch.pressed.connect(func() -> void: _simulation.switch_vehicle(_vehicle))
	add_child(_switch)


## Call whenever the window refreshes.
func refresh(simulation: Simulation, vehicle: Vehicle) -> void:
	_simulation = simulation
	_vehicle = vehicle
	_docks.visible = vehicle.route != null
	_switch.text = "Let it drive by itself"
	_hint.text = HINT
	_hint.modulate = Color.WHITE
	_switch.disabled = vehicle.is_wreck()
	if vehicle.route != null:
		_switch.text = "Drive it yourself"
		_refresh_row(0, vehicle.route.from, true)
		_refresh_row(1, vehicle.route.to, false)
		return
	var lock: TechnologyDefinition = simulation.get_vehicle_lock(
		simulation.vehicles.settings.find_vehicle(vehicle.definition.automatic_form))
	if lock != null:
		_switch.disabled = true
		_hint.text = "Needs %s" % lock.display_name
		_hint.modulate = UiColors.RED


func _refresh_row(index: int, dock_id: int, is_loading: bool) -> void:
	var docks: Array[MachineState] = _get_docks(is_loading)
	var text: String = "Choose a dock" if not docks.is_empty() else "No dock is set to %s" % ("load" if is_loading else "unload")
	if dock_id != TruckRoute.NOWHERE:
		text = _describe(_simulation.machines[dock_id])
	_names[index].text = text
	var is_only: bool = docks.size() == 1 and docks[0].building.id == dock_id
	for button: Button in _steps.slice(index * 2, index * 2 + 2):
		button.disabled = docks.is_empty() or is_only


func _get_docks(is_loading: bool) -> Array[MachineState]:
	return _simulation.depots.get_docks().filter(
		func(machine: MachineState) -> bool: return machine.dock.is_loading == is_loading)


## Which one it is, what it moves, and how far away.
func _describe(machine: MachineState) -> String:
	var item: ItemDefinition = ItemCatalog.find(machine.dock.filter)
	var distance: float = _simulation.player_position.distance_to(machine.building.get_center())
	return "Dock %d, %s\n%d tiles away" % [
		machine.dock.number, item.display_name.to_lower() if item != null else "all items", roundi(distance)
	]


## Goes to the next dock of the kind, around the end of the list.
func _choose(index: int, step: int) -> void:
	var route: TruckRoute = _vehicle.route
	var docks: Array[MachineState] = _get_docks(index == 0)
	var current: int = route.from if index == 0 else route.to
	var place: int = docks.map(func(machine: MachineState) -> int: return machine.building.id).find(current)
	if place < 0 and step < 0:
		place = 0
	var id: int = docks[posmod(place + step, docks.size())].building.id
	_simulation.trucks.set_route(_vehicle, id if index == 0 else route.from, route.to if index == 0 else id)


func _add_row(title: String) -> void:
	var index: int = _names.size()
	var label := Label.new()
	label.text = title
	label.theme_type_variation = &"DimLabel"
	_docks.add_child(label)
	var row := HBoxContainer.new()
	_docks.add_child(row)
	_names.append(Label.new())
	_make_wrapping(_names[index])
	_names[index].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for step: int in [-1, 1]:
		var button := Button.new()
		button.text = "<" if step < 0 else ">"
		button.custom_minimum_size.x = 44.0
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_choose.bind(index, step))
		_steps.append(button)
		row.add_child(button)
		if step < 0:
			row.add_child(_names[index])


static func _make_wrapping(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
