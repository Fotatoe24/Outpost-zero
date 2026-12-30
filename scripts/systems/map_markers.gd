class_name MapMarkers
extends RefCounted
## The places the player marked on the map, and where the player last died.


class Marker:
	var tile: Vector2i
	var name: String
	var is_death: bool = false


## In the order they were added.
var _markers: Array[Marker] = []


func get_all() -> Array[Marker]:
	return _markers


## How many the player placed.
func get_count() -> int:
	return _markers.filter(func(marker: Marker) -> bool: return not marker.is_death).size()


func add(tile: Vector2i, name: String) -> Marker:
	var marker := Marker.new()
	marker.tile = tile
	marker.name = name
	_markers.append(marker)
	return marker


func remove(marker: Marker) -> void:
	_markers.erase(marker)


## Replaces the one of the death before.
func mark_death(tile: Vector2i, name: String) -> void:
	_markers = _markers.filter(func(marker: Marker) -> bool: return not marker.is_death)
	add(tile, name).is_death = true


func copy_from(other: MapMarkers) -> void:
	_markers = other._markers.duplicate()


func to_array() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for marker: Marker in _markers:
		entries.append({"x": marker.tile.x, "y": marker.tile.y, "name": marker.name, "death": marker.is_death})
	return entries


## Returns false if the saved markers are invalid.
func read(saved: Variant, world_data: WorldData) -> bool:
	if not saved is Array:
		return false
	_markers.clear()
	for entry: Variant in saved:
		if not entry is Dictionary or not JsonValues.is_whole_number(entry.get("x")) or not JsonValues.is_whole_number(entry.get("y")):
			return false
		if not entry.get("name") is String or not entry.get("death") is bool:
			return false
		var tile := Vector2i(int(entry["x"]), int(entry["y"]))
		if not world_data.has_tile(tile):
			return false
		add(tile, entry["name"]).is_death = entry["death"]
	return true
