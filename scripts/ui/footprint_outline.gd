class_name FootprintOutline
extends RefCounted
## Marks tiles of the world in the interface.

const LINE_WIDTH := 2.0


## `to_view` turns places in the world into places on the canvas.
static func draw(canvas: Control, to_view: Transform2D, footprint: Rect2i, color: Color) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in Grid.get_footprint_outline(footprint.size):
		points.append(to_view * (Grid.get_footprint_center(footprint) + point))
	canvas.draw_colored_polygon(points, Color(color, 0.25))
	points.append(points[0])
	canvas.draw_polyline(points, color, LINE_WIDTH)
