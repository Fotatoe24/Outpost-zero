class_name TechnologyDefinition
extends Resource
## Something the player can research. Instances live in data/technologies.

## Written to save files, so never change it once released.
@export var id: StringName
@export var display_name: String
## One line about what it does.
@export var effect: String
## IDs of the technologies that have to be researched first.
@export var requires: Array[StringName] = []
## Column (the tier, from 0) and row in the research screen.
@export var place: Vector2i
## How many columns its card covers.
@export var columns: int = 1
## Item ID -> amount. Must not be empty.
@export var cost: Dictionary[StringName, int] = {}
@export var seconds: float = 60.0

@export_group("Unlocks")
## IDs. Whatever no technology unlocks is available from the start.
@export var buildings: Array[StringName] = []
@export var recipes: Array[StringName] = []
@export var upgrades: Array[StringName] = []
## Those that drive by themselves.
@export var vehicles: Array[StringName] = []

@export_group("Effects")
## Compared to normal: how fast the player gathers and mines by hand, how fast
## they walk, and how long their warmth lasts. Several technologies multiply.
@export var hand_speed: float = 1.0
@export var walk_speed: float = 1.0
@export var warmth_time: float = 1.0
## Compared to normal, for all machines that make items.
@export var machine_speed: float = 1.0
## Building ID -> what its products per cycle are multiplied by.
@export var output_factors: Dictionary[StringName, int] = {}
