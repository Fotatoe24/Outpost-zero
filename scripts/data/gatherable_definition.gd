class_name GatherableDefinition
extends GatherTargetDefinition
## Something on the ground the player gathers by hand, such as a tree. Each one
## takes one tile. Instances live in data/resources.

@export var id: StringName
@export var display_name: String
@export var item_id: StringName
## Items in a full one.
@export var amount: int = 1
@export var seconds_per_item: float = 0.5
## Game seconds until an empty one is full again.
@export var return_seconds: float = 300.0
## How common it is, relative to the others.
@export var share: int = 1
## For types added later, which have a share of 0: chance per tile that is still
## free, in tenths of a percent. This leaves the older ones where they were.
@export var added_chance: int = 0
## Variants, chosen per tile.
@export var sprites: Array[Texture2D] = []
## Shown while empty. If not set, nothing is.
@export var empty_sprite: Texture2D
