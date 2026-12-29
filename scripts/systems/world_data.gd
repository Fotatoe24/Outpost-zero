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

## Salts of 3000 and up are for what regions add.
const REGION_SEED := 3000

## Tile -> index into GatherableCatalog, and sprite variant. Never changes.
var gatherables: Dictionary[Vector2i, Vector2i] = {}
## Those that regions added in version 14 of the save format, and those that
## new games don't have. Older saves are the other way round where they can be.
var added_gatherables: Dictionary[Vector2i, bool] = {}
var removed_gatherables: Dictionary[Vector2i, bool] = {}
## Every patch, also the far ones: area -> index into DepositCatalog.
var patches: Dictionary[Rect2i, int] = PATCHES.duplicate()

## Chunk coordinate -> one terrain ID per tile, row by row.
var _terrain: Dictionary[Vector2i, PackedByteArray] = {}
## One index into RegionCatalog per tile, row by row.
var _regions := PackedByteArray()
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
	_create_regions(settings)
	_adapt_gatherables()
	for patch: Rect2i in settings.later_patches:
		patches[patch] = DepositCatalog.find_index(settings.later_patches[patch])
		_add_patch(patch, patches[patch])
		for tile: Vector2i in Grid.get_footprint_tiles(patch.grow(1)):
			if added_gatherables.erase(tile):
				gatherables.erase(tile)


## The tile must be inside the map.
func get_terrain(tile: Vector2i) -> Terrain:
	return _terrain[Grid.tile_to_chunk(tile)][_get_index(tile)] as Terrain


## The tile must be inside the map.
func get_region(tile: Vector2i) -> RegionDefinition:
	return RegionCatalog.get_all()[_regions[tile.y * Grid.MAP_SIZE.x + tile.x]]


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


## Regions lie at both ends of the map's vertical axis on screen, which is where
## both X and Y are low or high. Waves of different lengths make the edges uneven.
func _create_regions(settings: ExplorationSettings) -> void:
	_regions.resize(Grid.MAP_SIZE.x * Grid.MAP_SIZE.y)
	var definitions: Array[RegionDefinition] = RegionCatalog.get_all()
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, Grid.MAP_SIZE)):
		var offset: Vector2i = tile - START_TILE
		var down: float = (offset.x + offset.y) / sqrt(2.0)
		var across: float = (offset.x - offset.y) / sqrt(2.0)
		var side: int = signi(offset.x + offset.y)
		var waves: float = sin(across * 0.11 + side) * 0.6 + sin(across * 0.29 + side * 2) * 0.3
		var jitter: float = (Grid.hash_tile(tile, REGION_SEED) % 100) / 100.0 - 0.5
		var edge: float = settings.region_distance + settings.region_roughness * waves + jitter * 2.0
		for index: int in definitions.size():
			if definitions[index].side == (side if absf(down) > edge else 0):
				_regions[tile.y * Grid.MAP_SIZE.x + tile.x] = index


## Gives each region its own plants. What was there before stays on its tile.
func _adapt_gatherables() -> void:
	var definitions: Array[GatherableDefinition] = GatherableCatalog.get_all()
	for tile: Vector2i in gatherables:
		if get_region(tile).without.has(definitions[gatherables[tile].x].id):
			removed_gatherables[tile] = true
	var clear_areas: Array[Rect2i] = [Rect2i(START_TILE, Vector2i.ONE).grow(START_CLEARANCE)]
	for patch: Rect2i in patches:
		clear_areas.append(patch.grow(DEPOSIT_CLEARANCE))
	for ruin: RuinDefinition in RuinCatalog.get_all():
		clear_areas.append(Rect2i(ruin.tile, ruin.footprint).grow(DEPOSIT_CLEARANCE))
	var salt: int = REGION_SEED
	for region: RegionDefinition in RegionCatalog.get_all():
		for index: int in definitions.size():
			salt += 1
			for tile: Vector2i in _find_free_tiles(clear_areas, region.added.get(definitions[index].id, 0), salt):
				if get_region(tile) == region:
					gatherables[tile] = Vector2i(index, Grid.hash_tile(tile, REGION_SEED) % definitions[index].sprites.size())
					added_gatherables[tile] = true
	for tile: Vector2i in gatherables:
		var kind: Vector2i = gatherables[tile]
		var variants: PackedInt32Array = get_region(tile).variants.get(definitions[kind.x].id, PackedInt32Array())
		if not variants.is_empty() and not variants.has(kind.y):
			gatherables[tile].y = variants[Grid.hash_tile(tile, REGION_SEED) % variants.size()]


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
