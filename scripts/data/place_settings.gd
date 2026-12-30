class_name PlaceSettings
extends Resource
## Where the dangerous places of new worlds are. The instance is
## data/places.tres. Saves only hold the seed, so changing anything here changes
## the worlds of existing saves and needs a new WorldData.generator. Distances
## are in tiles.

@export_group("Radiation patches")
@export var patch_count := Vector2i(8, 12)
@export var patch_side := Vector2i(6, 10)
## Radiation per second on it, and how far around it that drops to 0.
@export var patch_strength: float = 1.5
@export var patch_reach: float = 4.0
## Only where the ash goes on this far in every direction.
@export var patch_depth: int = 12
@export var patch_start_distance: float = 60.0
@export var patch_gap: int = 24
## From deposits. Half of the patches are tried this near to a rich one.
@export var patch_ore_distance := Vector2i(3, 6)
@export var patch_ruin_distance: int = 8
## How far outside the radiation of anything its signs stand.
@export var sign_distance: int = 1
