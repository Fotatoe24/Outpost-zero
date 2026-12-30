class_name FilterPanel
extends Control
## Opens when a nearby filter splitter is clicked. The player chooses the items that
## take only one of its exits, and which one, which is marked on the ground.

const HINT := "Choose up to %d items. Without any, it works like other splitters."
const NO_EXIT := "No conveyor leads away there, so these items wait."
const NO_OTHER := "Only one conveyor leads away, so everything else waits."
const READY := "Everything else takes the other exits."

@export var runner: SimulationRunner
@export var building_manager: BuildingManager
@export var player: Player
@export var placer: BuildingPlacer
@export var build_bar: BuildBar
@export var machine_panel: MachinePanel
@export var vehicle_panel: VehiclePanel
## Open ones close this.
@export var screens: Array[Control] = []

## Null while closed.
var _splitter: SplitterState
var _item_buttons: Dictionary[StringName, Button] = {}

@onready var _title: TitleBar = %Title
@onready var _note: Label = %Note
@onready var _items: HFlowContainer = %Items
@onready var _nothing: Label = %Nothing
## In the order of the directions.
@onready var _exits: Array[Button] = [%DownRight, %DownLeft, %UpLeft, %UpRight]


func _ready() -> void:
	_title.closed.connect(close)
	for direction: int in _exits.size():
		_exits[direction].pressed.connect(_choose_exit.bind(direction))
	runner.simulation.buildings.building_removed.connect(_on_building_removed)
	hide()


func _process(_delta: float) -> void:
	if _splitter == null:
		return
	var is_covered: bool = machine_panel.visible or vehicle_panel.visible or screens.any(
		func(screen: Control) -> bool: return screen.visible)
	if placer.is_active() or is_covered or not _is_in_reach(_splitter.building):
		close()
	else:
		_refresh()
		queue_redraw()


## Gets clicks before the MachinePanel does.
func _unhandled_input(event: InputEvent) -> void:
	if placer.is_active():
		return
	if event.is_action_pressed("interact"):
		close()
		var building: PlacedBuilding = building_manager.get_building_at_point(placer.get_global_mouse_position())
		if building == null or building.definition.filter_slots == 0:
			return
		get_viewport().set_input_as_handled()
		if _is_in_reach(building):
			open(runner.simulation.belts.splitters[building.id])
		else:
			build_bar.show_error("Too far away")
	elif event.is_action_pressed("cancel_build"):
		close()


func open(splitter: SplitterState) -> void:
	machine_panel.close()
	vehicle_panel.close()
	_splitter = splitter
	_title.title = splitter.building.definition.display_name
	_refresh()
	show()
	queue_redraw()


func close() -> void:
	_splitter = null
	hide()


func _refresh() -> void:
	_refresh_items()
	for item_id: StringName in _item_buttons:
		_item_buttons[item_id].set_pressed_no_signal(_splitter.is_chosen(item_id))
	for direction: int in _exits.size():
		_exits[direction].set_pressed_no_signal(direction == _splitter.exit)
	var used: Array[int] = runner.simulation.belts.get_exits(_splitter.building.id)
	_note.text = READY
	if _splitter.filter.is_empty():
		_note.text = HINT % _splitter.building.definition.filter_slots
	elif not used.has(_splitter.exit):
		_note.text = NO_EXIT
	elif used.size() == 1:
		_note.text = NO_OTHER


## Those the player ever had, without gear. Only replaces them when others are
## shown.
func _refresh_items() -> void:
	var ids: Array[StringName] = []
	for item: ItemDefinition in ItemCatalog.get_all():
		if _splitter.is_chosen(item.id) or (item.gear == null and runner.simulation.progress.seen_items.has(item.id)):
			ids.append(item.id)
	_nothing.visible = ids.is_empty()
	if _item_buttons.keys() == ids:
		return
	for button: Button in _item_buttons.values():
		_items.remove_child(button)
		button.queue_free()
	_item_buttons.clear()
	for id: StringName in ids:
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.icon = ItemCatalog.find(id).icon
		button.expand_icon = true
		button.custom_minimum_size = MachineSettings.PICTURE_SIZE
		button.tooltip_text = ItemCatalog.find(id).display_name
		button.pressed.connect(_toggle_item.bind(id))
		_items.add_child(button)
		_item_buttons[id] = button


func _toggle_item(item_id: StringName) -> void:
	var chosen: Array[StringName] = _splitter.filter.duplicate()
	var most: int = _splitter.building.definition.filter_slots
	if chosen.has(item_id):
		chosen.erase(item_id)
	elif chosen.size() < most:
		chosen.append(item_id)
	else:
		build_bar.show_error("Only %d items. Click a chosen one first" % most)
	runner.simulation.set_filter(_splitter, chosen, _splitter.exit)


func _choose_exit(direction: int) -> void:
	runner.simulation.set_filter(_splitter, _splitter.filter, direction)


func _is_in_reach(building: PlacedBuilding) -> bool:
	var feet: Vector2 = Grid.screen_to_grid(player.global_position)
	return Grid.get_distance(feet, building.get_footprint()) <= runner.simulation.player_settings.reach


func _on_building_removed(building: PlacedBuilding) -> void:
	if _splitter != null and _splitter.building == building:
		close()


## Marks the exit, below the window.
func _draw() -> void:
	if _splitter != null:
		var tile: Vector2i = _splitter.building.tile + Grid.DIRECTIONS[_splitter.exit]
		var color: Color = UiColors.GOLD if not _splitter.filter.is_empty() else UiColors.DIM
		FootprintOutline.draw(self, building_manager.get_canvas_transform(), Rect2i(tile, Vector2i.ONE), color)
