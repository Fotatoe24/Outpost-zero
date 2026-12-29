class_name Building
extends StaticBody2D
## Visual and collision for one placed building. Its origin is the center of
## the footprint, which is also the point used for depth sorting.

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func setup(building: PlacedBuilding) -> void:
	var definition: BuildingDefinition = building.definition
	position = Grid.get_footprint_center(building.get_footprint())
	show_on_sprite(_sprite, definition, building.rotation)
	if definition.solid:
		var shape := ConvexPolygonShape2D.new()
		shape.points = Grid.get_footprint_outline(definition.footprint)
		_collision.shape = shape
	else:
		_collision.disabled = true


## Shows the first (idle) frame, with the bottom of the image on the front
## corner of the footprint. The sprite's parent must be at the footprint center.
static func show_on_sprite(sprite: Sprite2D, definition: BuildingDefinition, rotation_index: int) -> void:
	sprite.texture = definition.sprites[rotation_index]
	sprite.hframes = definition.frame_count
	sprite.frame = 0
	sprite.centered = false
	var frame_size: Vector2 = sprite.get_rect().size
	var front_corner: Vector2 = Grid.get_footprint_outline(definition.footprint)[2]
	sprite.offset = front_corner - Vector2(frame_size.x / 2.0, frame_size.y)
