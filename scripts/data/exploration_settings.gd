class_name ExplorationSettings
extends Resource
## How far the player sees, and the places far from the start. The instance is
## data/exploration.tres.

## Tiles around the player that become explored, and around every building in
## saves from before there was anything to explore.
@export var sight: int = 12
## Seconds to search a ruin by hand. Better tools don't help.
@export var search_seconds: float = 5.0
## Area -> deposit ID. The two patches at the start are in WorldData, because the
## trees were scattered around them. These lie where there never were any.
@export var patches: Dictionary[Rect2i, StringName] = {}
