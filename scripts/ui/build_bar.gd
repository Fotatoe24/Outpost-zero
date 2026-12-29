class_name BuildBar
extends Control
## Building buttons with their costs, or a lock and the technology they need, sorted into categories, with a warning and a
## short status message above them.

signal building_selected(definition: BuildingDefinition)
## The player tried something that isn't possible.
signal refused

const STATUS_SECONDS := 3.0
const ICON_WIDTH := 64
## Taller sprites are drawn smaller, so that they don't stretch the bar.
const ICON_HEIGHT := 64
const SELECTED_COLOR := Color("ffd84a")
const BUTTON_SIZE := Vector2(178.0, 148.0)
const COST_ICON_SIZE := 25.0
const LOCK_FONT_SIZE := 17
const COST_HEIGHT := 32.0
const CATEGORY_NAMES: Dictionary[BuildingDefinition.Category, String] = {
	BuildingDefinition.Category.PRODUCTION: "Production",
	BuildingDefinition.Category.LOGISTICS: "Logistics",
	BuildingDefinition.Category.POWER: "Power",
	BuildingDefinition.Category.SURVIVAL: "Survival",
}
const CATEGORY_BUTTON_SIZE := Vector2(130.0, 34.0)
## Buttons there is always room for, so the bar keeps its size.
const BUTTONS_PER_CATEGORY := 5
const ICON_COLORS: Array[StringName] = [
	&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_hover_pressed_color"
]
const LOCKED_ICON_COLOR := Color(1.0, 1.0, 1.0, 0.35)
const MISSING_COLOR := Color("ff5a4a")

@export var runner: SimulationRunner

var _category_buttons: Dictionary[BuildingDefinition.Category, Button] = {}
var _buttons: Dictionary[BuildingDefinition, Button] = {}
## Building -> item ID -> label with the amount.
var _cost_labels: Dictionary[BuildingDefinition, Dictionary] = {}
var _cost_rows: Dictionary[BuildingDefinition, Control] = {}
## What locked buildings show instead of their cost.
var _lock_rows: Dictionary[BuildingDefinition, Control] = {}

@onready var _button_row: HBoxContainer = %Buttons
@onready var _categories: VBoxContainer = %Categories
@onready var _warning: Label = %Warning
@onready var _status: Label = %Status
@onready var _status_timer: Timer = %StatusTimer


func _ready() -> void:
	_status_timer.timeout.connect(_status.hide)
	for category: BuildingDefinition.Category in CATEGORY_NAMES:
		_category_buttons[category] = _create_category_button(category)
		_categories.add_child(_category_buttons[category])
	var gaps: int = _button_row.get_theme_constant("separation") * (BUTTONS_PER_CATEGORY - 1)
	_button_row.custom_minimum_size.x = BUTTON_SIZE.x * BUTTONS_PER_CATEGORY + gaps
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		var button: Button = _create_button(definition)
		_button_row.add_child(button)
		_buttons[definition] = button
	runner.simulation.player_inventory.changed.connect(_update_costs)
	runner.free_building_changed.connect(_update_costs.unbind(1))
	runner.free_building_changed.connect(_update_locks.unbind(1))
	runner.simulation.research.changed.connect(_update_locks)
	_update_costs()
	_update_locks()
	show_category(BuildingDefinition.Category.PRODUCTION)


func show_category(shown: BuildingDefinition.Category) -> void:
	for category: BuildingDefinition.Category in _category_buttons:
		_category_buttons[category].set_pressed_no_signal(category == shown)
	for definition: BuildingDefinition in _buttons:
		_buttons[definition].visible = definition.category == shown


## Stays until it is changed. Pass an empty text to clear it.
func show_warning(message: String) -> void:
	_warning.text = message
	_warning.visible = not message.is_empty()


## Pass null to clear the selection.
func show_selection(selected: BuildingDefinition) -> void:
	for definition: BuildingDefinition in _buttons:
		_buttons[definition].set_pressed_no_signal(definition == selected)


