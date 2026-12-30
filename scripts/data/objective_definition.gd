class_name ObjectiveDefinition
extends Resource
## One step of the introduction. Instances live in data/objectives.

## Written to save files, so never change it once released.
@export var id: StringName
@export var title: String
## One line that names the key to press.
@export var hint: String
@export var goals: Array[ObjectiveGoal] = []
## Counters of buildings. A save from before version 6 that has all of them has
## done this objective. If empty, it always has to be done.
@export var old_save_buildings: Array[StringName] = []
## Left out in games without workers.
@export var needs_workers: bool = false
## Left out in games in which gear doesn't wear down.
@export var needs_wear: bool = false
## Left out in worlds without hospitals and old pumps.
@export var needs_places: bool = false
## Left out where no vehicles are.
@export var needs_vehicles: bool = false
