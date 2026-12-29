class_name RuinDefinition
extends GatherTargetDefinition
## A ruin that can be searched once. Instances live in data/ruins.

## Written to save files, so never change it once released.
@export var id: StringName
@export var display_name: String
## First tile (lowest X and Y). In an older save with a building there, it stands
## on the nearest free place instead.
@export var tile: Vector2i
@export var footprint := Vector2i(2, 2)
## Item ID -> amount found.
@export var items: Dictionary[StringName, int] = {}
## Tiles around it that become explored.
@export var reveal_radius: int = 0
@export var sprite: Texture2D
