class_name RuinDefinition
extends GatherTargetDefinition
## A ruin that can be searched. Instances live in data/ruins.

enum Kind { TRUCK, FACTORY, TOWER }

## Written to save files, so never change it once released.
@export var id: StringName
@export var display_name: String
## Which notes can be found in it.
@export var kind: Kind
## First tile (lowest X and Y). In an older save with a building there, it stands
## on the nearest free place instead.
@export var tile: Vector2i
@export var footprint := Vector2i(2, 2)
## How many times it can be searched.
@export var searches: int = 1
## Item ID -> amount found in each search.
@export var items: Dictionary[StringName, int] = {}
## Whether the last search also finds a technology.
@export var has_technology: bool = false
## Tiles around it that become explored.
@export var reveal_radius: int = 0
@export var sprite: Texture2D
## Small ones hold no logs or notes, and have a smaller sign on the map.
@export var is_small: bool = false

@export_group("Radiation")
## Per second beside it, and how many tiles away that drops to 0.
@export var radiation: float = 0.0
@export var radiation_reach: float = 0.0

@export_group("After the ending")
## Where smoke comes from at night, in pixels of the sprite.
@export var smoke_points: Array[Vector2] = []
## Of the glow at night, in tiles. 0 for none.
@export var glow_radius: float = 0.0
