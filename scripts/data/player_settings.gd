class_name PlayerSettings
extends Resource
## Balance values for the player. The instance is data/player.tres.

## Item ID -> amount.
@export var starting_items: Dictionary[StringName, int] = {}
## How far away buildings can be used, in tiles.
@export var reach: float = 3.0
## How far away things can be gathered, in tiles.
@export var gather_reach: float = 1.0
