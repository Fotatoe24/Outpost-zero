class_name SoundCatalog
extends RefCounted
## Every sound in data/sounds.

## Loaded on first use. Preloading them could run before SoundDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/sounds/build_place.tres",
	"res://data/sounds/build_remove.tres",
	"res://data/sounds/gather.tres",
	"res://data/sounds/eat_drink.tres",
	"res://data/sounds/error.tres",
	"res://data/sounds/warning.tres",
	"res://data/sounds/death.tres",
	"res://data/sounds/objective_done.tres",
	"res://data/sounds/research_done.tres",
	"res://data/sounds/ui_click.tres",
]

static var _definitions: Array[SoundDefinition] = []


static func get_all() -> Array[SoundDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions


static func find(id: StringName) -> SoundDefinition:
	for definition: SoundDefinition in get_all():
		if definition.id == id:
			return definition
	return null
