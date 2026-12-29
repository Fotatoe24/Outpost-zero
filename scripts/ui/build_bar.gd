class_name BuildBar
extends Control
## Row of building buttons with their costs, and a short status message above it.

signal building_selected(definition: BuildingDefinition)

const STATUS_SECONDS := 3.0
const ICON_WIDTH := 64
const SELECTED_COLOR := Color("ffd84a")
const BUTTON_SIZE := Vector2(104.0, 124.0)
const COST_ICON_SIZE := Vector2(20.0, 20.0)
const COST_HEIGHT := 28.0
const MISSING_COLOR := Color("ff5a4a")

@export var runner: SimulationRunner

var _buttons: Dictionary[BuildingDefinition, Button] = {}
## Building -> item ID -> label with the amount.
var _cost_labels: Dictionary[BuildingDefinition, Dictionary] = {}

@onready var _button_row: HBoxContainer = %Buttons
@onready var _status: Label = %Status
@onready var _status_timer: Timer = %StatusTimer


func _ready() -> void:
	_status_timer.timeout.connect(_status.hide)
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		var button: Button = _create_button(definition)
		_button_row.add_child(button)
		_buttons[definition] = button
	runner.simulation.player_inventory.changed.connect(_update_costs)
	runner.free_building_changed.connect(_update_costs.unbind(1))
	_update_costs()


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
		var missing: Dictionary[StringName, int] = runner.simulation.get_missing_items(definition)
		for item_id: StringName in _cost_labels[definition]:
			_cost_labels[definition][item_id].modulate = MISSING_COLOR if missing.has(item_id) else Color.WHITE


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
		var icon := TextureRect.new()
		icon.texture = ItemCatalog.find(item_id).icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = COST_ICON_SIZE
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var amount := Label.new()
		amount.text = str(definition.cost[item_id])
		row.add_child(amount)
		_cost_labels[definition][item_id] = amount
	return row
