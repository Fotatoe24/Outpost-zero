class_name SaveSlotsPanel
extends Control
## The list of saves, either to load one or to save into one.

signal slot_chosen(slot: int)
signal closed

const BUTTON_SIZE := Vector2(420.0, 44.0)

var is_saving: bool = false

var _buttons: Dictionary[int, Button] = {}

@onready var _title: TitleBar = %Title
@onready var _list: VBoxContainer = %List
@onready var _message: Label = %Message


func _ready() -> void:
	# The autosave comes last.
	var slots: Array[int] = SaveSlots.get_all()
	slots.append(slots.pop_front())
	for slot: int in slots:
		var button := Button.new()
		button.custom_minimum_size = BUTTON_SIZE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(slot_chosen.emit.bind(slot))
		_list.add_child(button)
		_buttons[slot] = button
	(%Back as Button).pressed.connect(close)
	_title.closed.connect(close)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause_menu"):
		close()
		get_viewport().set_input_as_handled()


func open(p_is_saving: bool) -> void:
	is_saving = p_is_saving
	_title.title = "Save game" if is_saving else "Load game"
	refresh()
	show()


## Reads all saves again, and shows a message below them.
func refresh(message: String = "") -> void:
	_message.text = message
	for slot: int in _buttons:
		var summary: SaveSlots.Summary = SaveSlots.get_summary(slot)
		var text: String = summary.get_text() if summary != null else "Empty"
		_buttons[slot].text = "%s: %s" % [SaveSlots.get_slot_name(slot), text]
		_buttons[slot].visible = slot != SaveSlots.AUTOSAVE or not is_saving
		_buttons[slot].disabled = not is_saving and (summary == null or not summary.is_readable)


func close() -> void:
	hide()
	closed.emit()
