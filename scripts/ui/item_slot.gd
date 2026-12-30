class_name ItemSlot
extends Button
## A slot with an item's picture and how many there are. Its name is shown while
## the mouse is over it.

## The slot was clicked. With `is_all`, Shift was held to move all of them.
signal clicked(button: MouseButton, is_all: bool)

const SIDE := 44.0
const ICON_SIDE := 32.0
## Pictures of items there are none of.
const EMPTY_ALPHA := 0.4

var item: ItemDefinition

var _icon := TextureRect.new()
var _count := Label.new()
var _mouse_button: MouseButton = MOUSE_BUTTON_LEFT


## Slots that can't be clicked only show something.
func _init(p_item: ItemDefinition, can_click: bool, side: float = SIDE) -> void:
	item = p_item
	theme_type_variation = &"Slot"
	custom_minimum_size = Vector2(side, side)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_NONE
	button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	disabled = not can_click
	tooltip_text = item.display_name
	_icon.texture = item.icon
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.position = Vector2.ONE * (side - ICON_SIDE) / 2.0
	_icon.size = Vector2(ICON_SIDE, ICON_SIDE)
	add_child(_icon)
	_count.theme_type_variation = &"CountLabel"
	_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_count.offset_right = -5.0
	_count.offset_bottom = -1.0
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_count)
	pressed.connect(func() -> void: clicked.emit(_mouse_button, Input.is_action_pressed("move_all")))


## Runs before the button itself handles the event.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_mouse_button = (event as InputEventMouseButton).button_index


## Pass a limit to show it too.
func show_count(count: int, limit: int = 0) -> void:
	_count.text = _get_short_text(count) if limit == 0 else "%d/%d" % [count, limit]
	_icon.modulate.a = 1.0 if count > 0 else EMPTY_ALPHA


## Instead of a count.
func show_text(text: String) -> void:
	_count.text = text


func get_count_text() -> String:
	return _count.text


## Keeps large amounts short enough for a slot.
func _get_short_text(count: int) -> String:
	if count >= 10000:
		return "%dk" % (count / 1000)
	if count >= 1000:
		return "%.1fk" % (count / 100 / 10.0)
	return str(count)
