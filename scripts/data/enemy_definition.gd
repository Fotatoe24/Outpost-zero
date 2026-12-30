class_name EnemyDefinition
extends Resource
## One kind of enemy. Instances live in data/enemies.

enum Kind { RAT, MITE, DRONE }

## Written to save files, so never change it once released.
@export var id: StringName
@export var kind: Kind
## Walking frames side by side, one row towards the down-right and one towards the
## up-right. Left mirrors right.
@export var sheet: Texture2D
@export var frame_count: int = 4
@export var frames_per_second: float = 8.0
@export var health: int = 40
@export var tiles_per_second: float = 2.0
## What each bite takes from a building, and the time between two.
@export var damage: int = 0
@export var bite_seconds: float = 1.0
## Rats: how many items they take, the time each takes, and how long they wait
## for more.
@export var most_items: int = 0
@export var take_seconds: float = 0.5
@export var patience_seconds: float = 10.0
## Drones: how long emptying a full battery takes.
@export var drain_seconds: float = 0.0


## Whether nothing on the ground is in its way.
func flies() -> bool:
	return kind == Kind.DRONE
