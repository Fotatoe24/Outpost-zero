class_name RuinCatalog
extends RefCounted
## Every ruin. Saves refer to them by ID.

## Loaded on first use. Preloading them could run before RuinDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/ruins/old_workshop.tres",
	"res://data/ruins/supply_truck.tres",
	"res://data/ruins/collapsed_factory.tres",
	"res://data/ruins/stranded_truck.tres",
	"res://data/ruins/old_power_station.tres",
	"res://data/ruins/radio_tower.tres",
	"res://data/ruins/survey_tower.tres",
	"res://data/ruins/weather_tower.tres",
]

static var _definitions: Array[RuinDefinition] = []


static func get_all() -> Array[RuinDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions
