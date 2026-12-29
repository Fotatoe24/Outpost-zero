class_name ObjectiveGoal
extends Resource
## One thing to do for an objective: a counter in ObjectiveProgress that has to
## reach an amount.

## Shown before the amount. Empty if the objective's title says enough.
@export var label: String
@export var counter: StringName
@export var amount: int = 1
## Counts only what happened in the last 60 game seconds.
@export var within_minute: bool = false
