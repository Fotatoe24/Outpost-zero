class_name DepositDefinition
extends Resource
## A resource in the ground, mined by drills or by hand. Instances live in data/deposits.

@export var id: StringName
@export var display_name: String
## Item a drill produces here.
@export var item_id: StringName
## Seconds to mine one item by hand.
@export var hand_seconds: float = 1.5
@export var sprite: Texture2D
