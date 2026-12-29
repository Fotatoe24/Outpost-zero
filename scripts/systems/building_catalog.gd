class_name BuildingCatalog
extends RefCounted
## Every building type, in build bar order.

const DEFINITIONS: Array[BuildingDefinition] = [
	preload("res://data/buildings/drill.tres"),
	preload("res://data/buildings/smelter.tres"),
	preload("res://data/buildings/storage.tres"),
	preload("res://data/buildings/generator.tres"),
	preload("res://data/buildings/conveyor.tres"),
]


## Returns null if there is no such building.
static func find(id: StringName) -> BuildingDefinition:
	for definition: BuildingDefinition in DEFINITIONS:
		if definition.id == id:
			return definition
	return null
