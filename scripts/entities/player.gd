class_name Player
extends CharacterBody2D
## Eight-direction movement and camera zoom.

## Horizontal speed in pixels per second. Vertical movement is halved to match
## the 2:1 projection, which also makes diagonals follow the tile edges.
const SPEED := 220.0
const ISOMETRIC_SCALE := Vector2(1.0, 0.5)
## Distance kept from the map edge, in tiles.
const MAP_MARGIN := 0.5
## Going below 0.75 would show unloaded chunks (see WorldManager.LOAD_RADIUS).
const ZOOM_LEVELS: Array[float] = [0.75, 1.0, 1.5, 2.0, 3.0]

var _zoom_index: int = 1

@onready var _camera: Camera2D = $Camera2D


func _ready() -> void:
	_apply_zoom()


func _physics_process(_delta: float) -> void:
	var direction: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = direction * ISOMETRIC_SCALE * SPEED
	move_and_slide()
	global_position = Grid.clamp_to_map(global_position, MAP_MARGIN)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		_zoom_index = mini(_zoom_index + 1, ZOOM_LEVELS.size() - 1)
		_apply_zoom()
	elif event.is_action_pressed("zoom_out"):
		_zoom_index = maxi(_zoom_index - 1, 0)
		_apply_zoom()


func _apply_zoom() -> void:
	_camera.zoom = Vector2.ONE * ZOOM_LEVELS[_zoom_index]


## Placeholder survivor. The origin is at the feet.
func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, ISOMETRIC_SCALE)
	draw_circle(Vector2.ZERO, 12.0, Color(0.0, 0.0, 0.0, 0.35))
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(-7.0, -28.0, 14.0, 28.0), Color("d9822b"))
	draw_circle(Vector2(0.0, -34.0), 7.0, Color("e8c39e"))
