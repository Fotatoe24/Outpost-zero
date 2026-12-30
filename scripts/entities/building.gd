class_name Building
extends StaticBody2D
## Visual and collision for one placed building. Its origin is the center of
## the footprint, which is also the point used for depth sorting.

const FRAMES_PER_SECOND := 8.0
const LIGHT_COLOR := Color("ffcf94")
const LIGHT_TEXTURE_SIDE := 256
## Sizes a new building goes through in its pop, and how long that takes.
const POP_SCALES: Array[float] = [0.8, 1.08, 1.0]
const POP_SECONDS := 0.16
## How long a turret shows its fire.
const FIRE_SECONDS := 0.1

var placed: PlacedBuilding

## At most one of these is set.
var _machine: MachineState
var _belt: BeltState
var _splitter: SplitterState

var _belts: BeltSystem
var _clock: DayClock
var _is_night: bool = false
## Null if it never gives light.
var _light: PointLight2D
## Shared by all lights.
static var _light_texture: GradientTexture2D

## Direction items arrive in if this is a corner belt, or -1.
var _corner_entry: int = -1
## BeltSystem.version when that was looked up.
var _belts_version: int = -1
var _working: bool = false
## Index of the growth sprite shown, or 0 if it has none.
var _growth_stage: int = 0
var _has_growth: bool = false
var _animation_time: float = 0.0
## Turrets: MachineState.shots when it last fired, and how long that still shows.
var _shots: int = 0
var _fire_time: float = 0.0
## Seconds since the last update that did something.
var _waited: float = 0.0

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func setup(building: PlacedBuilding, simulation: Simulation) -> void:
	placed = building
	_machine = simulation.machines.get(building.id)
	_belts = simulation.belts
	_belt = _belts.belts.get(building.id)
	_splitter = _belts.splitters.get(building.id)
	_clock = simulation.clock
	var definition: BuildingDefinition = building.definition
	position = Grid.get_footprint_center(building.get_footprint())
	if _belt != null:
		_corner_entry = _belts.get_corner_entry(building.id)
	_has_growth = not definition.growth_sprites.is_empty()
	_growth_stage = _get_growth_stage()
	_update_sprite()
	if definition.light_radius > 0.0:
		_create_light()
	if definition.solid:
		var shape := ConvexPolygonShape2D.new()
		shape.points = Grid.get_footprint_outline(definition.footprint)
		_collision.shape = shape
	else:
		_collision.disabled = true


## Only displays the simulation's state, and never changes it. Each building only
## looks in every second frame, half of them at a time.
func _process(delta: float) -> void:
	_waited += delta
	if (Engine.get_process_frames() + placed.id) % 2 == 0:
		return
	delta = _waited
	_waited = 0.0
	if _belt != null:
		_process_belt()
		return
	if placed.definition.is_gate:
		_process_gate()
		return
	_update_night()
	if placed.definition.firing_sprite != null:
		_process_turret(delta)
		return
	var working: bool = _is_working()
	var growth_stage: int = _get_growth_stage() if _has_growth else 0
	if working != _working or growth_stage != _growth_stage:
		if working != _working:
			_animation_time = 0.0
		_working = working
		_growth_stage = growth_stage
		_update_sprite()
	if _machine != null and _machine.is_battery():
		_show_frame(get_charge_frame(_machine))
	elif working:
		_animation_time += delta
		_show_frame(int(_animation_time * FRAMES_PER_SECOND) % _sprite.hframes)


## The same for belts. There are so many that they get by with as little as
## possible.
func _process_belt() -> void:
	var version: int = _belts.update()
	if version != _belts_version:
		_belts_version = version
		var corner_entry: int = _belts.get_corner_entry(placed.id)
		if corner_entry != _corner_entry:
			_corner_entry = corner_entry
			_update_sprite()
	if _belt.items.is_empty() or not _belt.is_moving():
		if _working:
			_working = false
			_show_frame(0)
		return
	_working = true
	# Belts share one clock, so the arrows of neighboring belts line up.
	var time: float = Time.get_ticks_msec() / 1000.0 * placed.definition.belt_tiles_per_second
	_show_frame(int(time * FRAMES_PER_SECOND) % _sprite.hframes)


func _process_gate() -> void:
	_show_frame(int(placed.is_open))
	if _collision.disabled != placed.is_open:
		_collision.set_deferred(&"disabled", placed.is_open)