func show_status(message: String) -> void:
	_status.text = message
	_status.show()
	_status_timer.start(STATUS_SECONDS)


## A status message for something that isn't possible.
func show_error(message: String) -> void:
	show_status(message)
	refused.emit()


func show_missing(missing: Dictionary[StringName, int]) -> void:
	show_error("Missing: %s" % Diagnostics.describe_items(missing))


func _update_costs() -> void:
	for definition: BuildingDefinition in _cost_labels:
		var missing: Dictionary[StringName, int] = runner.simulation.get_missing_items(definition.cost)
		for item_id: StringName in _cost_labels[definition]:
			_cost_labels[definition][item_id].modulate = MISSING_COLOR if missing.has(item_id) else Color.WHITE


func _update_locks() -> void:
	for definition: BuildingDefinition in _lock_rows:
		var is_locked: bool = runner.simulation.get_building_lock(definition) != null
		_lock_rows[definition].visible = is_locked
		_cost_rows[definition].visible = not is_locked
		for color_name: StringName in ICON_COLORS:
			if is_locked:
				_buttons[definition].add_theme_color_override(color_name, LOCKED_ICON_COLOR)
			else:
				_buttons[definition].remove_theme_color_override(color_name)


func _create_category_button(category: BuildingDefinition.Category) -> Button:
	var button := Button.new()
	button.text = CATEGORY_NAMES[category]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = CATEGORY_BUTTON_SIZE
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_pressed_color", SELECTED_COLOR)
	button.add_theme_color_override("font_hover_pressed_color", SELECTED_COLOR)
	button.pressed.connect(show_category.bind(category))
	return button


func _create_button(definition: BuildingDefinition) -> Button:
	var sheet: Texture2D = definition.sprites[0]
	var icon := AtlasTexture.new()
	icon.atlas = sheet
	icon.region = Rect2(0.0, 0.0, float(sheet.get_width()) / definition.frame_count, sheet.get_height())

	var button := Button.new()
	button.name = String(definition.id)
	# The empty second line leaves room for the cost.
	button.text = definition.display_name + "\n "
	button.icon = icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	var fitting_width: float = ICON_HEIGHT * icon.get_size().aspect()
	button.add_theme_constant_override("icon_max_width", mini(ICON_WIDTH, int(fitting_width)))
	button.add_theme_color_override("font_pressed_color", SELECTED_COLOR)
	button.add_theme_color_override("font_hover_pressed_color", SELECTED_COLOR)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = BUTTON_SIZE
	button.toggle_mode = true
	# Without focus, the movement keys can't reach the buttons.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(building_selected.emit.bind(definition))
	_cost_rows[definition] = _create_cost_row(definition)
	button.add_child(_cost_rows[definition])
	var technology: TechnologyDefinition = TechnologyCatalog.find_for_building(definition.id)
	if technology != null:
		_lock_rows[definition] = _create_lock_row(technology)
		button.add_child(_lock_rows[definition])
	return button


func _create_lock_row(technology: TechnologyDefinition) -> HBoxContainer:
	var row: HBoxContainer = _create_bottom_row()
	row.add_theme_constant_override("separation", 0)
	row.add_child(LockIcon.new())
	var label := Label.new()
	label.text = technology.display_name
	label.add_theme_font_size_override("font_size", LOCK_FONT_SIZE)
	row.add_child(label)
	return row


func _create_cost_row(definition: BuildingDefinition) -> HBoxContainer:
	var row: HBoxContainer = _create_bottom_row()
	row.add_theme_constant_override("separation", 2)
	_cost_labels[definition] = {}
	for item_id: StringName in definition.cost:
		row.add_child(ItemIcon.new(ItemCatalog.find(item_id), COST_ICON_SIZE))
		var amount := Label.new()
		amount.text = str(definition.cost[item_id])
		row.add_child(amount)
		_cost_labels[definition][item_id] = amount
	return row


## Along the bottom of a button, without catching its clicks.
func _create_bottom_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -COST_HEIGHT
	return row
