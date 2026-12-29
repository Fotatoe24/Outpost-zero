class_name BuildingDefinition
extends Resource
## Describes one type of building. Instances live in data/buildings.

## Written to save files, so never change it once released.
@export var id: StringName
@export var display_name: String
## Size in tiles.
@export var footprint := Vector2i.ONE
## One sprite sheet, or four if the building rotates. Rotations go clockwise:
## down-right, down-left, up-left, up-right.
@export var sprites: Array[Texture2D] = []
## Animation frames in each sheet, side by side.
@export var frame_count: int = 1
## Solid buildings block the player.
@export var solid: bool = true


func get_rotation_count() -> int:
	return sprites.size()
