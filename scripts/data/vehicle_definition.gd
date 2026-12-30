class_name VehicleDefinition
extends Resource
## A kind of vehicle the player can drive. Instances live in data/vehicles.

@export var id: StringName
@export var display_name: String

@export_group("Look")
## 8 columns, the directions clockwise from the right, and a row per state.
@export var sheet: Texture2D
@export var row_count: int = 3
## The row with the player on it, and with cargo, or -1 if it looks the same.
@export var driven_row: int = -1
@export var loaded_row: int = -1
@export var wreck_row: int = 2
## Pixels from the bottom of a frame to the middle of the vehicle on the ground.
@export var ground_pixels: int = 34

@export_group("Driving")
## Compared to the walking speed of VehicleSettings.
@export var speed: float = 2.0
## Of the circle that can't touch anything solid, in tiles.
@export var radius: float = 0.5
@export var acceleration_seconds: float = 1.0
@export var turn_degrees_per_second: float = 150.0

@export_group("Load")
@export var cargo_kg: float = 40.0
@export var fuel_capacity: int = 10
@export var tiles_per_fuel: float = 40.0

@export_group("World")
## Wrecks of it in each world.
@export var wreck_count: int = 5
