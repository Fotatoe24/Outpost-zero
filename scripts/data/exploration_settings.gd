class_name ExplorationSettings
extends Resource
## How far the player sees, and the places far from the start. The instance is
## data/exploration.tres.

## Tiles around the player that become explored, and around every building in
## saves from before there was anything to explore.
@export var sight: int = 12
## Seconds to search a ruin by hand. Better tools don't help.
@export var search_seconds: float = 5.0
## Markers the player can place on the map, and letters in their names.
@export var max_markers: int = 20
@export var marker_name_length: int = 20
## Tiles from the start to the regions at both ends of the map, and how far their
## edges stray from a straight line.
@export var region_distance: float = 24.0
@export var region_roughness: float = 5.0
## Area -> deposit ID. The two patches at the start are in WorldData, because the
## trees were scattered around them. These lie where there never were any.
@export var patches: Dictionary[Rect2i, StringName] = {}
## Patches added after the regions had got their plants, which are taken off them.
## There must be nothing else on them.
@export var later_patches: Dictionary[Rect2i, StringName] = {}
