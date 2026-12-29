class_name TitleBar
extends PanelContainer
## The top of a window: its title and a button to close it.

signal closed

@export var title: String:
	set(value):
		title = value
		if is_node_ready():
			_title.text = value
@export var can_close: bool = true

@onready var _title: Label = %Title
@onready var _close: Button = %Close


func _ready() -> void:
	_title.text = title
	_close.visible = can_close
	_close.pressed.connect(closed.emit)
