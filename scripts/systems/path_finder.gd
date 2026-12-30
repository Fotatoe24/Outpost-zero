class_name PathFinder
extends RefCounted
## Finds ways around everything solid, for workers. Doesn't need loaded chunks.

const STRAIGHT := 10
const DIAGONAL := 14
## Tiles looked at around a building to find out whether it is walled in.
const ENCLOSED_TILES := 150

var _buildings: BuildingData
var _gatherables: GatherableData
var _ruins: RuinData
var _props: PropData
## Only while looking for the way of an enemy: tiles it avoids.
var _avoided: Dictionary[Vector2i, bool] = {}
var _is_for_enemy: bool = false


func _init(buildings: BuildingData, gatherables: GatherableData, ruins: RuinData, props: PropData) -> void:
	_buildings = buildings
	_gatherables = gatherables
	_ruins = ruins
	_props = props


## Whether something solid is on a tile. Gates open for people.
func is_solid(tile: Vector2i) -> bool:
	var building: PlacedBuilding = _buildings.get_at(tile)
	if _gatherables.is_blocked(tile) or _ruins.get_at(tile) != null or _props.get_at(tile) != null:
		return true
	return building != null and building.definition.solid and not building.definition.is_gate


## Whether people are faster on a tile. Roads don't help below buildings.
func is_on_road(tile: Vector2i) -> bool:
	return _buildings.world_data.has_road(tile) and _buildings.get_at(tile) == null


## Whether someone can stand there.
func is_free(tile: Vector2i) -> bool:
	return _buildings.world_data.has_tile(tile) and not is_solid(tile)


## Whether an enemy can't walk there. It climbs over broken buildings.
func is_closed(tile: Vector2i) -> bool:
	var building: PlacedBuilding = _buildings.get_at(tile)
	if building != null:
		return building.definition.solid and not building.is_broken()
	return not is_free(tile)


## Whether no vehicle can drive there. Gates open, and loading docks are flat.
func is_closed_to_vehicles(tile: Vector2i) -> bool:
	var building: PlacedBuilding = _buildings.get_at(tile)
	return not is_free(tile) or (building != null and not building.definition.is_gate and not building.definition.is_dock())


## Like find(), but for enemies, who also avoid some tiles.
func find_for_enemy(
	from: Vector2i, goal: Rect2i, most_tiles: int, path: Array[Vector2i], avoided: Dictionary[Vector2i, bool]
) -> bool:
	_is_for_enemy = true
	_avoided = avoided
	var has_found: bool = find(from, goal, most_tiles, path)
	_is_for_enemy = false
	_avoided = {}
	return has_found


## The tile nearest to a grid position that has nothing solid on it.
func find_free_tile(near: Vector2) -> Vector2i:
	var map := Rect2i(Vector2i.ZERO, _buildings.world_data.size)
	var center := Vector2i(near.floor())
	var best: Vector2i = center
	var best_distance: float = INF
	# Larger and larger squares, because nearly always the first one is enough.
	# All tiles outside one are at least its radius away.
	var radius: int = 4
	while best_distance > radius * radius and radius < 2 * maxi(map.size.x, map.size.y):
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(center, Vector2i.ONE).grow(radius).intersection(map)):
			var distance: float = near.distance_squared_to(Vector2(tile) + Vector2(0.5, 0.5))
			if distance < best_distance and not is_solid(tile):
				best = tile
				best_distance = distance
		radius *= 2
	return best


