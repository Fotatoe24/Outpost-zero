class_name Player
extends CharacterBody2D
## Eight-direction movement, driving, gathering and camera zoom.

## The player is back after dying.
signal got_up
signal honked
## The player wants to get into one that can't drive.
signal wreck_used(vehicle: Vehicle)

## Normal horizontal speed in pixels per second. Vertical movement is halved to match
## the 2:1 projection, which also makes diagonals follow the tile edges.
const SPEED := 220.0
const ISOMETRIC_SCALE := Vector2(1.0, 0.5)
## Distance kept from the map edge, in tiles.
const MAP_MARGIN := 0.5
## Going below 0.75 would show unloaded chunks (see WorldManager.LOAD_RADIUS).
const ZOOM_LEVELS: Array[float] = [0.75, 1.0, 1.5, 2.0, 3.0]

@export var runner: SimulationRunner

var _zoom_index: int = 1
## Where the camera looks, relative to the player.
var _camera_offset := Vector2.ZERO
## Null until the screen has been shaken.
var _camera_shake: Tween

@onready var animator: PlayerAnimator = $Sprite2D
@onready var _camera: Camera2D = $Camera2D
@onready var _collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	_apply_zoom()
	animator.setup(runner)
	runner.simulation.player_died.connect(_on_died)
	runner.simulation.travel_finished.connect(func() -> void: move_to(runner.simulation.player_position))


func _physics_process(delta: float) -> void:
	if animator.is_collapsing():
		animator.animate(Vector2.ZERO, delta)
		if not animator.is_collapsing():
			_get_up()
		return
	if runner.simulation.is_travelling():
		animator.animate(Vector2.ZERO, delta)
		return
	# While typing, letters are not for walking or gathering.
	var is_typing: bool = get_viewport().gui_get_focus_owner() is LineEdit
	if runner.simulation.vehicles.driven != null:
		_drive(delta, is_typing)
		return
	var direction := Vector2.ZERO
	if not is_typing:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if not direction.is_zero_approx():
		_look_at_offset(Vector2.ZERO)
	velocity = direction * ISOMETRIC_SCALE * SPEED * runner.simulation.get_walk_speed()
	move_and_slide()
	global_position = runner.simulation.world_data.clamp_to_map(global_position, MAP_MARGIN)
	runner.simulation.player_position = Grid.screen_to_grid(global_position)
	runner.simulation.is_walking = not direction.is_zero_approx()
	runner.simulation.is_gathering = not is_typing and Input.is_action_pressed("gather")
	animator.animate(direction, delta)


func _unhandled_input(event: InputEvent) -> void:
	var driven: Vehicle = runner.simulation.vehicles.driven
	if event.is_action_pressed("gather"):
		_use_vehicle()
	elif event.is_action_pressed("heal") and driven != null:
		honked.emit()
	elif event.is_action_pressed("toggle_lights") and driven != null:
		driven.has_lights = not driven.has_lights
	elif event.is_action_pressed("zoom_in"):
		_zoom_index = mini(_zoom_index + 1, ZOOM_LEVELS.size() - 1)
		_apply_zoom()
	elif event.is_action_pressed("zoom_out"):
		_zoom_index = maxi(_zoom_index - 1, 0)
		_apply_zoom()


func _drive(delta: float, is_typing: bool) -> void:
	var throttle: float = 0.0
	var steering: float = 0.0
	if not is_typing:
		throttle = Input.get_axis("move_down", "move_up")
		steering = Input.get_axis("move_left", "move_right")
	if throttle != 0.0:
		_look_at_offset(Vector2.ZERO)
	runner.simulation.drive(delta, throttle, steering)
	runner.simulation.is_walking = false
	runner.simulation.is_gathering = false
	velocity = Vector2.ZERO
	global_position = Grid.grid_to_screen(runner.simulation.player_position)
	animator.animate(Vector2.ZERO, delta)


## Gets out, or into the one beside the player.
func _use_vehicle() -> void:
	var simulation: Simulation = runner.simulation
	if animator.is_collapsing() or simulation.is_travelling():
		return
	if simulation.vehicles.driven != null:
		simulation.leave_vehicle()
		move_to(simulation.player_position)
		return
	var vehicle: Vehicle = simulation.get_vehicle_to_enter()
	if vehicle == null:
		return
	if simulation.enter_vehicle(vehicle):
		move_to(simulation.player_position)
	else:
		wreck_used.emit(vehicle)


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
	animator.reset()
	_look_at_offset(Vector2.ZERO)


## Unless the player turned it off.
func shake_camera() -> void:
	if not GameSettings.has_screen_shake():
		return
	if _camera_shake != null:
		_camera_shake.kill()
	var settings: PlayerSettings = runner.simulation.player_settings
	var distance := Vector2(0.0, settings.screen_shake_pixels)
	_camera_shake = Shake.play_on(_camera, ^"offset", Vector2.ZERO, distance, settings.screen_shake_seconds)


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


## The simulation has already brought the player back, but here that waits until
## the collapse has been seen.
func _on_died(_lost: Dictionary[StringName, int], _is_at_shelter: bool) -> void:
	runner.simulation.is_walking = false
	runner.simulation.is_gathering = false
	animator.collapse()


func _get_up() -> void:
	var simulation: Simulation = runner.simulation
	var place: Vector2 = simulation.player_position
	# Something may have been built there in the meantime.
	if simulation.is_solid(Vector2i(place.floor())):
		place = Vector2(simulation.find_free_tile(place)) + Vector2(0.5, 0.5)
	move_to(place)
	got_up.emit()
