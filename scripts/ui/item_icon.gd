class_name ItemIcon
extends TextureRect
## An item's picture, with its name shown while the mouse is over it.


func _init(item: ItemDefinition, side: float) -> void:
	texture = item.icon
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	custom_minimum_size = Vector2(side, side)
	tooltip_text = item.display_name
	# Clicks still reach a button that the icon is on.
	mouse_filter = Control.MOUSE_FILTER_PASS
