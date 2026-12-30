class_name ObjectivePanel
extends PanelContainer
## The current objective with its progress and a hint. O hides or shows it.

const MESSAGE_SECONDS := 3.0

var _progress: ObjectiveProgress
var _story: Story
var _overview: FactoryOverview
var _is_open: bool = true
## Titles of completed objectives still to be announced, the first one now.
var _messages: Array[String] = []
## Whose goals have rows now.
var _shown: ObjectiveDefinition
var _goal_rows: Array[GoalRow] = []

@onready var _number: Label = %Number
@onready var _title: Label = %Title
@onready var _goals: VBoxContainer = %Goals
@onready var _hint: Label = %Hint
@onready var _message_timer: Timer = %MessageTimer


## The overview uses the same space, so this hides while it is open.
func setup(progress: ObjectiveProgress, story: Story, overview: FactoryOverview) -> void:
	_progress = progress
	_story = story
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
	var all: Array[ObjectiveDefinition] = _progress.get_objectives()
	var current: ObjectiveDefinition = _progress.get_current()
	var is_message: bool = not _story.is_over and not _messages.is_empty()
	var is_finished: bool = _story.is_over or current == null
	_title.modulate = UiColors.GREEN if is_message else Color.WHITE
	_goals.visible = not is_message and not is_finished
	_hint.visible = _goals.visible
	_number.visible = _goals.visible
	if is_message:
		_title.text = "Done: %s" % _messages[0]
	elif is_finished:
		_title.text = _story.settings.objective_text
	else:
		_number.text = "OBJECTIVE %d / %d" % [all.find(current) + 1, all.size()]
		_title.text = current.title
		_refresh_goals(current)
		_hint.text = current.hint


func _refresh_goals(objective: ObjectiveDefinition) -> void:
	if objective != _shown:
		_shown = objective
		for row: GoalRow in _goal_rows:
			_goals.remove_child(row)
			row.queue_free()
		_goal_rows.clear()
		for goal: ObjectiveGoal in objective.goals:
			var row := GoalRow.new(goal)
			_goals.add_child(row)
			_goal_rows.append(row)
	for row: GoalRow in _goal_rows:
		row.show_reached(_progress.get_reached(row.goal))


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
