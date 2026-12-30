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
@export var is_vehicle_part: bool = false

@export_group("When eaten or drunk")
@export var food: float = 0.0
@export var water: float = 0.0
## Negative if it is unhealthy. Medicine restores some, too.
@export var health_change: float = 0.0
## How long the player works and walks faster after it, in game seconds.
@export var well_fed_seconds: float = 0.0

@export_group("Medicine")
## Radiation it adds. Negative if it removes some.
@export var radiation_change: float = 0.0
@export var cures_injury: bool = false


## Whether it is medicine that restores health.
func restores_health() -> bool:
	return health_change > 0.0 and food == 0.0 and water == 0.0


## Gear and vehicle parts are only made now and then, so lists of items leave them
## out while there are none.
func is_rare() -> bool:
	return gear != null or is_vehicle_part
