class_name SettlerBot
extends WalkingBot
## Base for tests that build a factory in a world they don't know. Finds a place
## for every building, and ways for conveyors around whatever is there.

## Free tiles kept around a building, so that conveyors and the player get past.
const MARGIN := 2
const SEARCH_RADIUS := 30
const NO_SPOT := Vector2i(-1, -1)

## Where drills go. No conveyors or other buildings may take their place.
var _iron_drills: Array[Vector2i] = []
var _coal_drills: Array[Vector2i] = []
## Tile -> true, for tiles that nothing else may use.
var _reserved: Dictionary[Vector2i, bool] = {}
## Conveyors that lead into a building, by its first tile.
var _lines: Dictionary[Vector2i, Array] = {}


# --- Finding places ---


func _get_patch(deposit_id: StringName) -> Rect2i:
	var best := Rect2i()
	var best_distance: float = INF
	for patch: Rect2i in _simulation.world_data.patches:
		var distance: float = patch.get_center().distance_to(_simulation.world_data.start_tile)
		if DepositCatalog.get_all()[_simulation.world_data.patches[patch]].id == deposit_id and distance < best_distance:
			best = patch
			best_distance = distance
	return best


## As many places for drills as fit on a patch with one tile between them, so
## that conveyors get to each.
func _plan_drills(patch: Rect2i) -> Array[Vector2i]:
	var places: Array[Vector2i] = Grid.get_footprint_tiles(patch).filter(func(tile: Vector2i) -> bool:
		return _simulation.world_data.get_deposit_under(Rect2i(tile, Vector2i(2, 2))) != null)
	var best: Array[Vector2i] = []
	for first: Vector2i in places:
		var chosen: Array[Vector2i] = [first]
		for tile: Vector2i in places:
			var around: Rect2i = Rect2i(tile, Vector2i(2, 2)).grow(1)
			if not chosen.any(func(other: Vector2i) -> bool: return around.intersects(Rect2i(other, Vector2i(2, 2)))):
				chosen.append(tile)
		if chosen.size() > best.size():
			best = chosen
	for tile: Vector2i in best:
		for covered: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, Vector2i(2, 2))):
			_reserved[covered] = true
	return best


func _is_empty(tile: Vector2i) -> bool:
	if not _simulation.world_data.has_tile(tile) or _reserved.has(tile):
		return false
	if _simulation.buildings.get_at(tile) != null or _simulation.ruins.get_at(tile) != null:
		return false
	return _simulation.gatherables.get_at(tile) == null


## The nearest place for a building with nothing on it or right beside it.
## `is_fitting` gets its footprint, and `has_way` too, for what takes longer.
func _find_spot(id: StringName, near: Vector2i, is_fitting: Callable = Callable(), has_way: Callable = Callable()) -> Vector2i:
	var spot: Vector2i = _search_spot(id, near, is_fitting, has_way)
	_expect(spot != NO_SPOT, "there is a place for %s near %s" % [id, near])
	return spot


func _search_spot(id: StringName, near: Vector2i, is_fitting: Callable, has_way: Callable = Callable()) -> Vector2i:
	var footprint: Vector2i = BuildingCatalog.find(id).footprint
	var tiles: Array[Vector2i] = Grid.get_footprint_tiles(Rect2i(near, Vector2i.ONE).grow(SEARCH_RADIUS))
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(near) < b.distance_squared_to(near))
	for margin: int in [MARGIN, 1]:
		for tile: Vector2i in tiles:
			var area := Rect2i(tile, footprint)
			if is_fitting.is_valid() and not is_fitting.call(area):
				continue
			if Grid.get_footprint_tiles(area).any(func(covered: Vector2i) -> bool:
				return not _simulation.world_data.has_tile(covered) or _simulation.world_data.get_deposit_index(covered) >= 0):
				continue
			if Grid.get_footprint_tiles(area.grow(margin)).all(_is_empty) and (not has_way.is_valid() or has_way.call(area)):
				return tile
	return NO_SPOT


## Whether a running generator with this footprint would reach another area.
func _reaches(generator: Vector2i, area: Rect2i) -> bool:
	return Rect2i(generator, Vector2i.ONE).grow(BuildingCatalog.find(&"generator").power_range).intersects(area)


func _are_generators_joined(a: Vector2i, b: Vector2i) -> bool:
	var definition: BuildingDefinition = BuildingCatalog.find(&"generator")
	return PowerSolver.are_joined(definition, Rect2i(a, Vector2i.ONE), definition, Rect2i(b, Vector2i.ONE))


