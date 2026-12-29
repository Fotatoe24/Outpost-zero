class_name Building
extends StaticBody2D
## Visual and collision for one placed building. Its origin is the center of
## the footprint, which is also the point used for depth sorting.

const FRAMES_PER_SECOND := 8.0

var placed: PlacedBuilding

## At most one of these is set.
var _machine: MachineState
var _belt: BeltState

var _belts: BeltSystem
## Direction items arrive in if this is a corner belt, or -1.
var _corner_entry: int = -1
var _working: bool = false
var _animation_time: float = 0.0

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func setup(building: PlacedBuilding, machine: MachineState, belts: BeltSystem) -> void:
	placed = building
	_machine = machine
	_belts = belts
	_belt = belts.belts.get(building.id)
	var definition: BuildingDefinition = building.definition
	position = Grid.get_footprint_center(building.get_footprint())
	if _belt != null:
		_corner_entry = belts.get_corner_entry(building.id)
	_update_sprite()
	if definition.solid:
		var shape := ConvexPolygonShape2D.new()
		shape.points = Grid.get_footprint_outline(definition.footprint)
		_collision.shape = shape
	else:
		_collision.disabled = true


## Only displays the simulation's state, and never changes it.
func _process(delta: float) -> void:
	var working: bool = _is_working()
	var corner_entry: int = _belts.get_corner_entry(placed.id) if _belt != null else -1
	if working != _working or corner_entry != _corner_entry:
		if working != _working:
			_animation_time = 0.0
		_working = working
		_corner_entry = corner_entry
		_update_sprite()
	if working:
		_animation_time += delta
		# Belts share one clock, so the arrows of neighboring belts line up.
		var time: float = _animation_time if _belt == null else Time.get_ticks_msec() / 1000.0
		_sprite.frame = int(time * FRAMES_PER_SECOND) % _sprite.hframes


## Call after the building's rotation changed.
func update_rotation() -> void:
	_corner_entry = _belts.get_corner_entry(placed.id) if _belt != null else -1
	_update_sprite()


func _update_sprite() -> void:
	var definition: BuildingDefinition = placed.definition
	if _corner_entry >= 0:
		var sheet: Texture2D = definition.corner_sprites[Vector2i(_corner_entry, placed.rotation)]
		_show_sheet(_sprite, definition, sheet, definition.frame_count)
	else:
		show_on_sprite(_sprite, definition, placed.rotation, _working)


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
	if use_working_sheet:
		_show_sheet(sprite, definition, definition.working_sprite, definition.working_frame_count)
	else:
		_show_sheet(sprite, definition, definition.sprites[rotation_index], definition.frame_count)


static func _show_sheet(
	sprite: Sprite2D, definition: BuildingDefinition, sheet: Texture2D, frame_count: int
) -> void:
	sprite.frame = 0
	sprite.texture = sheet
	sprite.hframes = frame_count
	sprite.centered = false
	var frame_size: Vector2 = sprite.get_rect().size
	var front_corner: Vector2 = Grid.get_footprint_outline(definition.footprint)[2]
	sprite.offset = front_corner - Vector2(frame_size.x / 2.0, frame_size.y)
