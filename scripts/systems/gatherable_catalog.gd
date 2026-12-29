class_name GatherableCatalog
extends RefCounted
## Every gatherable type. WorldData refers to them by index.

## Loaded on first use. Preloading them could run before GatherableDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/resources/tree.tres",
	"res://data/resources/rock.tres",
	"res://data/resources/scrap_pile.tres",
	"res://data/resources/berry_bush.tres",
]

static var _definitions: Array[GatherableDefinition] = []


static func get_all() -> Array[GatherableDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions
