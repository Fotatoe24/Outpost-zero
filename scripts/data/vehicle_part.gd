class_name VehiclePart
extends Resource
## One of the parts every vehicle needs. Instances are in data/vehicles.tres.

@export var id: StringName
@export var display_name: String
## What is installed.
@export var item: ItemDefinition
## Repairs cost a part of what this needs.
@export var recipe: RecipeDefinition
## What a bad one does.
@export var bad_effect: String
## Whether that starts below 100 and grows, and not only below
## VehicleSettings.good_condition.
@export var is_gradual: bool = false
