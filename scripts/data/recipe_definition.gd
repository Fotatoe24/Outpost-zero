class_name RecipeDefinition
extends Resource
## What a machine consumes and produces per cycle. Instances live in data/recipes.

## Item ID -> amount.
@export var inputs: Dictionary[StringName, int] = {}
@export var outputs: Dictionary[StringName, int] = {}
@export var seconds: float = 1.0
