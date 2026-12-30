class_name WorldData
extends RefCounted
## Terrain, deposits, gatherables and ruins for the whole map. Plain data: it
## knows nothing about scenes, visuals or which chunks are currently loaded.
##
## This is the world of games from before version 18 of the save format, which
## must never change. New games have a GeneratedWorld.

enum Terrain { DIRT, CONCRETE }

## Chunks store an index into DepositCatalog plus one.
const NO_DEPOSIT := 0

## Handcrafted patches near the start: area -> index into DepositCatalog. The
## gatherables were scattered around them, so changing these would move those.
const PATCHES: Dictionary[Rect2i, int] = {
	Rect2i(54, 60, 6, 6): 0,
	Rect2i(64, 54, 6, 6): 1,
}

## Where the player starts in this kind of world.
const START_TILE := Vector2i(64, 64)
## Tiles without gatherables around the start and around deposits.
const START_CLEARANCE := 6
const DEPOSIT_CLEARANCE := 2
## Chance per free tile, in tenths of a percent.
const GATHERABLE_CHANCE := 43

## Which script made a world. Written to saves.
const HANDMADE := 1
const GENERATED := 2
## Like GENERATED, with roads, houses and everything else of WorldDressing.
const DRESSED := 3
## Like DRESSED, with radiation in the ash and the places of data/places.tres.
const DANGEROUS := 4

## The world that all games had. This seed was picked for having plenty of
## everything near the start.
const DEFAULT_SIZE := Vector2i(128, 128)
const DEFAULT_SEED := 68
## Limits for saves. The places that are the same in every world need the least.
const MIN_SIDE := 128
const MAX_SIDE := 1024
const MAX_SEED := 0x7fffffff

## Salts for Grid.hash_tile() in the world of the default seed. Other seeds move
## all of them.
const LAYOUT_SALT := 205
## For types with an added chance.
const ADDED_SALT := 1008
## Salts of 3000 and up are for what regions add.
const REGION_SALT := 3000
const SALTS_PER_SEED := 10007

## In tiles, always whole chunks.
var size: Vector2i
var world_seed: int
var generator: int = HANDMADE
## Where the player starts.
var start_tile: Vector2i = START_TILE
## Every patch, also the far ones: area -> index into DepositCatalog.
var patches: Dictionary[Rect2i, int] = {}
## First tile -> ruin that stands there in a new game.
var ruins: Dictionary[Vector2i, RuinDefinition] = {}
## First tile -> index into PropCatalog, and variant: 1 for turned ones, or how
## damaged a fence is. Only new worlds have any.
var props: Dictionary[Vector2i, Vector2i] = {}
## Areas of ground that radiate. Only new worlds have any.
var radiation: Array[Rect2i] = []

# Only for this kind of world:

## Tile -> index into GatherableCatalog, and sprite variant. Never changes.
var gatherables: Dictionary[Vector2i, Vector2i] = {}
## Those that regions added in version 14 of the save format, and those that
## new games don't have. Older saves are the other way round where they can be.
var added_gatherables: Dictionary[Vector2i, bool] = {}
var removed_gatherables: Dictionary[Vector2i, bool] = {}

## Chunk coordinate -> one terrain ID per tile, row by row.
var _terrain: Dictionary[Vector2i, PackedByteArray] = {}
## One index into RegionCatalog per tile, row by row.
var _regions := PackedByteArray()
## Chunk coordinate -> one deposit number per tile, row by row.
var _deposits: Dictionary[Vector2i, PackedByteArray] = {}


func _init(p_size: Vector2i = DEFAULT_SIZE, p_seed: int = DEFAULT_SEED) -> void:
	size = p_size
	world_seed = p_seed
	_generate()


## Makes everything at once.
func _generate() -> void:
	patches = PATCHES.duplicate()
	for ruin: RuinDefinition in RuinCatalog.get_all():
		ruins[ruin.tile] = ruin
	for y: int in size.y / Grid.CHUNK_SIZE:
		for x: int in size.x / Grid.CHUNK_SIZE:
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


