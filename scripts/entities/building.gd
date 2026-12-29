class_name Building
extends StaticBody2D
## Visual and collision for one placed building. Its origin is the center of
## the footprint, which is also the point used for depth sorting.

const FRAMES_PER_SECOND := 8.0

var placed: PlacedBuilding

## At most one of these is set.
var _machine: MachineState
var _belt: BeltState
var _working: bool = false
var _animation_time: float = 0.0

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func setup(building: PlacedBuilding, machine: MachineState, belt: BeltState) -> void:
	placed = building
	_machine = machine
	_belt = belt
	var definition: BuildingDefinition = building.definition
	position = Grid.get_footprint_center(building.get_footprint())
	show_on_sprite(_sprite, definition, building.rotation)
	if definition.solid:
		var shape := ConvexPolygonShape2D.new()
		shape.points = Grid.get_footprint_outline(definition.footprint)
		_collision.shape = shape
	else:
		_collision.disabled = true


## Only displays the simulation's state, and never changes it.
func _process(delta: float) -> void:
	var working: bool = _is_working()
	if working != _working:
		_working = working
		_animation_time = 0.0
		show_on_sprite(_sprite, placed.definition, placed.rotation, working)
	if working:
		_animation_time += delta
		_sprite.frame = int(_animation_time * FRAMES_PER_SECOND) % _sprite.hframes


## Call after the building's rotation changed.
func update_rotation() -> void:
	show_on_sprite(_sprite, placed.definition, placed.rotation, _working)


func _is_working() -> bool:
	if _belt != null:
		return _belt.is_moving()
	return _machine != null and _machine.status == MachineState.Status.WORKING


## Whether a visible (not transparent) part of the sprite covers a point.
func covers_point(point: Vector2) -> bool:
	return _sprite.is_pixel_opaque(_sprite.to_local(point))


## Whether this is drawn in front of another building.
func is_in_front_of(other: Building) -> bool:
	if placed.definition.solid != other.placed.definition.solid:
		return placed.definition.solid
	if position.y != other.position.y:
		return position.y > other.position.y
	return get_index() > other.get_index()


## Shows the first frame, with the bottom of the image on the front corner of
## the footprint. The sprite's parent must be at the footprint center.
static func show_on_sprite(
	sprite: Sprite2D, definition: BuildingDefinition, rotation_index: int, working: bool = false
) -> void:
	var use_working_sheet: bool = working and definition.working_sprite != null
	sprite.frame = 0
	sprite.texture = definition.working_sprite if use_working_sheet else definition.sprites[rotation_index]
	sprite.hframes = definition.working_frame_count if use_working_sheet else definition.frame_count
	sprite.centered = false
	var frame_size: Vector2 = sprite.get_rect().size
	var front_corner: Vector2 = Grid.get_footprint_outline(definition.footprint)[2]
	sprite.offset = front_corner - Vector2(frame_size.x / 2.0, frame_size.y)
