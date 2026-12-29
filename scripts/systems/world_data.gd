class_name WorldData
extends RefCounted
## Terrain, deposits and gatherables for the whole map. Plain data: it knows
## nothing about scenes, visuals or which chunks are currently loaded.

enum Terrain { DIRT, CONCRETE }

## Chunks store an index into DepositCatalog plus one.
const NO_DEPOSIT := 0

## Handcrafted patches near the start: area -> index into DepositCatalog. The
## gatherables were scattered around them, so changing these would move those.
const PATCHES: Dictionary[Rect2i, int] = {
	Rect2i(54, 60, 6, 6): 0,
	Rect2i(64, 54, 6, 6): 1,
}

## Where the player starts.
const START_TILE := Vector2i(64, 64)
## Tiles without gatherables around the start and around deposits.
const START_CLEARANCE := 6
const DEPOSIT_CLEARANCE := 2
## Chance per free tile, in tenths of a percent.
const GATHERABLE_CHANCE := 43
## Picked for having plenty of everything near the start.
const LAYOUT_SEED := 68
## For types with an added chance.
const ADDED_SEED := 1008

## Tile -> index into GatherableCatalog, and sprite variant. Never changes.
var gatherables: Dictionary[Vector2i, Vector2i] = {}
## Every patch, also the far ones: area -> index into DepositCatalog.
var patches: Dictionary[Rect2i, int] = PATCHES.duplicate()

## Chunk coordinate -> one terrain ID per tile, row by row.
var _terrain: Dictionary[Vector2i, PackedByteArray] = {}
## Chunk coordinate -> one deposit number per tile, row by row.
var _deposits: Dictionary[Vector2i, PackedByteArray] = {}


func _init() -> void:
	for y: int in Grid.MAP_CHUNKS.y:
		for x: int in Grid.MAP_CHUNKS.x:
			_terrain[Vector2i(x, y)] = _create_layer(Terrain.DIRT)
			_deposits[Vector2i(x, y)] = _create_layer(NO_DEPOSIT)
	for patch: Rect2i in PATCHES:
		_add_patch(patch, PATCHES[patch])
	_scatter_gatherables()
	var settings: ExplorationSettings = load("res://data/exploration.tres")
	for patch: Rect2i in settings.patches:
		patches[patch] = DepositCatalog.find_index(settings.patches[patch])
		_add_patch(patch, patches[patch])


## The tile must be inside the map.
func get_terrain(tile: Vector2i) -> Terrain:
	return _terrain[Grid.tile_to_chunk(tile)][_get_index(tile)] as Terrain


## Index into DepositCatalog, or -1. The tile must be inside the map.
func get_deposit_index(tile: Vector2i) -> int:
	return _deposits[Grid.tile_to_chunk(tile)][_get_index(tile)] - 1


## The deposit covering a whole footprint, or null if any tile differs.
func get_deposit_under(footprint: Rect2i) -> DepositDefinition:
	var found: int = get_deposit_index(footprint.position)
	for tile: Vector2i in Grid.get_footprint_tiles(footprint):
		if get_deposit_index(tile) != found:
			return null
	return DepositCatalog.get_all()[found] if found >= 0 else null


## Position of a tile within its chunk's data.
func _get_index(tile: Vector2i) -> int:
	var local: Vector2i = tile - Grid.chunk_to_tile(Grid.tile_to_chunk(tile))
	return local.y * Grid.CHUNK_SIZE + local.x


func _create_layer(value: int) -> PackedByteArray:
	var layer := PackedByteArray()
	layer.resize(Grid.CHUNK_SIZE * Grid.CHUNK_SIZE)
	layer.fill(value)
	return layer


## Fills an area except for its four corner tiles.
func _add_patch(patch: Rect2i, deposit_index: int) -> void:
	var last: Vector2i = patch.end - Vector2i.ONE
	for tile: Vector2i in Grid.get_footprint_tiles(patch):
		var at_side: bool = tile.x == patch.position.x or tile.x == last.x
		var at_end: bool = tile.y == patch.position.y or tile.y == last.y
		if not (at_side and at_end):
			_deposits[Grid.tile_to_chunk(tile)][_get_index(tile)] = deposit_index + 1


## Same result every time. Gatherables never touch, not even at corners, so they
## can't form walls that trap the player.
func _scatter_gatherables() -> void:
	var clear_areas: Array[Rect2i] = [Rect2i(START_TILE, Vector2i.ONE).grow(START_CLEARANCE)]
	for patch: Rect2i in PATCHES:
		clear_areas.append(patch.grow(DEPOSIT_CLEARANCE))
	for tile: Vector2i in _find_free_tiles(clear_areas, GATHERABLE_CHANCE, LAYOUT_SEED * 3 + 1):
		gatherables[tile] = _choose_gatherable(tile)
	var definitions: Array[GatherableDefinition] = GatherableCatalog.get_all()
	for index: int in definitions.size():
		var chance: int = definitions[index].added_chance
		for tile: Vector2i in _find_free_tiles(clear_areas, chance, ADDED_SEED + index):
			gatherables[tile] = Vector2i(index, 0)


## Random tiles outside the clear areas, away from gatherables and each other.
func _find_free_tiles(clear_areas: Array[Rect2i], chance: int, salt: int) -> Array[Vector2i]:
	var found: Dictionary[Vector2i, bool] = {}
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, Grid.MAP_SIZE)):
		if chance == 0 or Grid.hash_tile(tile, salt) % 1000 >= chance:
			continue
		if clear_areas.any(func(area: Rect2i) -> bool: return area.has_point(tile)):
			continue
		var is_next_to_other: bool = false
		for neighbor: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, Vector2i.ONE).grow(1)):
			is_next_to_other = is_next_to_other or gatherables.has(neighbor) or found.has(neighbor)
		if not is_next_to_other:
			found[tile] = true
	return found.keys()


func _choose_gatherable(tile: Vector2i) -> Vector2i:
	var definitions: Array[GatherableDefinition] = GatherableCatalog.get_all()
	var total: int = 0
	for definition: GatherableDefinition in definitions:
		total += definition.share
	var roll: int = Grid.hash_tile(tile, LAYOUT_SEED * 3 + 2) % total
	var index: int = 0
	while roll >= definitions[index].share:
		roll -= definitions[index].share
		index += 1
	return Vector2i(index, Grid.hash_tile(tile, LAYOUT_SEED * 3 + 3) % definitions[index].sprites.size())
