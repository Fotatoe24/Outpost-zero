class_name ItemDefinition
extends Resource
## Describes one type of item. Instances live in data/items.

## Written to save files, so never change it once released.
@export var id: StringName
@export var display_name: String
@export var icon: Texture2D
## In kg.
@export var weight: float = 0.0
## Set if the player can wear it.
@export var gear: GearDefinition

@export_group("When eaten or drunk")
@export var food: float = 0.0
@export var water: float = 0.0
## Negative if it is unhealthy.
@export var health_change: float = 0.0
