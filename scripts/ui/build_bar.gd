class_name BuildBar
extends Control
## Tabs with a slot for each building, which the keys 1 to 9 pick. A warning, a
## short status message, lines of the story and a tooltip appear above them.

signal building_selected(definition: BuildingDefinition)
## The player tried something that isn't possible.
signal refused

const STATUS_SECONDS := 3.0
const CATEGORY_NAMES: Dictionary[BuildingDefinition.Category, String] = {
	BuildingDefinition.Category.PRODUCTION: "Production",
	BuildingDefinition.Category.LOGISTICS: "Logistics",
	BuildingDefinition.Category.POWER: "Power",
	BuildingDefinition.Category.SURVIVAL: "Survival",
	BuildingDefinition.Category.DEFENSE: "Defense",
}
const TAB_SIZE := Vector2(70.0, 30.0)
## Slots there is always room for, so the bar keeps its size.
const SLOTS_PER_CATEGORY := 6

@export var runner: SimulationRunner
## The number keys do nothing while one of these is open.
@export var screens: Array[Control] = []

var _tabs: Dictionary[BuildingDefinition.Category, Button] = {}
var _slots: Dictionary[BuildingDefinition, BuildSlot] = {}
var _shown: BuildingDefinition.Category

@onready var _slot_row: HBoxContainer = %Slots
@onready var _tab_row: HBoxContainer = %Tabs
@onready var _tooltip: BuildTooltip = %Tooltip
@onready var _warning: Label = %Warning
@onready var _status: Label = %Status
@onready var _warning_panel: MessagePanel = %WarningPanel
@onready var _status_panel: MessagePanel = %StatusPanel
@onready var _status_timer: Timer = %StatusTimer
@onready var _story_line: StoryLine = %StoryLine


func _ready() -> void:
	_status_timer.timeout.connect(_status_panel.clear)
	_story_line.setup(runner, self)
	var numbers: Dictionary[BuildingDefinition.Category, int] = {}
	for category: BuildingDefinition.Category in CATEGORY_NAMES:
		_tabs[category] = _create_tab(category)
		_tab_row.add_child(_tabs[category])
		numbers[category] = 0
	var gaps: int = _slot_row.get_theme_constant("separation") * (SLOTS_PER_CATEGORY - 1)
	_slot_row.custom_minimum_size.x = BuildSlot.SIDE * SLOTS_PER_CATEGORY + gaps
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		numbers[definition.category] += 1
		var slot := BuildSlot.new(definition, numbers[definition.category])
		slot.pressed.connect(building_selected.emit.bind(definition))
		slot.mouse_entered.connect(_open_tooltip.bind(definition))
		slot.mouse_exited.connect(_tooltip.close)
		_slot_row.add_child(slot)
		_slots[definition] = slot
	runner.simulation.player_inventory.changed.connect(_update)
	runner.free_building_changed.connect(_update.unbind(1))
	runner.simulation.research.changed.connect(_update)
	_update()
	show_category(BuildingDefinition.Category.PRODUCTION)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var index: int = (event as InputEventKey).physical_keycode - KEY_1
	if index < 0 or index > KEY_9 - KEY_1 or is_screen_open():
		return
	var buildings: Array[BuildingDefinition] = _get_buildings(_shown)
	if index < buildings.size():
		building_selected.emit(buildings[index])
		get_viewport().set_input_as_handled()


## Whether something covers the world.
func is_screen_open() -> bool:
	return screens.any(func(screen: Control) -> bool: return screen.visible)


## Whether a warning about health is shown.
func is_warning_urgent() -> bool:
	return _warning_panel.visible and _warning_panel.is_urgent()


func show_category(shown: BuildingDefinition.Category) -> void:
	_shown = shown
	_tooltip.close()
	for category: BuildingDefinition.Category in _tabs:
		_tabs[category].set_pressed_no_signal(category == shown)
	for definition: BuildingDefinition in _slots:
		_slots[definition].visible = definition.category == shown


## Stays until it is changed. Pass an empty text to clear it. Urgent ones get a red
## border.
func show_warning(message: String, icon: Texture2D = null, is_urgent: bool = false) -> void:
	_warning_panel.show_message(message, icon, MessagePanel.INFO, is_urgent)


## A line of the story, or about a worker, that waits for the others.
func show_news(message: String, seconds: float) -> void:
	_story_line.add(message, seconds)


## Pass null to clear the selection.
func show_selection(selected: BuildingDefinition) -> void:
	for definition: BuildingDefinition in _slots:
		_slots[definition].set_pressed_no_signal(definition == selected)


func show_status(message: String, sign_text: String = MessagePanel.INFO) -> void:
	_status_panel.show_message(message, null, sign_text)
	_status_timer.start(STATUS_SECONDS)


## A status message for something that isn't possible.
func show_error(message: String) -> void:
	show_status(message, MessagePanel.PROBLEM)
	refused.emit()


func show_missing(missing: Dictionary[StringName, int]) -> void:
	show_error("Missing: %s" % Diagnostics.describe_items(missing))


func _update() -> void:
	for definition: BuildingDefinition in _slots:
		_slots[definition].show_locked(runner.simulation.get_building_lock(definition) != null)
	_tooltip.refresh(runner.simulation)


func _open_tooltip(definition: BuildingDefinition) -> void:
	_tooltip.open(definition, runner.simulation)


## In the order of their number keys.
func _get_buildings(category: BuildingDefinition.Category) -> Array[BuildingDefinition]:
	return BuildingCatalog.get_all().filter(
		func(definition: BuildingDefinition) -> bool: return definition.category == category
	)


func _create_tab(category: BuildingDefinition.Category) -> Button:
	var tab := Button.new()
	tab.text = CATEGORY_NAMES[category]
	tab.theme_type_variation = &"TabButton"
	tab.custom_minimum_size = TAB_SIZE
	tab.toggle_mode = true
	tab.focus_mode = Control.FOCUS_NONE
	tab.pressed.connect(show_category.bind(category))
	return tab