## Looks where it aims.
func _process_turret(delta: float) -> void:
	_fire_time -= delta
	if _machine.shots != _shots:
		_shots = _machine.shots
		_fire_time = FIRE_SECONDS
	var sheet: Texture2D = placed.definition.firing_sprite if _fire_time > 0.0 else placed.definition.sprites[0]
	if _sprite.texture != sheet:
		_sprite.texture = sheet
	_show_frame(_machine.aim)


## Setting a frame costs time even if it stays the same.
func _show_frame(frame: int) -> void:
	if _sprite.frame != frame:
		_sprite.frame = frame


## Lights come on as it gets dark, if the building is not switched off.
func _update_night() -> void:
	var darkness: float = _clock.get_darkness() if _light != null or placed.definition.night_sprite != null else 0.0
	if _light != null:
		_light.color = Color.WHITE.lerp(LIGHT_COLOR, darkness)
		_light.visible = darkness > 0.0 and (_machine == null or _machine.is_running())
	if placed.definition.night_sprite != null and (darkness > 0.5) != _is_night:
		_is_night = darkness > 0.5
		_update_sprite()


## A round, soft light that fades out towards the edge.
static func get_light_texture() -> Texture2D:
	if _light_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color.WHITE)
		gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = gradient
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
		_light_texture.width = LIGHT_TEXTURE_SIDE
		_light_texture.height = LIGHT_TEXTURE_SIDE
	return _light_texture


func _create_light() -> void:
	_light = PointLight2D.new()
	_light.texture = get_light_texture()
	# Added up, the lights of many smelters would turn everything white.
	_light.blend_mode = Light2D.BLEND_MODE_MIX
	# Half as high as wide, like everything on the ground.
	var width: float = placed.definition.light_radius * 2.0 * Grid.TILE_SIZE.x
	_light.scale = Vector2(1.0, 0.5) * width / LIGHT_TEXTURE_SIDE
	add_child(_light)


## Call when the player has just placed it.
func pop() -> void:
	var tween: Tween = create_tween()
	_sprite.scale = Vector2.ONE * POP_SCALES[0]
	for size: float in POP_SCALES.slice(1):
		tween.tween_property(_sprite, ^"scale", Vector2.ONE * size, POP_SECONDS / (POP_SCALES.size() - 1))


## Call after the building was rotated or upgraded.
func update_look() -> void:
	_corner_entry = _belts.get_corner_entry(placed.id) if _belt != null else -1
	_update_sprite()


func _update_sprite() -> void:
	var definition: BuildingDefinition = placed.definition
	if _corner_entry >= 0:
		var sheet: Texture2D = definition.corner_sprites[Vector2i(_corner_entry, placed.rotation)]
		_show_sheet(_sprite, definition, sheet, definition.frame_count)
	elif _is_night:
		_show_sheet(_sprite, definition, definition.night_sprite, 1)
	elif not definition.growth_sprites.is_empty():
		_show_sheet(_sprite, definition, definition.growth_sprites[_growth_stage], 1)
	elif _working and placed.get_working_sprite() != null:
		_show_sheet(_sprite, definition, placed.get_working_sprite(), definition.working_frame_count)
	else:
		_show_sheet(_sprite, definition, placed.get_sprites()[placed.rotation], definition.frame_count)


## A crop that has no room to go stays on the field, fully grown.
func _get_growth_stage() -> int:
	var stages: int = placed.definition.growth_sprites.size()
	if stages == 0:
		return 0
	if _machine.status == MachineState.Status.OUTPUT_FULL:
		return stages - 1
	return _machine.progress * stages / _machine.duration


func _is_working() -> bool:
	if _belt != null:
		return _belt.is_moving()
	if _splitter != null:
		return _splitter.busy_ticks > 0
	return _machine != null and _machine.status == MachineState.Status.WORKING


## From 0 for empty to the last frame for full.
static func get_charge_frame(battery: MachineState) -> int:
	return roundi(float(battery.charge) / battery.get_charge_capacity() * (battery.definition.frame_count - 1))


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


## Where the top left corner of a building's sprite is in the world.
static func get_sprite_corner(building: PlacedBuilding) -> Vector2:
	var front_corner: Vector2 = Grid.get_footprint_outline(building.definition.footprint)[2]
	var sheet_size: Vector2 = building.get_sprites()[building.rotation].get_size()
	var frame_width: float = sheet_size.x / building.definition.frame_count
	return Grid.get_footprint_center(building.get_footprint()) + front_corner - Vector2(frame_width / 2.0, sheet_size.y)


## Shows the first frame, with the bottom of the image on the front corner of
## the footprint. The sprite's parent must be at the footprint center.
static func show_on_sprite(sprite: Sprite2D, definition: BuildingDefinition, rotation_index: int) -> void:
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
