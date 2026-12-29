class_name GatherableView
extends StaticBody2D
## Visual and collision for one tree, rock or scrap pile. Its origin is the
## center of the tile, which is also the point used for depth sorting.

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func setup(gatherable: GatherableData.Gatherable) -> void:
	position = Grid.tile_to_screen(gatherable.tile)
	var shape := ConvexPolygonShape2D.new()
	shape.points = Grid.get_footprint_outline(Vector2i.ONE)
	_collision.shape = shape


func show_state(gatherable: GatherableData.Gatherable, can_be_seen: bool) -> void:
	var is_empty: bool = gatherable.is_empty()
	var definition: GatherableDefinition = gatherable.definition
	_collision.disabled = is_empty
	_sprite.texture = definition.empty_sprite if is_empty else definition.sprites[gatherable.variant]
	visible = _sprite.texture != null and can_be_seen and gatherable.exists
	if _sprite.texture != null:
		# The bottom of the image goes on the front corner of the tile.
		var size: Vector2 = _sprite.texture.get_size()
		_sprite.offset = Vector2(-size.x / 2.0, Grid.HALF_TILE.y - size.y)


## Call when the player hits it.
func shake(settings: PlayerSettings) -> void:
	Shake.play(_sprite, settings)
