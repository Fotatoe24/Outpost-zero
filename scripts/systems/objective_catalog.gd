class_name ObjectiveCatalog
extends RefCounted
## Every objective, in order. Saves refer to them by ID, so the order can change.

## Loaded on first use. Preloading them could run before ObjectiveDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/objectives/gather_wood.tres",
	"res://data/objectives/build_workbench.tres",
	"res://data/objectives/build_campfire.tres",
	"res://data/objectives/build_water_collector.tres",
	"res://data/objectives/gather_stone_and_scrap.tres",
	"res://data/objectives/make_tool.tres",
	"res://data/objectives/build_generator_and_smelter.tres",
	"res://data/objectives/fuel_generator.tres",
	"res://data/objectives/smelt_ingots.tres",
	"res://data/objectives/craft_components.tres",
	"res://data/objectives/build_iron_drill.tres",
	"res://data/objectives/build_shelter.tres",
	"res://data/objectives/survive_night.tres",
	"res://data/objectives/convey_ore.tres",
	"res://data/objectives/convey_ingots.tres",
	"res://data/objectives/build_research_station.tres",
	"res://data/objectives/research_technology.tres",
	"res://data/objectives/repair_tool.tres",
	"res://data/objectives/convey_coal.tres",
	"res://data/objectives/ingots_per_minute.tres",
	"res://data/objectives/build_farm.tres",
	"res://data/objectives/build_water_purifier.tres",
	"res://data/objectives/convey_food.tres",
	"res://data/objectives/convey_clean_water.tres",
	"res://data/objectives/welcome_worker.tres",
	"res://data/objectives/build_woodcutter.tres",
	"res://data/objectives/upgrade_workbench.tres",
	"res://data/objectives/convey_fuel.tres",
	"res://data/objectives/hands_free_day.tres",
	"res://data/objectives/find_ruin.tres",
	"res://data/objectives/build_rich_drill.tres",
	"res://data/objectives/give_jobs.tres",
	"res://data/objectives/make_steel.tres",
	"res://data/objectives/make_circuits.tres",
	"res://data/objectives/make_detector.tres",
	"res://data/objectives/search_hospital.tres",
	"res://data/objectives/repair_pump.tres",
	"res://data/objectives/repair_vehicle.tres",
	"res://data/objectives/drive_vehicle.tres",
	"res://data/objectives/cook_meal.tres",
	"res://data/objectives/use_sensor.tres",
	"res://data/objectives/research_everything.tres",
	"res://data/objectives/call_for_help.tres",
]

static var _definitions: Array[ObjectiveDefinition] = []


static func get_all() -> Array[ObjectiveDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions
