class_name RecipeDefinition
extends Resource
## What a machine consumes and produces per cycle. Instances live in data/recipes.

## Written to save files, so never change it once released.
@export var id: StringName
## Item ID -> amount.
@export var inputs: Dictionary[StringName, int] = {}
@export var outputs: Dictionary[StringName, int] = {}
@export var seconds: float = 1.0
## Uses the inputs one by one, spread over the cycle, instead of all at its end.
## The machine only needs one of each to go on.
@export var uses_inputs_gradually: bool = false
