class_name RuinData
extends RefCounted
## Every ruin on the map, where it stands and how often it was searched. They
## are solid, stay forever and can't be built on.

## One was added after the start of the game.
signal added(ruin: Ruin)
## A ruin was searched, maybe not for the last time.
signal changed(ruin: Ruin)
## Everything was replaced by a saved state.
signal replaced


class Ruin:
	var definition: RuinDefinition
	## First tile (lowest X and Y).
	var tile: Vector2i
	## How many times it was searched.
	var searches: int = 0
	## Whether nothing is left in it.
	var is_searched: bool:
		get:
			return searches >= definition.searches
		set(value):
			searches = definition.searches if value else 0
	## Whether the world didn't have it at the start.
	var is_added: bool = false

	func get_footprint() -> Rect2i:
		return Rect2i(tile, definition.footprint)


## Then ruins never move, and there are several of each kind.
var _is_generated: bool = false
var _ruins: Array[Ruin] = []
var _by_tile: Dictionary[Vector2i, Ruin] = {}


func _init(world_data: WorldData) -> void:
	change_world(world_data)


## Replaces everything with what a new game in that world has.
func change_world(world_data: WorldData) -> void:
	_is_generated = world_data.is_generated()
	_ruins.clear()
	for tile: Vector2i in world_data.ruins:
		var ruin := Ruin.new()
		ruin.definition = world_data.ruins[tile]
		ruin.tile = tile
		_ruins.append(ruin)
	_index_tiles()


func get_all() -> Array[Ruin]:
	return _ruins


## Null if there is none on this tile.
func get_at(tile: Vector2i) -> Ruin:
	return _by_tile.get(tile)


## The one that was added after the start of the game, or null.
func get_added() -> Ruin:
	return _ruins.back() if not _ruins.is_empty() and _ruins.back().is_added else null


## There can be only one, on a place where nothing is.
func add(definition: RuinDefinition, tile: Vector2i) -> void:
	var ruin := Ruin.new()
	ruin.definition = definition
	ruin.tile = tile
	ruin.is_added = true
	_ruins.append(ruin)
	_index_tiles_of(ruin)
	added.emit(ruin)


func can_search(tile: Vector2i) -> bool:
	return _by_tile.has(tile) and not _by_tile[tile].is_searched


func get_searched_count() -> int:
	return _ruins.filter(func(ruin: Ruin) -> bool: return ruin.is_searched).size()


func mark_searched(ruin: Ruin) -> void:
	ruin.searches += 1
	changed.emit(ruin)


## Both must be of the same world.
func copy_from(other: RuinData) -> void:
	if get_added() != null:
		_ruins.pop_back()
	if other.get_added() != null:
		var ruin := Ruin.new()
		ruin.definition = other.get_added().definition
		ruin.is_added = true
		_ruins.append(ruin)
	for index: int in _ruins.size():
		_ruins[index].tile = other._ruins[index].tile
		_ruins[index].searches = other._ruins[index].searches
	_index_tiles()
	replaced.emit()


## In a generated world, only those that were searched, and the added one.
func to_array() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for ruin: Ruin in _ruins:
		if _is_generated and ruin.searches == 0 and not ruin.is_added:
			continue
		entries.append({
			"id": String(ruin.definition.id), "x": ruin.tile.x, "y": ruin.tile.y, "searched": ruin.is_searched
		})
		if ruin.definition.searches > 1:
			entries.back()["searches"] = ruin.searches
	return entries


