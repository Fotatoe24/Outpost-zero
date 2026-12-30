class_name ProductionGraph
extends Control
## Bars for how much of an item was made in the last ten minutes, the newest on
## the right. The highest one fills the height.

const HEIGHT := 18.0

## Of a ProductionLog.
var amounts := PackedInt32Array():
	set(value):
		if value != amounts:
			amounts = value
			_update()


func _init() -> void:
	custom_minimum_size.y = HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	hide()


func get_highest() -> int:
	var highest: int = 0
	for amount: int in amounts:
		highest = maxi(highest, amount)
	return highest


func _update() -> void:
	visible = not amounts.is_empty()
	var highest: String = Diagnostics.format_rate(ProductionLog.get_per_minute(get_highest()))
	tooltip_text = "Made in the last %d minutes, at most %s" % [ProductionLog.STEPS * ProductionLog.STEP_SECONDS / 60, highest]
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiColors.DIM, 0.12))
	var highest: int = get_highest()
	for index: int in amounts.size():
		if amounts[index] > 0:
			var left: float = floorf(size.x * index / amounts.size())
			var right: float = floorf(size.x * (index + 1) / amounts.size())
			var height: float = maxf(1.0, roundf(size.y * amounts[index] / highest))
			draw_rect(Rect2(left, size.y - height, right - left, height), UiColors.GREEN)
