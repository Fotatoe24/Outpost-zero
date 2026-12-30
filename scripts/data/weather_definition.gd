class_name WeatherDefinition
extends Resource
## A kind of weather, what it does and how it looks. Instances live in
## data/weather.

@export var id: StringName
@export var display_name: String
## How the player can prepare, shown with every warning.
@export var tip: String
## Shown with the warnings.
@export var icon: Texture2D

@export_group("Effects")
## Share of their power that solar panels make.
@export var solar_share: float = 1.0
## How fast needs drop, compared to normal.
@export var water_rate: float = 1.0
@export var warmth_rate: float = 1.0
## Whether warmth also drops by day.
@export var is_cold: bool = false
## How fast buildings that collect rain work, compared to normal.
@export var rain_rate: float = 1.0

@export_group("Look")
## Covers everything. Its alpha is how strong it is.
@export var tint: Color
@export var particle_color: Color
@export var particle_count: int = 0
## Pixels per second. Particles are streaks in this direction.
@export var particle_velocity: Vector2
## Shortest and longest.
@export var particle_lengths: Vector2
## Slowest and fastest, compared to the velocity.
@export var particle_speeds: Vector2 = Vector2(0.75, 1.25)
@export var particle_width: float = 1.0
## How far particles sway to both sides, in pixels.
@export var particle_sway: float = 0.0
## Whether they fade in and out on their way.
@export var particles_glimmer: bool = false
## Large and soft, drifting across the screen.
@export var cloud_count: int = 0
@export var cloud_color: Color
@export var cloud_size: Vector2
@export var cloud_velocity: Vector2
## How far hot air moves the ground to the sides, in pixels.
@export var shimmer_pixels: float = 0.0
