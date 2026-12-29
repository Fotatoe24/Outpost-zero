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
