class_name WorldSettings
extends Resource
## How new worlds are generated. The instance is data/world.tres. Saves only hold
## the seed, so changing anything here changes the worlds of existing saves.
## Distances are in tiles, from the start unless it says otherwise.

@export var size := Vector2i(512, 512)

@export_group("Regions")
## Size of regions: a lower frequency makes them larger. Each world picks its own
## values between X and Y.
@export var region_frequency := Vector2(0.003, 0.0095)
## How far their edges are bent, in tiles.
@export var region_warp := Vector2(15.0, 45.0)
## Share of the map that forest and ash each get, a bit less where they overlap.
@export var region_share := Vector2(0.2, 0.42)
## Nothing but dirt lies within half of this.
@export var start_dirt_radius: float = 42.0
## How far the edges of the start and of the first forest stray from a circle.
@export var place_roughness: float = 18.0

@export_group("Patches")
## The first iron and coal patch, and the angle between them in degrees.
@export var start_patch_distance := Vector2(9.0, 12.0)
@export var start_patch_angle := Vector2(80.0, 180.0)
@export var start_patch_side := Vector2i(6, 7)
## The first copper patch, and the radius of the forest that always surrounds it.
@export var copper_distance := Vector2(38.0, 48.0)
@export var copper_forest_radius: float = 26.0
## Each square of this many tiles gets one patch, if there is space.
@export var patch_spacing: int = 57
@export var patch_side := Vector2i(5, 7)
## Added to the sides of patches at the edge of the map, less for nearer ones.
@export var patch_growth: float = 6.0
@export var patch_min_distance: float = 45.0
## Where the first rich patches lie, and where all in the ash are rich.
@export var rich_distance := Vector2(60.0, 200.0)
## Chance to be rich outside the ash, compared to in it.
@export var rich_share_elsewhere: float = 0.4
## Share of copper among the patches in forests. The rest is iron and coal.
@export var copper_share: float = 0.5
## Large copper patches, one in each direction, in a forest or else in dirt.
@export var far_copper_count: int = 4
@export var far_copper_distance := Vector2(160.0, 235.0)
@export var far_copper_side := Vector2i(11, 13)
## How far they stray from directions that are equally far apart, in degrees.
@export var far_copper_stray: float = 20.0
## Copper patches of normal size anywhere, also in a forest or else in dirt.
@export var more_copper_count: int = 3
## Tiles between two patches of the same ore, rich or not.
@export var same_ore_gap: int = 12

@export_group("Ruins")
@export var ruin_count := Vector2i(36, 44)
## The first one is near.
@export var first_ruin_distance := Vector2(22.0, 32.0)
@export var ruin_min_distance: float = 30.0
## Between two ruins.
@export var ruin_gap: float = 26.0
## Chance to use a place outside the ash, compared to in it.
@export var ruin_share_elsewhere: float = 0.35

@export_group("Clearance")
## Tiles without plants around the start, and around patches and ruins.
@export var start_clearance: int = 6
@export var place_clearance: int = 2
## Tiles between places and the edge of the map.
@export var edge_margin: int = 4
