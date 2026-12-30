class_name DressingSettings
extends Resource
## Where roads, railways and everything beside them go in new worlds. The instance
## is data/dressing.tres. Saves only hold the seed, so changing anything here
## changes the worlds of existing saves and needs a new WorldData.generator.
## Distances are in tiles.

@export_group("Roads")
## How far from the start the middle of the nearest road is.
@export var start_road_distance := Vector2i(12, 24)
## Where the other long roads lie, as a share of the map. Two cross the first
## one, one in each of these places, and one lies beside it.
@export var road_places: Array[Vector2] = [Vector2(0.15, 0.36), Vector2(0.64, 0.85)]
## How long they go straight on, and how far they stray to the sides.
@export var road_leg := Vector2i(50, 130)
@export var road_wander: int = 20
## The longest way from a long road to a ruin.
@export var longest_link: int = 64
## Percentage of road tiles that are cracked, broken and gone.
@export var road_damage := Vector3i(25, 7, 0)
@export var road_damage_in_ash := Vector3i(35, 35, 14)

@export_group("Railways")
@export var railway_count := Vector2i(1, 2)
@export var railway_start_distance: int = 16
## Percentage of tiles that are broken and gone.
@export var rail_damage := Vector2i(10, 0)
@export var rail_damage_in_ash := Vector2i(45, 12)

@export_group("Pylons")
@export var pylon_line_count := Vector2i(2, 3)
@export var pylon_spacing: int = 13

@export_group("Yards")
@export var yard_count := Vector2i(26, 34)
@export var yard_side := Vector2i(9, 15)
## Between the fence and the road.
@export var yard_distance: int = 3
@export var yard_gate: int = 3
## One thing is tried for this many tiles.
@export var yard_tiles_per_prop: int = 9
@export var wooden_share: float = 0.35
## Percentage of fence tiles that are damaged and gone.
@export var fence_damage := Vector2i(30, 8)

@export_group("Houses")
@export var house: RuinDefinition
@export var house_group_count := Vector2i(12, 16)
@export var houses_per_group := Vector2i(2, 4)
@export var house_distance: int = 3
@export var house_gap: int = 4

@export_group("Roadside")
@export var lamp_spacing: int = 11
## Between other things beside the road, and on it.
@export var roadside_spacing := Vector2i(9, 20)
@export var on_road_spacing := Vector2i(22, 50)
@export var toxic_start_distance: int = 45
## Tiles around the start, and around patches and ruins, that stay free.
@export var start_clearance: int = 14
@export var place_clearance: int = 2

@export_group("Decals")
## Percentage of tiles, in the order of WorldDressing.Detail from OIL on: oil,
## puddles, rubble and weeds.
@export var road_decals: Array[int] = [2, 1, 3, 3]
@export var road_decals_in_ash: Array[int] = [2, 0, 9, 1]
@export var roadside_decals: Array[int] = [0, 1, 4, 7]
@export var roadside_decals_in_ash: Array[int] = [1, 0, 9, 1]
@export var yard_decals: Array[int] = [5, 2, 7, 8]
