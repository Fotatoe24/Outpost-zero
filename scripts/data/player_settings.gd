class_name PlayerSettings
extends Resource
## Balance values for the player. The instance is data/player.tres.

## Item ID -> amount.
@export var starting_items: Dictionary[StringName, int] = {}
## How far away buildings can be used, in tiles.
@export var reach: float = 3.0
## How far away things can be gathered, in tiles.
@export var gather_reach: float = 1.0
## How fast people are on roads, compared to normal.
@export var road_speed: float = 1.2
## How near a shelter must be to travel to another one, in tiles.
@export var travel_reach: float = 3.0
## Game seconds that travelling 100 tiles takes, and how fast they pass.
@export var travel_seconds: float = 60.0
@export var travel_speed: int = 120
## Real seconds until the screen is black, and the same back again.
@export var travel_fade_seconds: float = 0.4
## About how long one swing of a tool takes. It is stretched so that whole swings
## fit into the time an item takes.
@export var swing_seconds: float = 0.5
## How far things move when hit, in pixels, and for how long.
@export var shake_pixels: float = 2.0
@export var shake_seconds: float = 0.16
## The same for the whole screen, when a large building is placed.
@export var screen_shake_pixels: float = 3.0
@export var screen_shake_seconds: float = 0.2
