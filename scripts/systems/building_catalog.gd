class_name BuildingCatalog
extends RefCounted
## Every building type, in build bar order.

## Loaded on first use. Preloading them could run before BuildingDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/buildings/workbench.tres",
	"res://data/buildings/drill.tres",
	"res://data/buildings/smelter.tres",
	"res://data/buildings/assembler.tres",
	"res://data/buildings/woodcutter.tres",
	"res://data/buildings/research_station.tres",
	"res://data/buildings/storage.tres",
	"res://data/buildings/warehouse.tres",
	"res://data/buildings/generator.tres",
	"res://data/buildings/power_pole.tres",
	"res://data/buildings/solar_panel.tres",
	"res://data/buildings/battery.tres",
	"res://data/buildings/advanced_generator.tres",
	"res://data/buildings/conveyor.tres",
	"res://data/buildings/splitter.tres",
	"res://data/buildings/fast_conveyor.tres",
	"res://data/buildings/fast_splitter.tres",
	"res://data/buildings/campfire.tres",
	"res://data/buildings/water_collector.tres",
	"res://data/buildings/shelter.tres",
	"res://data/buildings/farm.tres",
	"res://data/buildings/water_purifier.tres",
	"res://data/buildings/beacon.tres",
	"res://data/buildings/gun_turret.tres",
	"res://data/buildings/shock_turret.tres",
	"res://data/buildings/wall.tres",
	"res://data/buildings/gate.tres",
	"res://data/buildings/floodlight.tres",
	"res://data/buildings/repair_station.tres",
]

static var _definitions: Array[BuildingDefinition] = []


static func get_all() -> Array[BuildingDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions


## Returns null if there is no such building.
static func find(id: StringName) -> BuildingDefinition:
	for definition: BuildingDefinition in get_all():
		if definition.id == id:
			return definition
	return null
