class_name PropView
extends StaticBody2D
## Visual and collision for one prop. Its origin is the center of the footprint,
## which is also the point used for depth sorting.

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func setup(prop: PropData.Prop) -> void:
	var footprint: Rect2i = prop.get_footprint()
	position = Grid.get_footprint_center(footprint)
	var shape := ConvexPolygonShape2D.new()
	shape.points = Grid.get_footprint_outline(footprint.size)
	_collision.shape = shape
	_sprite.texture = prop.get_sprite()
	if prop.definition.sheet_rows > 0:
		_sprite.hframes = 1 << Grid.DIRECTIONS.size()
		_sprite.vframes = prop.definition.sheet_rows
	# As low as the front corner of the footprint. The image is as wide as the
	# footprint, also where that corner isn't in the middle.
	var width: float = float(_sprite.texture.get_width()) / _sprite.hframes
	_sprite.offset = Vector2(-width / 2.0, shape.points[2].y - prop.get_height())


## `neighbors` only matters for fences.
func show_state(prop: PropData.Prop, neighbors: int, is_seen: bool) -> void:
	visible = is_seen
	if prop.definition.sheet_rows > 0:
		_sprite.frame_coords = Vector2i(neighbors, prop.damage)


## Call when the player hits it.
func shake(settings: PlayerSettings) -> void:
	Shake.play(_sprite, settings)
