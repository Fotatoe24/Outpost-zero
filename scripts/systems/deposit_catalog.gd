class_name DepositCatalog
extends RefCounted
## Every deposit type. WorldData refers to them by index, so only add at the end.

## Loaded on first use. Preloading them could run before DepositDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/deposits/iron.tres",
	"res://data/deposits/coal.tres",
	"res://data/deposits/rich_iron.tres",
	"res://data/deposits/rich_coal.tres",
	"res://data/deposits/copper.tres",
]

static var _definitions: Array[DepositDefinition] = []


static func get_all() -> Array[DepositDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions


## Index of the deposit with an ID, or -1.
static func find_index(id: StringName) -> int:
	return get_all().find_custom(func(deposit: DepositDefinition) -> bool: return deposit.id == id)
