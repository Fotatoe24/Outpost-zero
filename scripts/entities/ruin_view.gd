class_name RuinView
extends StaticBody2D
## Visual and collision for one ruin. Its origin is the center of the footprint,
## which is also the point used for depth sorting.

## Searched ones are darker.
const SEARCHED_COLOR := Color(0.62, 0.62, 0.66)

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func setup(definition: RuinDefinition) -> void:
	var shape := ConvexPolygonShape2D.new()
	shape.points = Grid.get_footprint_outline(definition.footprint)
	_collision.shape = shape
	_sprite.texture = definition.sprite
	# The bottom of the image goes on the front corner of the footprint.
	var image_size: Vector2 = definition.sprite.get_size()
	var front_corner: Vector2 = shape.points[2]
	_sprite.offset = front_corner - Vector2(image_size.x / 2.0, image_size.y)


func show_state(ruin: RuinData.Ruin, is_found: bool) -> void:
	position = Grid.get_footprint_center(ruin.get_footprint())
	visible = is_found
	_sprite.modulate = SEARCHED_COLOR if ruin.is_searched else Color.WHITE


## Call when the player hits it.
func shake(settings: PlayerSettings) -> void:
	Shake.play(_sprite, settings)
