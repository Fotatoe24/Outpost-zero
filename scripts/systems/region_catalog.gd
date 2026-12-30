class_name RegionCatalog
extends RefCounted
## Every region. WorldData refers to them by index. The first one is at the start.

## Loaded on first use. Preloading them could run before RegionDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/regions/dirt.tres",
	"res://data/regions/forest.tres",
	"res://data/regions/ash.tres",
]

static var _definitions: Array[RegionDefinition] = []


static func get_all() -> Array[RegionDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions


## Index of the region with an ID, or -1.
static func find_index(id: StringName) -> int:
	return get_all().find_custom(func(region: RegionDefinition) -> bool: return region.id == id)
