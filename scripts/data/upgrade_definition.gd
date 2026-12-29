class_name UpgradeDefinition
extends Resource
## An improvement the player can buy for a placed building. Instances live in
## data/upgrades, and BuildingDefinition.upgrades lists them in order.

## One line about what it does.
@export var description: String
## Item ID -> amount. Given back in full when the building is removed.
@export var cost: Dictionary[StringName, int] = {}
## Replace the building's normal sprites, one per rotation. Empty to keep them.
@export var sprites: Array[Texture2D] = []
## Lets conveyors load and empty a building that is loaded by hand otherwise.
@export var connects_conveyors: bool = false