## Adds the tiles from beside `from` to one that touches a side of `goal` to
## `path`, without cutting corners. Returns false if there is no way, or none was
## found among `most_tiles`.
func find(from: Vector2i, goal: Rect2i, most_tiles: int, path: Array[Vector2i]) -> bool:
	if _get_estimate(from, goal) == 0:
		return true
	if _is_enclosed(goal, from):
		return false
	# A*, with the open tiles sorted by how long the way through them is at least.
	var open: Dictionary[int, Array] = {}
	var costs: Dictionary[Vector2i, int] = {from: 0}
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var closed: Dictionary[Vector2i, bool] = {}
	var length: int = _get_estimate(from, goal)
	open[length] = [from]
	while not open.is_empty() and closed.size() < most_tiles:
		while not open.has(length):
			length += 1
		var tile: Vector2i = open[length].pop_back()
		if open[length].is_empty():
			open.erase(length)
		if closed.has(tile):
			continue
		closed[tile] = true
		if _get_estimate(tile, goal) == 0:
			while tile != from:
				path.append(tile)
				tile = came_from[tile]
			path.reverse()
			return true
		for step: Vector2i in _get_steps(tile):
			var next: Vector2i = tile + step
			var cost: int = costs[tile] + (STRAIGHT if step.x == 0 or step.y == 0 else DIAGONAL)
			if not closed.has(next) and cost < costs.get(next, cost + 1):
				costs[next] = cost
				came_from[next] = tile
				var whole: int = cost + _get_estimate(next, goal)
				if not open.has(whole):
					open[whole] = []
				open[whole].append(next)
	return false


## Tiles between two footprints. Diagonals count like straight lines.
static func get_gap(a: Rect2i, b: Rect2i) -> int:
	return maxi(maxi(_get_gap_1d(a.position.x, a.end.x, b.position.x, b.end.x), _get_gap_1d(a.position.y, a.end.y, b.position.y, b.end.y)), 0)


## Whether a tile touches a side of a footprint.
static func is_beside(tile: Vector2i, footprint: Rect2i) -> bool:
	return _get_estimate(tile, footprint) == 0


## Directions to go from a tile. The solid tiles around it are only looked up
## once.
func _get_steps(tile: Vector2i) -> Array[Vector2i]:
	var steps: Array[Vector2i] = []
	for direction: Vector2i in Grid.DIRECTIONS:
		if _is_open(tile + direction):
			steps.append(direction)
	for x: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		for y: Vector2i in [Vector2i.UP, Vector2i.DOWN]:
			if steps.has(x) and steps.has(y) and _is_open(tile + x + y):
				steps.append(x + y)
	return steps


## Whether only a few tiles can be reached from a building, and `from` isn't one
## of them. Otherwise the whole land around `from` would be searched.
func _is_enclosed(goal: Rect2i, from: Vector2i) -> bool:
	var seen: Dictionary[Vector2i, bool] = {}
	var waiting: Array[Vector2i] = []
	for tile: Vector2i in Grid.get_footprint_tiles(goal.grow(1)):
		if _get_estimate(tile, goal) == 0 and _is_open(tile):
			seen[tile] = true
			waiting.append(tile)
	var index: int = 0
	while index < waiting.size():
		if index >= ENCLOSED_TILES:
			return false
		for direction: Vector2i in Grid.DIRECTIONS:
			var next: Vector2i = waiting[index] + direction
			if next == from:
				return false
			if not seen.has(next) and _is_open(next):
				seen[next] = true
				waiting.append(next)
		index += 1
	return true


## The least it can cost to get beside a footprint. 0 if already there.
static func _get_estimate(tile: Vector2i, goal: Rect2i) -> int:
	var x: int = maxi(maxi(goal.position.x - tile.x, tile.x - goal.end.x + 1), 0)
	var y: int = maxi(maxi(goal.position.y - tile.y, tile.y - goal.end.y + 1), 0)
	# Inside, which is only possible before leaving a building.
	if x == 0 and y == 0:
		return STRAIGHT
	return STRAIGHT * absi(x - y) + DIAGONAL * mini(x, y) - STRAIGHT


func _is_open(tile: Vector2i) -> bool:
	return not is_closed(tile) and not _avoided.has(tile) if _is_for_enemy else is_free(tile)


static func _get_gap_1d(a_start: int, a_end: int, b_start: int, b_end: int) -> int:
	return maxi(b_start - a_end, a_start - b_end)
