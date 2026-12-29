class_name DepositDefinition
extends GatherTargetDefinition
## A resource in the ground, mined by drills or by hand. Instances live in data/deposits.

@export var id: StringName
@export var display_name: String
## Item a drill produces here.
@export var item_id: StringName
## Seconds to mine one item by hand.
@export var hand_seconds: float = 1.5
## Compared to normal, for drills only.
@export var drill_speed: float = 1.0
## Names of the objective counters that a building on it adds to.
@export var counts_as: Array[StringName] = []
@export var sprite: Texture2D
@export var map_color: Color
