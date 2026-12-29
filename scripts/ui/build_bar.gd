class_name BuildBar
extends Control
## Row of building buttons, with a short status message above it.

signal building_selected(definition: BuildingDefinition)

const STATUS_SECONDS := 2.5
const ICON_WIDTH := 64
const SELECTED_COLOR := Color("ffd84a")
const BUTTON_SIZE := Vector2(96.0, 100.0)

var _buttons: Dictionary[BuildingDefinition, Button] = {}

@onready var _panel: PanelContainer = %Panel
@onready var _button_row: HBoxContainer = %Buttons
@onready var _status: Label = %Status
@onready var _status_timer: Timer = %StatusTimer


func _ready() -> void:
	_status_timer.timeout.connect(_status.hide)
	for definition: BuildingDefinition in BuildingCatalog.DEFINITIONS:
		var button: Button = _create_button(definition)
		_button_row.add_child(button)
		_buttons[definition] = button


## Pass null to clear the selection.
func show_selection(selected: BuildingDefinition) -> void:
	for definition: BuildingDefinition in _buttons:
		_buttons[definition].set_pressed_no_signal(definition == selected)


func show_status(message: String) -> void:
	_status.text = message
	_status.show()
	_status_timer.start(STATUS_SECONDS)


func is_mouse_over() -> bool:
	return _panel.get_global_rect().has_point(_panel.get_global_mouse_position())


func _create_button(definition: BuildingDefinition) -> Button:
	var sheet: Texture2D = definition.sprites[0]
	var icon := AtlasTexture.new()
	icon.atlas = sheet
	icon.region = Rect2(0.0, 0.0, float(sheet.get_width()) / definition.frame_count, sheet.get_height())

	var button := Button.new()
	button.name = String(definition.id)
	button.text = definition.display_name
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
	return button
