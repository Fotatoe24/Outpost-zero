class_name PropCatalog
extends RefCounted
## Every kind of prop. Generated worlds refer to them by index and choose them in
## this order, so changing it needs a new WorldData.generator.

const IDS: Array[StringName] = [
	&"street_lamp", &"sign", &"billboard", &"bus_stop", &"car_wreck", &"red_car_wreck", &"barrier", &"traffic_cone",
	&"pylon", &"wire_fence", &"wooden_fence", &"container", &"pipes", &"crates", &"barrel", &"toxic_barrels",
	&"dumpster", &"tires", &"junction_box", &"water_tower",
	&"radiation_sign", &"old_pump",
]

## Loaded on first use. Preloading them could run before PropDefinition has
## compiled, which leaves the resources without their script.
static var _definitions: Array[PropDefinition] = []


static func get_all() -> Array[PropDefinition]:
	if _definitions.is_empty():
		for id: StringName in IDS:
			_definitions.append(load("res://data/props/%s.tres" % id))
	return _definitions


## The kind that WorldData.props refers to.
static func find_index(id: StringName) -> int:
	return IDS.find(id)
