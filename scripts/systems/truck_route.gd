class_name TruckRoute
extends RefCounted
## Where an automatic truck drives, and how far it is. AutoTrucks moves it.

const NOWHERE := 0

## IDs of the docks where it is loaded and unloaded.
var from: int = NOWHERE
var to: int = NOWHERE
## The dock it stands on, and the one it stays at or drives to.
var at: int = NOWHERE
var goal: int = NOWHERE
## Ticks since a dock last moved an item, or since something is in the way.
var wait_ticks: int = 0
## One of the names in AutoTrucks.
var status: StringName
## The problem the player was told about.
var announced: StringName

## None of this is saved, because it can be found again. Corners of tiles, because
## it is two tiles wide.
var path: Array[Vector2i] = []
var has_path: bool = false
var search: RouteSearch
var retry_ticks: int = 0
## Whether it keeps away from moving vehicles, too, because one was in the way.
var avoids_all: bool = false


func lose_path() -> void:
	path.clear()
	has_path = false
	search = null


func forget(id: int) -> void:
	if from == id:
		from = NOWHERE
	if to == id:
		to = NOWHERE
	if at == id:
		at = NOWHERE
	if goal == id:
		goal = NOWHERE
		lose_path()


func to_dictionary() -> Dictionary:
	return {"from": from, "to": to, "at": at, "goal": goal, "wait": wait_ticks}


## Whether the docks exist is up to AutoTrucks. Null if the saved value is invalid.
static func read(saved: Variant) -> TruckRoute:
	if not saved is Dictionary:
		return null
	for key: String in ["from", "to", "at", "goal", "wait"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0:
			return null
	var route := TruckRoute.new()
	route.from = int(saved["from"])
	route.to = int(saved["to"])
	route.at = int(saved["at"])
	route.goal = int(saved["goal"])
	route.wait_ticks = int(saved["wait"])
	return route