func to_dictionary() -> Dictionary:
	return {"generator": generator, "width": size.x, "height": size.y, "seed": world_seed}


## The world a save belongs to: `current` if it is the same one, because creating
## one takes time. Null if the saved value is invalid.
static func read(saved: Variant, current: WorldData) -> WorldData:
	if not saved is Dictionary:
		return null
	for key: String in ["generator", "width", "height", "seed"]:
		if not JsonValues.is_whole_number(saved.get(key)):
			return null
	for side: int in [int(saved["width"]), int(saved["height"])]:
		if side < MIN_SIDE or side > MAX_SIDE or side % Grid.CHUNK_SIZE != 0:
			return null
	if saved["generator"] < HANDMADE or saved["generator"] > DANGEROUS:
		return null
	if saved["seed"] < 0 or saved["seed"] > MAX_SEED:
		return null
	var saved_size := Vector2i(int(saved["width"]), int(saved["height"]))
	var saved_seed := int(saved["seed"])
	var saved_generator := int(saved["generator"])
	if saved_size == current.size and saved_seed == current.world_seed and saved_generator == current.generator:
		return current
	if saved_generator == HANDMADE:
		return WorldData.new(saved_size, saved_seed)
	return GeneratedWorld.new(saved_size, saved_seed, saved_generator)


func is_generated() -> bool:
	return generator != HANDMADE


## Whether there are hospitals, old pumps and so on.
func has_places() -> bool:
	return generator >= DANGEROUS


func has_tile(tile: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size).has_point(tile)


func has_chunk(chunk: Vector2i) -> bool:
	return has_tile(Grid.chunk_to_tile(chunk))


## Moves a screen position inside the map, staying `margin` tiles from the edge.
func clamp_to_map(screen_position: Vector2, margin: float) -> Vector2:
	var low := Vector2(margin, margin)
	return Grid.grid_to_screen(Grid.screen_to_grid(screen_position).clamp(low, Vector2(size) - low))


## The tile must be inside the map.
func get_terrain(tile: Vector2i) -> Terrain:
	return _terrain[Grid.tile_to_chunk(tile)][Grid.get_index_in_chunk(tile)] as Terrain


## The tile must be inside the map.
func get_region(tile: Vector2i) -> RegionDefinition:
	return RegionCatalog.get_all()[_regions[tile.y * size.x + tile.x]]


## Index into DepositCatalog, or -1. The tile must be inside the map.
func get_deposit_index(tile: Vector2i) -> int:
	return _deposits[Grid.tile_to_chunk(tile)][Grid.get_index_in_chunk(tile)] - 1


## The gatherables of one chunk: tile -> index into GatherableCatalog, and sprite
## variant.
func get_gatherables_in(chunk: Vector2i) -> Dictionary[Vector2i, Vector2i]:
	var found: Dictionary[Vector2i, Vector2i] = {}
	for tile: Vector2i in Grid.get_footprint_tiles(Grid.get_chunk_area(chunk)):
		if gatherables.has(tile):
			found[tile] = gatherables[tile]
	return found


## What is left of the roads in one chunk: tile -> column of the sheet, plus 16
## for each step of damage.
func get_roads_in(_chunk: Vector2i) -> Dictionary[Vector2i, int]:
	return {}


## What lies flat on the ground of one chunk: tile -> WorldDressing.Detail.
func get_details_in(_chunk: Vector2i) -> Dictionary[Vector2i, int]:
	return {}


func has_road(_tile: Vector2i) -> bool:
	return false


func has_railway(_tile: Vector2i) -> bool:
	return false


## The deposit covering a whole footprint, or null if any tile differs.
func get_deposit_under(footprint: Rect2i) -> DepositDefinition:
	var found: int = get_deposit_index(footprint.position)
	for tile: Vector2i in Grid.get_footprint_tiles(footprint):
		if get_deposit_index(tile) != found:
			return null
	return DepositCatalog.get_all()[found] if found >= 0 else null


