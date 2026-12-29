class_name Player
extends CharacterBody2D
## Eight-direction movement, gathering, walk animation and camera zoom.

## Normal horizontal speed in pixels per second. Vertical movement is halved to match
## the 2:1 projection, which also makes diagonals follow the tile edges.
const SPEED := 220.0
const ISOMETRIC_SCALE := Vector2(1.0, 0.5)
## Distance kept from the map edge, in tiles.
const MAP_MARGIN := 0.5
## Going below 0.75 would show unloaded chunks (see WorldManager.LOAD_RADIUS).
const ZOOM_LEVELS: Array[float] = [0.75, 1.0, 1.5, 2.0, 3.0]
const WALK_FRAMES_PER_SECOND := 8.0

@export var runner: SimulationRunner

var _zoom_index: int = 1
var _walk_time: float = 0.0
## Where the camera looks, relative to the player.
var _camera_offset := Vector2.ZERO

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _camera: Camera2D = $Camera2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	_apply_zoom()
	runner.simulation.player_died.connect(_on_died)


func _physics_process(delta: float) -> void:
	var direction: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if not direction.is_zero_approx():
		_look_at_offset(Vector2.ZERO)
	velocity = direction * ISOMETRIC_SCALE * SPEED * runner.simulation.research.walk_speed
	move_and_slide()
	global_position = Grid.clamp_to_map(global_position, MAP_MARGIN)
	runner.simulation.player_position = Grid.screen_to_grid(global_position)
	runner.simulation.is_walking = not direction.is_zero_approx()
	runner.simulation.is_gathering = Input.is_action_pressed("gather")
	_animate(direction, delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		_zoom_index = mini(_zoom_index + 1, ZOOM_LEVELS.size() - 1)
		_apply_zoom()
	elif event.is_action_pressed("zoom_out"):
		_zoom_index = maxi(_zoom_index - 1, 0)
		_apply_zoom()


## Moves the camera to a point until the player walks.
func show_point(point: Vector2) -> void:
	_look_at_offset(point - global_position)


## Where the camera is looking.
func get_camera_point() -> Vector2:
	return global_position + _camera_offset


## `grid_position` is in tiles.
func move_to(grid_position: Vector2) -> void:
	global_position = Grid.grid_to_screen(grid_position)
	runner.simulation.player_position = grid_position
	_look_at_offset(Vector2.ZERO)


func _look_at_offset(offset: Vector2) -> void:
	_camera_offset = offset
	_camera.position = offset


## Whether the player's collision circle touches a footprint.
func overlaps_footprint(footprint: Rect2i) -> bool:
	var feet: Vector2 = global_position - Grid.get_footprint_center(footprint)
	var outline: PackedVector2Array = Grid.get_footprint_outline(footprint.size)
	if Geometry2D.is_point_in_polygon(feet, outline):
		return true
	var radius: float = (_collision.shape as CircleShape2D).radius
	for index: int in outline.size():
		var next: Vector2 = outline[(index + 1) % outline.size()]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(feet, outline[index], next)
		if feet.distance_to(closest) < radius:
			return true
	return false


func _apply_zoom() -> void:
	_camera.zoom = Vector2.ONE * ZOOM_LEVELS[_zoom_index]


## Sheet rows run from facing down (0) through right (2) to facing up (4).
## Left-facing directions mirror the right-facing rows.
func _animate(direction: Vector2, delta: float) -> void:
	if direction.is_zero_approx():
		_walk_time = 0.0
		_sprite.frame_coords.x = 0
		return
	_walk_time += delta * runner.simulation.research.walk_speed
	var column: int = int(_walk_time * WALK_FRAMES_PER_SECOND) % _sprite.hframes
	var row: int = roundi(Vector2.DOWN.angle_to(Vector2(absf(direction.x), direction.y)) / -(PI / 4.0))
	_sprite.frame_coords = Vector2i(column, row)
	_sprite.flip_h = direction.x < 0.0


func _on_died(_lost: Dictionary[StringName, int], _is_at_shelter: bool) -> void:
	move_to(runner.simulation.player_position)
