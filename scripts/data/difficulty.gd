class_name Difficulty
extends Resource
## How much trouble enemies are. Instances are in data/combat.tres.

## Written to save files, so never change it once released.
@export var id: StringName
@export var display_name: String
@export var description: String
@export var has_enemies: bool = true
## Compared to normal: how fast smoke builds up the threat, and the health of
## enemies.
@export var threat_rate: float = 1.0
@export var enemy_health: float = 1.0
