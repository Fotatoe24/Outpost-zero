class_name LogPanel
extends Control
## A main log that was just found. The game goes on behind it, so it stays above
## the player, and only its own window takes clicks.

@export var runner: SimulationRunner

## Still to be read, the first one now.
var _logs: Array[StoryText] = []

@onready var _title: TitleBar = %Title
@onready var _text: Label = %Text
@onready var _author: Label = %Author
@onready var _next: Button = %Next


func _ready() -> void:
	_title.closed.connect(close)
	_next.pressed.connect(_show_next)
	runner.simulation.story.log_found.connect(_on_log_found)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause_menu"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	_logs.clear()
	hide()


func _on_log_found(log: StoryText) -> void:
	if GameSettings.has_story():
		_logs.append(log)
		_refresh()
		show()


func _show_next() -> void:
	_logs.pop_front()
	if _logs.is_empty():
		hide()
	else:
		_refresh()


func _refresh() -> void:
	_title.title = _logs[0].title
	_text.text = _logs[0].text
	_author.text = _logs[0].author
	_next.text = "Next" if _logs.size() > 1 else "Close"
