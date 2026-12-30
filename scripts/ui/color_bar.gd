class_name ColorBar
extends ProgressBar
## A thin bar in any color, from 0 to 1 unless `max_value` says otherwise.

const HEIGHT := 12.0

@export var color := UiColors.GOLD:
	set(value):
		if value == color:
			return
		color = value
		if is_node_ready():
			_apply_color()


func _init() -> void:
	max_value = 1.0
	step = 0.001
	show_percentage = false
	custom_minimum_size.y = HEIGHT
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_apply_color()


func _apply_color() -> void:
	remove_theme_stylebox_override("fill")
	var fill: StyleBoxTexture = get_theme_stylebox("fill").duplicate()
	fill.modulate_color = color
	add_theme_stylebox_override("fill", fill)
