class_name ItemCatalog
extends RefCounted
## Every item type, in display order.

## Loaded on first use. Preloading them could run before ItemDefinition has
## compiled, which leaves the resources without their script.
const PATHS: Array[String] = [
	"res://data/items/wood.tres",
	"res://data/items/stone.tres",
	"res://data/items/scrap.tres",
	"res://data/items/coal.tres",
	"res://data/items/fuel.tres",
	"res://data/items/iron_ore.tres",
	"res://data/items/iron_ingot.tres",
	"res://data/items/copper_ore.tres",
	"res://data/items/copper_ingot.tres",
	"res://data/items/steel.tres",
	"res://data/items/wire.tres",
	"res://data/items/circuit.tres",
	"res://data/items/mechanical_component.tres",
	"res://data/items/cloth.tres",
	"res://data/items/chemicals.tres",
	"res://data/items/ammo.tres",
	"res://data/items/food.tres",
	"res://data/items/meal.tres",
	"res://data/items/water.tres",
	"res://data/items/clean_water.tres",
	"res://data/items/bandage.tres",
	"res://data/items/medkit.tres",
	"res://data/items/rad_pills.tres",
	"res://data/items/detector.tres",
	"res://data/items/engine.tres",
	"res://data/items/vehicle_battery.tres",
	"res://data/items/wheels.tres",
	"res://data/items/fuel_tank.tres",
	"res://data/items/body_panel.tres",
	"res://data/items/axe_scrap.tres",
	"res://data/items/axe_iron.tres",
	"res://data/items/axe_steel.tres",
	"res://data/items/pickaxe_scrap.tres",
	"res://data/items/pickaxe_iron.tres",
	"res://data/items/pickaxe_steel.tres",
	"res://data/items/patched_coat.tres",
	"res://data/items/work_suit.tres",
	"res://data/items/radiation_suit.tres",
	"res://data/items/backpack_small.tres",
	"res://data/items/backpack_medium.tres",
	"res://data/items/backpack_large.tres",
]

static var _definitions: Array[ItemDefinition] = []
static var _by_id: Dictionary[StringName, ItemDefinition] = {}


static func get_all() -> Array[ItemDefinition]:
	if _definitions.is_empty():
		for path: String in PATHS:
			_definitions.append(load(path))
	return _definitions


## Returns null if there is no such item.
static func find(id: StringName) -> ItemDefinition:
	if _by_id.is_empty():
		for definition: ItemDefinition in get_all():
			_by_id[definition.id] = definition
	return _by_id.get(id)
