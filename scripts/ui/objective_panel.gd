class_name ObjectivePanel
extends PanelContainer
## The current objective with its progress and a hint. O hides or shows it.

const MESSAGE_SECONDS := 3.0
const DONE_COLOR := Color("7be07b")

var _progress: ObjectiveProgress
var _overview: FactoryOverview
var _is_open: bool = true
## Titles of completed objectives still to be announced, the first one now.
var _messages: Array[String] = []

@onready var _number: Label = %Number
@onready var _title: Label = %Title
@onready var _amounts: Label = %Amounts
@onready var _hint: Label = %Hint
@onready var _message_timer: Timer = %MessageTimer


## The overview uses the same space, so this hides while it is open.
func setup(progress: ObjectiveProgress, overview: FactoryOverview) -> void:
	_progress = progress
	_overview = overview
	_progress.completed.connect(_on_completed)
	_progress.replaced.connect(_on_replaced)
	_message_timer.timeout.connect(_on_message_timeout)
	_overview.visibility_changed.connect(_update_visibility)
	_update_visibility()


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_objectives"):
		_is_open = not _is_open
		_update_visibility()


func _update_visibility() -> void:
	visible = _is_open and not _overview.visible
	if visible:
		_refresh()


func _refresh() -> void:
	var all: Array[ObjectiveDefinition] = ObjectiveCatalog.get_all()
	var current: ObjectiveDefinition = _progress.get_current()
	var is_message: bool = not _messages.is_empty()
	_title.modulate = DONE_COLOR if is_message or current == null else Color.WHITE
	_amounts.visible = not is_message and current != null
	_hint.visible = _amounts.visible
	_number.visible = _amounts.visible
	if is_message:
		_title.text = "Done: %s" % _messages[0]
	elif current == null:
		_title.text = "Your factory runs itself"
	else:
		_number.text = "Objective %d of %d" % [all.find(current) + 1, all.size()]
		_title.text = current.title
		_amounts.text = _get_amounts(current)
		_hint.text = current.hint


func _get_amounts(objective: ObjectiveDefinition) -> String:
	var parts: Array[String] = []
	for goal: ObjectiveGoal in objective.goals:
		var amounts: String = "%d/%d" % [_progress.get_reached(goal), goal.amount]
		parts.append(amounts if goal.label.is_empty() else "%s %s" % [goal.label, amounts])
	return ", ".join(parts)


func _on_completed(objective: ObjectiveDefinition) -> void:
	_messages.append(objective.title)
	if _messages.size() == 1:
		_message_timer.start(MESSAGE_SECONDS)


func _on_message_timeout() -> void:
	_messages.pop_front()
	if not _messages.is_empty():
		_message_timer.start(MESSAGE_SECONDS)


func _on_replaced() -> void:
	_messages.clear()
	_message_timer.stop()
