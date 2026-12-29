class_name DepositCatalog
extends RefCounted
## Every deposit type. WorldData refers to them by index.

## Loaded on first use. Preloading them could run before DepositDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/deposits/iron.tres",
	"res://data/deposits/coal.tres",
]

static var _definitions: Array[DepositDefinition] = []


static func get_all() -> Array[DepositDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions
