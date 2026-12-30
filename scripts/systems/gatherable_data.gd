class_name GatherableData
extends RefCounted
## Every tree, rock and scrap pile on the map, and when empty ones return.

signal changed(gatherable: Gatherable)


class Gatherable:
	var tile: Vector2i
	var definition: GatherableDefinition
	## Index into GatherableDefinition.sprites.
	var variant: int
	## Items left. Empty ones don't block anything.
	var remaining: int
	## Ticks until an empty one is full again.
	var return_ticks: int = 0
	## False if this game doesn't have it. It never returns then.
	var exists: bool = true


	func is_empty() -> bool:
		return remaining == 0


	func get_return_duration() -> int:
		return maxi(1, roundi(definition.return_seconds * Simulation.TICKS_PER_SECOND))


var _by_tile: Dictionary[Vector2i, Gatherable] = {}
## Tiles of those that new games in this world don't have.
var _missing_in_new: Dictionary[Vector2i, bool] = {}
## Tiles of the empty ones.
var _empty: Dictionary[Vector2i, bool] = {}


func _init(world_data: WorldData) -> void:
	change_world(world_data)


## Replaces everything with what a new game in that world has.
func change_world(world_data: WorldData) -> void:
	_by_tile.clear()
	_empty.clear()
	_missing_in_new = world_data.removed_gatherables
	for tile: Vector2i in world_data.gatherables:
		var kind: Vector2i = world_data.gatherables[tile]
		var gatherable := Gatherable.new()
		gatherable.tile = tile
		gatherable.definition = GatherableCatalog.get_all()[kind.x]
		gatherable.variant = kind.y
		gatherable.remaining = gatherable.definition.amount
		_by_tile[tile] = gatherable
	for tile: Vector2i in _missing_in_new:
		set_exists(tile, false)


## Those that this game has.
func get_all() -> Array[Gatherable]:
	return get_layout().filter(func(gatherable: Gatherable) -> bool: return gatherable.exists)


## Also those that only other games have, because loading can change which exist.
func get_layout() -> Array[Gatherable]:
	return _by_tile.values()


## Null if there never is one on this tile.
func get_at(tile: Vector2i) -> Gatherable:
	return _by_tile[tile] if _by_tile.has(tile) and _by_tile[tile].exists else null


## Like get_at(), but also those that only other games have.
func find_in_layout(tile: Vector2i) -> Gatherable:
	return _by_tile.get(tile)


func set_exists(tile: Vector2i, exists: bool) -> void:
	var gatherable: Gatherable = _by_tile[tile]
	if gatherable.exists != exists:
		gatherable.exists = exists
		_set_state(gatherable, gatherable.definition.amount, 0)


## Whether one with items left is on a tile.
func is_blocked(tile: Vector2i) -> bool:
	return _by_tile.has(tile) and not _by_tile[tile].is_empty()


## Takes one item from one that isn't empty.
func take(gatherable: Gatherable) -> void:
	_set_state(gatherable, gatherable.remaining - 1, gatherable.get_return_duration())


## Empties whatever is on a tile, for buildings placed over it.
func clear(tile: Vector2i) -> void:
	if is_blocked(tile):
		_set_state(_by_tile[tile], 0, _by_tile[tile].get_return_duration())


## Empty ones wait for the player to leave their tile. Under a building, the
## wait starts over, so nothing returns right after the building is removed.
func tick(buildings: BuildingData, is_player_on: Callable) -> void:
	for tile: Vector2i in _empty.keys():
		var gatherable: Gatherable = _by_tile[tile]
		if buildings.get_at(tile) != null:
			gatherable.return_ticks = gatherable.get_return_duration()
			continue
		gatherable.return_ticks = maxi(gatherable.return_ticks - 1, 0)
		if gatherable.return_ticks == 0 and not is_player_on.call(tile):
			_set_state(gatherable, gatherable.definition.amount, 0)


func copy_from(other: GatherableData) -> void:
	for tile: Vector2i in _by_tile:
		var source: Gatherable = other._by_tile[tile]
		_by_tile[tile].exists = source.exists
		_set_state(_by_tile[tile], source.remaining, source.return_ticks)


## Only those that aren't full, since the layout is always the same.
func to_array() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for gatherable: Gatherable in _by_tile.values():
		if gatherable.exists and gatherable.remaining < gatherable.definition.amount:
			entries.append({
				"x": gatherable.tile.x,
				"y": gatherable.tile.y,
				"remaining": gatherable.remaining,
				"return_ticks": gatherable.return_ticks,
			})
	return entries


## Tiles of those that this game has and new ones don't, or the other way round.
func get_changed() -> Array[Array]:
	var tiles: Array[Array] = []
	for gatherable: Gatherable in _by_tile.values():
		if gatherable.exists == _missing_in_new.has(gatherable.tile):
			tiles.append([gatherable.tile.x, gatherable.tile.y])
	return tiles


## Read this before the others. Returns false if the saved values are invalid.
func read_changed(saved: Variant) -> bool:
	for tile: Vector2i in _by_tile:
		set_exists(tile, not _missing_in_new.has(tile))
	return _read_tiles(saved, func(tile: Vector2i) -> void: set_exists(tile, _missing_in_new.has(tile)))


## Instead of read_changed(), for saves from before version 17, which list all
## that don't exist. Null means that all do.
func read_missing(saved: Variant) -> bool:
	for tile: Vector2i in _by_tile:
		set_exists(tile, true)
	return saved == null or _read_tiles(saved, set_exists.bind(false))


## Calls `apply` with each saved tile that has one in the layout.
func _read_tiles(saved: Variant, apply: Callable) -> bool:
	if not saved is Array:
		return false
	for place: Variant in saved:
		if not place is Array or place.size() != 2:
			return false
		if not JsonValues.is_whole_number(place[0]) or not JsonValues.is_whole_number(place[1]):
			return false
		var tile := Vector2i(int(place[0]), int(place[1]))
		if _by_tile.has(tile):
			apply.call(tile)
	return true


## Returns false if the saved values are invalid. Tiles that no longer have one
## are skipped and amounts are limited, so changing either never breaks saves.
func read(entries: Variant) -> bool:
	if not entries is Array:
		return false
	var seen: Dictionary[Vector2i, bool] = {}
	for entry: Variant in entries:
		if not entry is Dictionary:
			return false
		for key: String in ["x", "y", "remaining", "return_ticks"]:
			if not JsonValues.is_whole_number(entry.get(key)):
				return false
		var tile := Vector2i(int(entry["x"]), int(entry["y"]))
		if seen.has(tile) or entry["remaining"] < 0 or entry["return_ticks"] < 0:
			return false
		seen[tile] = true
		if _by_tile.has(tile):
			var gatherable: Gatherable = _by_tile[tile]
			_set_state(
				gatherable,
				mini(int(entry["remaining"]), gatherable.definition.amount),
				mini(int(entry["return_ticks"]), gatherable.get_return_duration())
			)
	return true


func _set_state(gatherable: Gatherable, remaining: int, return_ticks: int) -> void:
	if not gatherable.exists:
		remaining = 0
	gatherable.remaining = remaining
	gatherable.return_ticks = return_ticks if remaining == 0 else 0
	if remaining == 0 and gatherable.exists:
		_empty[gatherable.tile] = true
	else:
		_empty.erase(gatherable.tile)
	changed.emit(gatherable)
