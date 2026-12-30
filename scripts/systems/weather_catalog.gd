class_name WeatherCatalog
extends RefCounted
## Every kind of weather. Saves refer to them by ID.

## Loaded on first use. Preloading them could run before WeatherDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/weather/dust_storm.tres",
	"res://data/weather/cold_snap.tres",
	"res://data/weather/heatwave.tres",
	"res://data/weather/rain.tres",
]

static var _definitions: Array[WeatherDefinition] = []


static func get_all() -> Array[WeatherDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions


## Null if there is none with this ID.
static func find(id: StringName) -> WeatherDefinition:
	for definition: WeatherDefinition in get_all():
		if definition.id == id:
			return definition
	return null
