class_name PlayerSettings
extends Resource
## Balance values for the player. The instance is data/player.tres.

## Item ID -> amount.
@export var starting_items: Dictionary[StringName, int] = {}
## How far away buildings can be used, in tiles.
@export var reach: float = 3.0
## How far away things can be gathered, in tiles.
@export var gather_reach: float = 1.0
## About how long one swing of a tool takes. It is stretched so that whole swings
## fit into the time an item takes.
@export var swing_seconds: float = 0.5
## How far things move when hit, in pixels, and for how long.
@export var shake_pixels: float = 2.0
@export var shake_seconds: float = 0.16
## The same for the whole screen, when a large building is placed.
@export var screen_shake_pixels: float = 3.0
@export var screen_shake_seconds: float = 0.2
