class_name ItemRow
extends HBoxContainer
## One item in the machine panel, with buttons to move it to or from the player.

const ICON_SIZE := Vector2(32.0, 32.0)

var _item: ItemDefinition
var _machine_items: Inventory
var _player_items: Inventory
var _can_insert: bool
var _count := Label.new()
var _insert_buttons: Array[Button] = []
var _take_buttons: Array[Button] = []


func _init(item: ItemDefinition, machine_items: Inventory, player_items: Inventory, can_insert: bool) -> void:
	_item = item
	_machine_items = machine_items
	_player_items = player_items
	_can_insert = can_insert


func _ready() -> void:
	var icon := TextureRect.new()
	icon.texture = _item.icon
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = ICON_SIZE
	add_child(icon)
	_count.custom_minimum_size.x = 205.0
	add_child(_count)
	if _can_insert:
		_insert_buttons = [_add_button("+1", "Insert one"), _add_button("+All", "Insert all")]
		_insert_buttons[0].pressed.connect(_insert.bind(1))
		_insert_buttons[1].pressed.connect(func() -> void: _insert(_player_items.get_count(_item.id)))
	_take_buttons = [_add_button("-1", "Take one"), _add_button("-All", "Take all")]
	_take_buttons[0].pressed.connect(_take.bind(1))
	_take_buttons[1].pressed.connect(func() -> void: _take(_machine_items.get_count(_item.id)))
	refresh()


func refresh() -> void:
	_count.text = "%s: %d" % [_item.display_name, _machine_items.get_count(_item.id)]
	for button: Button in _insert_buttons:
		button.disabled = _player_items.get_count(_item.id) == 0 or not _machine_items.has_space_for(1)
	for button: Button in _take_buttons:
		button.disabled = _machine_items.get_count(_item.id) == 0


func _insert(amount: int) -> void:
	_player_items.move_to(_machine_items, _item.id, amount)


func _take(amount: int) -> void:
	_machine_items.move_to(_player_items, _item.id, amount)


func _add_button(label: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = label
	button.tooltip_text = tooltip
	button.custom_minimum_size.x = 44.0
	button.focus_mode = Control.FOCUS_NONE
	add_child(button)
	return button