# --- Conveyors ---


## Lays conveyors from one building into another, or into a line that already
## leads there.
func _connect_buildings(from: Vector2i, to: Vector2i) -> void:
	var route: Array[Vector2i] = _find_route(_get_area(from), _get_area(to))
	_expect(not route.is_empty(), "a way for conveyors from %s to %s" % [from, to])
	if route.is_empty():
		return
	await _lay(route)
	if not _lines.has(to):
		_lines[to] = []
	_lines[to].append_array(route.slice(0, -1))


## The shortest way, or none. The last tile is part of what it leads into.
## Neither has to be built already.
func _find_route(source: Rect2i, target: Rect2i) -> Array[Vector2i]:
	var line: Array = _lines.get(target.position, [])
	var limits: Rect2i = source.merge(target).grow(SEARCH_RADIUS / 2)
	var can_use := func(tile: Vector2i) -> bool:
		return limits.has_point(tile) and not source.has_point(tile) and not target.has_point(tile) and _can_lay(tile)
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var queue: Array[Vector2i] = []
	for tile: Vector2i in Grid.get_footprint_tiles(source):
		for step: Vector2i in Grid.DIRECTIONS:
			if can_use.call(tile + step) and not came_from.has(tile + step):
				came_from[tile + step] = tile
				queue.append(tile + step)
	for tile: Vector2i in queue:
		for step: Vector2i in Grid.DIRECTIONS:
			var next: Vector2i = tile + step
			var behind: PlacedBuilding = _simulation.buildings.get_at(tile - step)
			var is_first: bool = source.has_point(came_from[tile])
			# It must lead away from its own building, and never from another one,
			# which would load it, too.
			var is_away: bool = source.has_point(tile - step)
			if is_away != is_first or (behind != null and not is_away and not behind.definition.is_belt()):
				continue
			var there: PlacedBuilding = _simulation.buildings.get_at(next)
			var is_end: bool = target.has_point(next)
			if there != null and line.has(next):
				is_end = next + Grid.DIRECTIONS[there.rotation] != tile
			if is_end:
				var route: Array[Vector2i] = [tile, next]
				while not source.has_point(came_from[route[0]]):
					route.push_front(came_from[route[0]])
				return route
			if not came_from.has(next) and can_use.call(next):
				came_from[next] = tile
				queue.append(next)
	return []


func _get_area(tile: Vector2i) -> Rect2i:
	return _simulation.buildings.get_at(tile).get_footprint()


## Not where a conveyor of another line would lead into it.
func _can_lay(tile: Vector2i) -> bool:
	if not _is_empty(tile):
		return false
	for step: Vector2i in Grid.DIRECTIONS:
		var beside: PlacedBuilding = _simulation.buildings.get_at(tile + step)
		if beside != null and beside.definition.is_belt() and beside.tile + Grid.DIRECTIONS[beside.rotation] == tile:
			return false
	return true


# --- Playing ---


## Only from tiles without a building, and again until there is enough.
func _mine(item_id: StringName, amount: int) -> void:
	while _simulation.player_inventory.get_count(item_id) < amount and _is_in_time():
		await _look_after_player()
		await _walk_path(_find_path(func(tile: Vector2i) -> bool:
			var deposit: DepositDefinition = _simulation.world_data.get_deposit_under(Rect2i(tile, Vector2i.ONE))
			return deposit != null and deposit.item_id == item_id and _simulation.buildings.get_at(tile) == null
		))
		await _hold_gather(item_id, amount)


func _search_ruin(tile: Vector2i) -> void:
	await _look_after_player()
	var ruin: RuinData.Ruin = _simulation.ruins.get_at(tile)
	await _walk_path(_find_path(func(from: Vector2i) -> bool:
		return Grid.get_distance(Vector2(from) + Vector2(0.5, 0.5), ruin.get_footprint()) < 0.8))
	_set_key(KEY_E, true)
	await _wait_until(func() -> bool: return ruin.is_searched)
	_set_key(KEY_E, false)
	_expect(ruin.is_searched, "searched the %s" % ruin.definition.display_name)


func _sleep_until_morning() -> void:
	await _approach(SHELTER)
	_set_key(KEY_E, true)
	await _wait_until(func() -> bool: return not _simulation.clock.is_night())
	_set_key(KEY_E, false)
	await _wait(2)
