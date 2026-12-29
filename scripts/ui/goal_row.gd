class_name GoalRow
extends HBoxContainer
## One goal of an objective: its name if there are several, a bar and the amount.

const BAR_WIDTH := 150.0

var goal: ObjectiveGoal

var _bar := ColorBar.new()
var _amount := Label.new()


func _init(p_goal: ObjectiveGoal) -> void:
	goal = p_goal
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)
	if not goal.label.is_empty():
		var title := Label.new()
		title.text = goal.label
		title.custom_minimum_size.x = StatRow.NAME_WIDTH
		add_child(title)
	_bar.custom_minimum_size.x = BAR_WIDTH
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_bar)
	_amount.theme_type_variation = &"StrongLabel"
	add_child(_amount)


func show_reached(reached: int) -> void:
	_amount.text = "%d / %d" % [reached, goal.amount]
	_bar.value = float(reached) / goal.amount


func get_text() -> String:
	return _amount.text
