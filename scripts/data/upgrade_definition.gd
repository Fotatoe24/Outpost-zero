class_name UpgradeDefinition
extends Resource
## An improvement the player can buy for a placed building. Instances live in
## data/upgrades, and BuildingDefinition.upgrades lists them in order.

## Technologies refer to it. Never change it once released.
@export var id: StringName
## One line about what it does.
@export var description: String
## Item ID -> amount. Given back in full when the building is removed.
@export var cost: Dictionary[StringName, int] = {}
## Replace the building's normal sprites, one per rotation. Empty to keep them.
@export var sprites: Array[Texture2D] = []
## Replaces the sheet shown while working. Both need as many frames as those of
## the building.
@export var working_sprite: Texture2D
## Replace the building's chimneys. Set them together with new sprites.
@export var smoke_points: Array[Vector2] = []
## How fast it works, compared to a building without upgrades. 0 to keep it.
@export var speed: float = 0.0
## These replace the building's values. 0 to keep them.
@export var power_use_kw: int = 0
@export var power_output_kw: int = 0
## Lets conveyors load and empty a building that is loaded by hand otherwise.
@export var connects_conveyors: bool = false
