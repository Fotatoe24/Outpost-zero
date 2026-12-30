class_name SheetAnimation
extends Resource
## An animation of the player or an effect, from a sheet with one frame per
## column. Instances live in data/animations.

@export var id: StringName
@export var sheet: Texture2D
@export var frame_count: int = 4
## 5 for the directions from facing down through right to facing up, or 1.
@export var row_count: int = 1
@export var frames_per_second: float = 8.0
@export var loops: bool = false
## How long the last frame stays.
@export var hold_seconds: float = 0.0
## The frame in which a tool hits, counted from 1. 0 if there is none.
@export var hit_frame: int = 0
## Where the tool hits in each row, relative to the feet, facing right.
@export var hit_points: Array[Vector2] = []
## Slot of the gear whose colors the tool in it gets. Empty if there is no tool.
@export var tool: StringName


func get_seconds() -> float:
	return frame_count / frames_per_second + hold_seconds


## Counted from 0.
func get_frame(time: float) -> int:
	var frame: int = int(time * frames_per_second)
	return frame % frame_count if loops else mini(frame, frame_count - 1)


## Shows it on a sprite whose origin is at the bottom center of the frames.
func show_on(sprite: Sprite2D) -> void:
	if sprite.texture != sheet:
		# So that the frame is never outside the new sheet.
		sprite.frame = 0
		sprite.texture = sheet
		sprite.hframes = frame_count
		sprite.vframes = row_count
	sprite.centered = false
	var frame_size: Vector2 = sheet.get_size() / Vector2(frame_count, row_count)
	sprite.offset = Vector2(-frame_size.x / 2.0, -frame_size.y)
