class_name GatherableData
extends RefCounted
## Every tree, rock and scrap pile on the map, and when empty ones return. Those
## of a generated world are added when something first asks for their chunk.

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


var _world_data: WorldData
## Chunks of a generated world whose gatherables are here.
var _known_chunks: Dictionary[Vector2i, bool] = {}
var _by_tile: Dictionary[Vector2i, Gatherable] = {}
## Tiles of those that new games in this world don't have.
var _missing_in_new: Dictionary[Vector2i, bool] = {}
## Tiles of the empty ones.
var _empty: Dictionary[Vector2i, bool] = {}


func _init(world_data: WorldData) -> void:
	change_world(world_data)


## Replaces everything with what a new game in that world has.
func change_world(world_data: WorldData) -> void:
	_world_data = world_data
	_known_chunks.clear()
	_by_tile.clear()
	_empty.clear()
	_missing_in_new = world_data.removed_gatherables
	_add_all(world_data.gatherables)
	for tile: Vector2i in _missing_in_new:
		set_exists(tile, false)


## Those that this game has.
func get_all() -> Array[Gatherable]:
	return get_layout().filter(func(gatherable: Gatherable) -> bool: return gatherable.exists)


## Also those that only other games have, because loading can change which exist.
## This makes the whole map, which takes a while if it is generated.
func get_layout() -> Array[Gatherable]:
	for y: int in _world_data.size.y / Grid.CHUNK_SIZE:
		for x: int in _world_data.size.x / Grid.CHUNK_SIZE:
			_add_chunk(Vector2i(x, y))
	return _by_tile.values()


## Those of get_layout() in one chunk.
func get_layout_in(chunk: Vector2i) -> Array[Gatherable]:
	var found: Array[Gatherable] = []
	for tile: Vector2i in _world_data.get_gatherables_in(chunk):
		found.append(find_in_layout(tile))
	return found


## Null if there never is one on this tile.
func get_at(tile: Vector2i) -> Gatherable:
	var gatherable: Gatherable = find_in_layout(tile)
	return gatherable if gatherable != null and gatherable.exists else null


## Like get_at(), but also those that only other games have.
func find_in_layout(tile: Vector2i) -> Gatherable:
	_add_chunk(Grid.tile_to_chunk(tile))
	return _by_tile.get(tile)


func set_exists(tile: Vector2i, exists: bool) -> void:
	var gatherable: Gatherable = _by_tile[tile]
	if gatherable.exists != exists:
		gatherable.exists = exists
		_set_state(gatherable, gatherable.definition.amount, 0)


## Whether one with items left is on a tile.
func is_blocked(tile: Vector2i) -> bool:
	var gatherable: Gatherable = find_in_layout(tile)
	return gatherable != null and not gatherable.is_empty()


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


## Both must be of the same world.
func copy_from(other: GatherableData) -> void:
	for chunk: Vector2i in other._known_chunks:
		_add_chunk(chunk)
	for chunk: Vector2i in _known_chunks:
		other._add_chunk(chunk)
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
	if _world_data.is_generated():
		# Not in the order in which chunks were first needed.
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2i(a["x"], a["y"]) < Vector2i(b["x"], b["y"]))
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
		if find_in_layout(tile) != null:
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
		var gatherable: Gatherable = find_in_layout(tile)
		if gatherable != null:
			_set_state(
				gatherable,
				mini(int(entry["remaining"]), gatherable.definition.amount),
				mini(int(entry["return_ticks"]), gatherable.get_return_duration())
			)
	return true


## Does nothing for known chunks and outside the map. Other worlds are complete
## from the beginning.
func _add_chunk(chunk: Vector2i) -> void:
	if _known_chunks.has(chunk) or not _world_data.is_generated() or not _world_data.has_chunk(chunk):
		return
	_known_chunks[chunk] = true
	_add_all(_world_data.get_gatherables_in(chunk))


## `kinds` maps tiles to an index into GatherableCatalog and a sprite variant.
func _add_all(kinds: Dictionary[Vector2i, Vector2i]) -> void:
	for tile: Vector2i in kinds:
		var gatherable := Gatherable.new()
		gatherable.tile = tile
		gatherable.definition = GatherableCatalog.get_all()[kinds[tile].x]
		gatherable.variant = kinds[tile].y
		gatherable.remaining = gatherable.definition.amount
		_by_tile[tile] = gatherable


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
