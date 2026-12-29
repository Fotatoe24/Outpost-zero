class_name PowerRangeOutline
extends Node2D
## Shows the area a generator powers or a Woodcutter cuts trees in.

const COLOR := Color("5ec8ff")

## In tiles.
var _size: Vector2i


func show_range(footprint: Rect2i, building_range: int) -> void:
	var area: Rect2i = footprint.grow(building_range)
	position = Grid.get_footprint_center(area)
	_size = area.size
	show()
	queue_redraw()


func _draw() -> void:
	var outline: PackedVector2Array = Grid.get_footprint_outline(_size)
	draw_colored_polygon(outline, Color(COLOR, 0.08))
	outline.append(outline[0])
	draw_polyline(outline, Color(COLOR, 0.8), 2.0)
