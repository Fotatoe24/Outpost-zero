class_name GatherTargetDefinition
extends Resource
## Base for everything the player gathers from or searches. Says how that looks.

## IDs of animations in data/animations.
@export var gather_animation: StringName = &"mine"
@export var hit_effect: StringName = &"fx_stone"
## Slot of the tool that makes it faster. Empty if none does.
@export var tool: StringName