## Returns false if the saved values are invalid. `later` is the ruin that can be
## added after the start.
func read(entries: Variant, world_data: WorldData, buildings: BuildingData, later: RuinDefinition) -> bool:
	if not entries is Array:
		return false
	for entry: Variant in entries:
		if not entry is Dictionary or not entry.get("id") is String or not entry.get("searched") is bool:
			return false
		if not JsonValues.is_whole_number(entry.get("x")) or not JsonValues.is_whole_number(entry.get("y")):
			return false
	var is_later := func(entry: Dictionary) -> bool: return entry["id"] == String(later.id)
	var others: Array = entries.filter(func(entry: Dictionary) -> bool: return not is_later.call(entry))
	if not (_read_searched(others, buildings) if _is_generated else _read_moved(others, world_data, buildings)):
		return false
	for entry: Dictionary in entries.filter(is_later):
		var tile := Vector2i(int(entry["x"]), int(entry["y"]))
		if get_added() != null or not world_data.has_tile(tile) or buildings.get_at(tile) != null or _by_tile.has(tile):
			return false
		add(later, tile)
		get_added().is_searched = entry["searched"]
	return true


func _read_searched(entries: Array, buildings: BuildingData) -> bool:
	for entry: Dictionary in entries:
		var ruin: Ruin = get_at(Vector2i(int(entry["x"]), int(entry["y"])))
		if ruin == null or String(ruin.definition.id) != entry["id"]:
			return false
		ruin.is_searched = entry["searched"]
		if ruin.definition.searches > 1:
			var searches: Variant = entry.get("searches")
			if not JsonValues.is_whole_number(searches) or searches < 0:
				return false
			ruin.searches = mini(int(searches), ruin.definition.searches)
	return _by_tile.keys().all(func(tile: Vector2i) -> bool: return buildings.get_at(tile) == null)


## For other worlds, where older saves can have a building in the way. Unknown
## ruins are skipped. Those that aren't in the save get a place where nothing is in the way, so that
## adding ruins never breaks saves.
func _read_moved(entries: Array, world_data: WorldData, buildings: BuildingData) -> bool:
	var saved: Dictionary[StringName, Dictionary] = {}
	for entry: Dictionary in entries:
		if saved.has(StringName(entry["id"])):
			return false
		saved[StringName(entry["id"])] = entry
	_by_tile.clear()
	var added: Array[Ruin] = []
	for ruin: Ruin in _ruins:
		if not saved.has(ruin.definition.id):
			added.append(ruin)
			continue
		var entry: Dictionary = saved[ruin.definition.id]
		ruin.tile = Vector2i(int(entry["x"]), int(entry["y"]))
		ruin.is_searched = entry["searched"]
		for tile: Vector2i in Grid.get_footprint_tiles(ruin.get_footprint()):
			if not world_data.has_tile(tile) or buildings.get_at(tile) != null or _by_tile.has(tile):
				return false
			_by_tile[tile] = ruin
	for ruin: Ruin in added:
		ruin.tile = _find_place(ruin.definition, world_data, buildings)
		_index_tiles_of(ruin)
	return true


## The nearest place with nothing on it or right beside it, so that a ruin never
## closes a path.
func _find_place(definition: RuinDefinition, world_data: WorldData, buildings: BuildingData) -> Vector2i:
	var near: Vector2i = definition.tile
	var best: Vector2i = near
	var best_distance: int = -1
	var inside := Rect2i(Vector2i.ONE, world_data.size - definition.footprint - Vector2i.ONE)
	for tile: Vector2i in Grid.get_footprint_tiles(inside):
		var distance: int = near.distance_squared_to(tile)
		if best_distance >= 0 and distance >= best_distance:
			continue
		var is_free: bool = Grid.get_footprint_tiles(Rect2i(tile, definition.footprint).grow(1)).all(
			func(covered: Vector2i) -> bool:
				if buildings.get_at(covered) != null or _by_tile.has(covered):
					return false
				return not world_data.gatherables.has(covered) and world_data.get_deposit_index(covered) < 0
		)
		if is_free:
			best = tile
			best_distance = distance
	return best


func _index_tiles() -> void:
	_by_tile.clear()
	for ruin: Ruin in _ruins:
		_index_tiles_of(ruin)


func _index_tiles_of(ruin: Ruin) -> void:
	for tile: Vector2i in Grid.get_footprint_tiles(ruin.get_footprint()):
		_by_tile[tile] = ruin
