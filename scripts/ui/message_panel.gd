class_name MessagePanel
extends PanelContainer
## A message on a dark panel with an icon, as wide as its text needs. Hidden while
## there is none.

## Signs for messages without a picture.
const INFO := "i"
const PROBLEM := "!"
## Longer texts continue on the next line.
const MOST_TEXT_WIDTH := 308.0
const BORDER_WIDTH := 2.0
const BORDER_INSET := 3.0

@export var label: Label
@export var icon: TextureRect
@export var badge: Control
@export var sign_label: Label

var _is_urgent: bool = false


## Shows the sign if there is no picture. Urgent ones get a red border.
func show_message(text: String, picture: Texture2D = null, sign_text: String = INFO, is_urgent: bool = false) -> void:
	label.text = text
	label.visible = not text.is_empty()
	visible = label.visible
	var width: float = label.get_theme_font("font").get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")
	).x
	label.custom_minimum_size.x = minf(ceilf(width) + 1.0, MOST_TEXT_WIDTH)
	icon.texture = picture
	icon.visible = picture != null
	badge.visible = picture == null
	sign_label.text = sign_text
	_is_urgent = is_urgent
	queue_redraw()


func clear() -> void:
	show_message("")


func is_urgent() -> bool:
	return _is_urgent


func _draw() -> void:
	if _is_urgent:
		var area := Rect2(Vector2.ZERO, size).grow(-BORDER_INSET)
		draw_rect(area, UiColors.RED, false, BORDER_WIDTH)
