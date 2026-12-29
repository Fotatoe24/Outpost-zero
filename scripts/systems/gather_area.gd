class_name GatherArea
extends RefCounted
## The trees, or other gatherables, around a building that empties them.

var definition: GatherableDefinition

var _gatherables: GatherableData
var _buildings: BuildingData
## Nearest first.
var _sources: Array[GatherableData.Gatherable] = []


func _init(
	gatherables: GatherableData, buildings: BuildingData, building: BuildingDefinition, footprint: Rect2i
) -> void:
	_gatherables = gatherables
	_buildings = buildings
	for candidate: GatherableDefinition in GatherableCatalog.get_all():
		if candidate.id == building.gathers:
			definition = candidate
	for tile: Vector2i in Grid.get_footprint_tiles(footprint.grow(building.gather_range)):
		var gatherable: GatherableData.Gatherable = gatherables.find_in_layout(tile)
		if gatherable != null and gatherable.definition == definition and not footprint.has_point(tile):
			_sources.append(gatherable)
	var center: Vector2 = Vector2(footprint.position) + Vector2(footprint.size) / 2.0
	var distances: Dictionary[GatherableData.Gatherable, float] = {}
	for index: int in _sources.size():
		# The index keeps the order the same every time for equal distances.
		var distance: float = center.distance_squared_to(Vector2(_sources[index].tile) + Vector2(0.5, 0.5))
		distances[_sources[index]] = distance + index * 0.0001
	_sources.sort_custom(
		func(a: GatherableData.Gatherable, b: GatherableData.Gatherable) -> bool:
			return distances[a] < distances[b]
	)


## Including empty ones, but not those that a building keeps from returning.
func get_count() -> int:
	return _get_usable().size()


func get_empty_count() -> int:
	return _get_usable().filter(func(source: GatherableData.Gatherable) -> bool: return source.is_empty()).size()


## The one to take from now: started ones first, then the nearest. Null if all
## are empty.
func find_next() -> GatherableData.Gatherable:
	var best: GatherableData.Gatherable = null
	for source: GatherableData.Gatherable in _sources:
		if not source.is_empty() and (best == null or source.remaining < best.remaining):
			best = source
	return best


## Takes one item. There must be one left.
func take() -> void:
	_gatherables.take(find_next())


## Ticks until the first empty one returns, or -1 if there is none.
func get_return_ticks() -> int:
	var ticks: int = -1
	for source: GatherableData.Gatherable in _get_usable():
		if source.is_empty() and (ticks < 0 or source.return_ticks < ticks):
			ticks = source.return_ticks
	return ticks


func _get_usable() -> Array[GatherableData.Gatherable]:
	return _sources.filter(
		func(source: GatherableData.Gatherable) -> bool: return source.exists and _buildings.get_at(source.tile) == null
	)
