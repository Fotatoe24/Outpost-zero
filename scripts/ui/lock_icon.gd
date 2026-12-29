class_name LockIcon
extends Control
## A small padlock, drawn because there is no sprite for it.

const COLOR := Color("ffd84a")
const HOLE_COLOR := Color("3a2f12")
const SIDE := 24.0


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_arc(Vector2(SIDE / 2.0, 10.0), 6.0, PI, TAU, 12, COLOR, 3.0)
	draw_rect(Rect2(4.0, 10.0, 16.0, 12.0), COLOR)
	draw_rect(Rect2(11.0, 14.0, 2.0, 4.0), HOLE_COLOR)
