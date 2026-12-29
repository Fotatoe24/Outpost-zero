class_name BuildBar
extends Control
## Building buttons with their costs, sorted into categories, with a warning and a
## short status message above them.

signal building_selected(definition: BuildingDefinition)

const STATUS_SECONDS := 3.0
const ICON_WIDTH := 64
const SELECTED_COLOR := Color("ffd84a")
const BUTTON_SIZE := Vector2(156.0, 148.0)
const COST_ICON_SIZE := 25.0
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
const MISSING_COLOR := Color("ff5a4a")

@export var runner: SimulationRunner

var _category_buttons: Dictionary[BuildingDefinition.Category, Button] = {}
var _buttons: Dictionary[BuildingDefinition, Button] = {}
## Building -> item ID -> label with the amount.
var _cost_labels: Dictionary[BuildingDefinition, Dictionary] = {}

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
	_update_costs()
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


func show_missing(missing: Dictionary[StringName, int]) -> void:
	var parts: Array[String] = []
	for item_id: StringName in missing:
		parts.append("%s x%d" % [ItemCatalog.find(item_id).display_name.to_lower(), missing[item_id]])
	show_status("Missing: %s" % ", ".join(parts))


func _update_costs() -> void:
	for definition: BuildingDefinition in _cost_labels:
		var missing: Dictionary[StringName, int] = runner.simulation.get_missing_items(definition.cost)
		for item_id: StringName in _cost_labels[definition]:
			_cost_labels[definition][item_id].modulate = MISSING_COLOR if missing.has(item_id) else Color.WHITE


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
	button.add_theme_constant_override("icon_max_width", ICON_WIDTH)
	button.add_theme_color_override("font_pressed_color", SELECTED_COLOR)
	button.add_theme_color_override("font_hover_pressed_color", SELECTED_COLOR)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = BUTTON_SIZE
	button.toggle_mode = true
	# Without focus, the movement keys can't reach the buttons.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(building_selected.emit.bind(definition))
	button.add_child(_create_cost_row(definition))
	return button


func _create_cost_row(definition: BuildingDefinition) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -COST_HEIGHT
	row.add_theme_constant_override("separation", 2)
	_cost_labels[definition] = {}
	for item_id: StringName in definition.cost:
		row.add_child(ItemIcon.new(ItemCatalog.find(item_id), COST_ICON_SIZE))
		var amount := Label.new()
		amount.text = str(definition.cost[item_id])
		row.add_child(amount)
		_cost_labels[definition][item_id] = amount
	return row