## The salt of this world for one that the default seed uses.
func _get_salt(default_salt: int) -> int:
	return default_salt + (world_seed - DEFAULT_SEED) * SALTS_PER_SEED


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
			_deposits[Grid.tile_to_chunk(tile)][Grid.get_index_in_chunk(tile)] = deposit_index + 1


## Same result every time. Gatherables never touch, not even at corners, so they
## can't form walls that trap the player.
func _scatter_gatherables() -> void:
	var clear_areas: Array[Rect2i] = [Rect2i(START_TILE, Vector2i.ONE).grow(START_CLEARANCE)]
	for patch: Rect2i in PATCHES:
		clear_areas.append(patch.grow(DEPOSIT_CLEARANCE))
	for tile: Vector2i in _find_free_tiles(clear_areas, GATHERABLE_CHANCE, _get_salt(LAYOUT_SALT)):
		gatherables[tile] = _choose_gatherable(tile)
	var definitions: Array[GatherableDefinition] = GatherableCatalog.get_all()
	for index: int in definitions.size():
		var chance: int = definitions[index].added_chance
		for tile: Vector2i in _find_free_tiles(clear_areas, chance, _get_salt(ADDED_SALT + index)):
			gatherables[tile] = Vector2i(index, 0)


## Regions lie at both ends of the map's vertical axis on screen, which is where
## both X and Y are low or high. Waves of different lengths make the edges uneven.
func _create_regions(settings: ExplorationSettings) -> void:
	_regions.resize(size.x * size.y)
	var definitions: Array[RegionDefinition] = RegionCatalog.get_all()
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, size)):
		var offset: Vector2i = tile - START_TILE
		var down: float = (offset.x + offset.y) / sqrt(2.0)
		var across: float = (offset.x - offset.y) / sqrt(2.0)
		var side: int = signi(offset.x + offset.y)
		var waves: float = sin(across * 0.11 + side) * 0.6 + sin(across * 0.29 + side * 2) * 0.3
		var jitter: float = (Grid.hash_tile(tile, _get_salt(REGION_SALT)) % 100) / 100.0 - 0.5
		var edge: float = settings.region_distance + settings.region_roughness * waves + jitter * 2.0
		for index: int in definitions.size():
			if definitions[index].side == (side if absf(down) > edge else 0):
				_regions[tile.y * size.x + tile.x] = index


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
	var salt: int = _get_salt(REGION_SALT)
	for region: RegionDefinition in RegionCatalog.get_all():
		for index: int in definitions.size():
			salt += 1
			for tile: Vector2i in _find_free_tiles(clear_areas, region.added.get(definitions[index].id, 0), salt):
				if get_region(tile) == region:
					gatherables[tile] = Vector2i(index, Grid.hash_tile(tile, _get_salt(REGION_SALT)) % definitions[index].sprites.size())
					added_gatherables[tile] = true
	for tile: Vector2i in gatherables:
		var kind: Vector2i = gatherables[tile]
		var variants: PackedInt32Array = get_region(tile).variants.get(definitions[kind.x].id, PackedInt32Array())
		if not variants.is_empty() and not variants.has(kind.y):
			gatherables[tile].y = variants[Grid.hash_tile(tile, _get_salt(REGION_SALT)) % variants.size()]


## Random tiles outside the clear areas, away from gatherables and each other.
func _find_free_tiles(clear_areas: Array[Rect2i], chance: int, salt: int) -> Array[Vector2i]:
	var found: Dictionary[Vector2i, bool] = {}
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, size)):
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
	var roll: int = Grid.hash_tile(tile, _get_salt(LAYOUT_SALT + 1)) % total
	var index: int = 0
	while roll >= definitions[index].share:
		roll -= definitions[index].share
		index += 1
	return Vector2i(index, Grid.hash_tile(tile, _get_salt(LAYOUT_SALT + 2)) % definitions[index].sprites.size())
