class_name TechnologyCatalog
extends RefCounted
## Every technology. The research screen arranges them by TechnologyDefinition.place.

## Loaded on first use. Preloading them could run before TechnologyDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/technologies/water_treatment.tres",
	"res://data/technologies/agriculture.tres",
	"res://data/technologies/forestry.tres",
	"res://data/technologies/hand_tools.tres",
	"res://data/technologies/workshop_automation.tres",
	"res://data/technologies/better_farming.tres",
	"res://data/technologies/efficient_generators.tres",
	"res://data/technologies/field_gear.tres",
	"res://data/technologies/improved_drills.tres",
	"res://data/technologies/improved_smelting.tres",
	"res://data/technologies/power_poles.tres",
	"res://data/technologies/solar.tres",
	"res://data/technologies/batteries.tres",
	"res://data/technologies/splitters.tres",
	"res://data/technologies/warehousing.tres",
	"res://data/technologies/electronics.tres",
	"res://data/technologies/metallurgy.tres",
	"res://data/technologies/autonomous_industry.tres",
	"res://data/technologies/fast_logistics.tres",
	"res://data/technologies/advanced_power.tres",
	"res://data/technologies/signaling.tres",
	"res://data/technologies/defense.tres",
	"res://data/technologies/lighting.tres",
	"res://data/technologies/repair.tres",
	"res://data/technologies/shock_defense.tres",
	"res://data/technologies/mechanics.tres",
	"res://data/technologies/autonomous_transport.tres",
	"res://data/technologies/cooking.tres",
	"res://data/technologies/chemistry.tres",
	"res://data/technologies/smart_logistics.tres",
]

static var _definitions: Array[TechnologyDefinition] = []


static func get_all() -> Array[TechnologyDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions


## Returns null if there is no such technology.
static func find(id: StringName) -> TechnologyDefinition:
	for technology: TechnologyDefinition in get_all():
		if technology.id == id:
			return technology
	return null


## The technology that unlocks something, or null if it needs none.
static func find_for_building(building_id: StringName) -> TechnologyDefinition:
	for technology: TechnologyDefinition in get_all():
		if technology.buildings.has(building_id):
			return technology
	return null


static func find_for_recipe(recipe_id: StringName) -> TechnologyDefinition:
	for technology: TechnologyDefinition in get_all():
		if technology.recipes.has(recipe_id):
			return technology
	return null


static func find_for_vehicle(vehicle_id: StringName) -> TechnologyDefinition:
	for technology: TechnologyDefinition in get_all():
		if technology.vehicles.has(vehicle_id):
			return technology
	return null


static func find_for_upgrade(upgrade_id: StringName) -> TechnologyDefinition:
	for technology: TechnologyDefinition in get_all():
		if technology.upgrades.has(upgrade_id):
			return technology
	return null
