class_name SensorState
extends RefCounted
## What the player set at one sensor. Sensors does what it says.

## For `watched`.
const NOTHING := 0

## ID of the building it looks into.
var watched: int = NOTHING
var item_id: StringName
## It switches its machines on when there are fewer than `low`, and off when there
## are more than `high`. `low` is never above `high`.
var low: int = 0
var high: int = 0
## IDs of the machines it switches.
var machines: Array[int] = []


func _init(definition: BuildingDefinition) -> void:
	low = definition.sensor_low
	high = definition.sensor_high


## Whether there is something to watch and to switch.
func is_ready() -> bool:
	return watched != NOTHING and not item_id.is_empty() and not machines.is_empty()


func copy_from(other: SensorState) -> void:
	watched = other.watched
	item_id = other.item_id
	low = other.low
	high = other.high
	machines = other.machines.duplicate()


func to_dictionary() -> Dictionary:
	return {"watched": watched, "item": String(item_id), "low": low, "high": high, "machines": machines.duplicate()}


## Whether the buildings exist is up to Sensors. Returns false if the saved values
## are invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("item") is String or not saved.get("machines") is Array:
		return false
	for key: String in ["watched", "low", "high"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0:
			return false
	watched = int(saved["watched"])
	item_id = StringName(saved["item"])
	low = int(saved["low"])
	high = int(saved["high"])
	machines.clear()
	for id: Variant in saved["machines"]:
		if not JsonValues.is_whole_number(id) or machines.has(int(id)):
			return false
		machines.append(int(id))
	return low <= high and (item_id.is_empty() or ItemCatalog.find(item_id) != null)
