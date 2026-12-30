class_name PropDefinition
extends GatherTargetDefinition
## Something people left behind, such as a car wreck or a fence. It is solid until
## the player dismantles or repairs it, and never returns. Instances live in data/props.
## Worlds are made from the footprints and shares, so changing those needs a new
## WorldData.generator.

@export var id: StringName
@export var display_name: String
## When it runs down-right. The other way round when it is turned.
@export var footprint := Vector2i.ONE
@export var sprite: Texture2D
## When it runs down-left. Not set for those that look the same.
@export var turned_sprite: Texture2D
## For fences: the sprite is a sheet with one column for each combination of
## neighbors (1 down-right, 2 down-left, 4 up-left, 8 up-right), and rows for how
## damaged it is. 0 for everything else.
@export var sheet_rows: int = 0
@export var map_color := Color("8a8578")

@export_group("Dismantling")
## Also to repair it.
@export var seconds: float = 3.0
## Item ID -> amount.
@export var items: Dictionary[StringName, int] = {}

@export_group("Repairing")
## The ID of the building it becomes. Then it can't be dismantled.
@export var becomes: StringName
## Item ID -> amount.
@export var repair_cost: Dictionary[StringName, int] = {}

@export_group("Harm")
## How near the player gets hurt, in tiles. 0 for never.
@export var harm_radius: float = 0.0
## Health per game second.
@export var harm: float = 0.0
## Radiation per second beside it, and how many tiles away that drops to 0.
@export var radiation: float = 0.0
@export var radiation_reach: float = 0.0

@export_group("Where it stands")
## How common it is, relative to the others in the same kind of place.
@export var roadside_share: int = 0
@export var on_road_share: int = 0
@export var yard_share: int = 0


func can_be_repaired() -> bool:
	return not becomes.is_empty()


func can_turn() -> bool:
	return turned_sprite != null


func get_footprint(is_turned: bool) -> Vector2i:
	return Vector2i(footprint.y, footprint.x) if is_turned else footprint
