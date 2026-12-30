class_name GeneratedWorld
extends WorldData
## The world of new games since version 18 of the save format. Where patches and
## ruins lie is decided once from the seed. Everything else about a chunk is made
## when it is first asked for, from the seed alone, so the order never matters.

## Pushes regions away from the start and towards the first copper. Higher than
## the noise can ever get.
const PUSH := 4.0
## How many places are tried for a patch in its square, and for all ruins.
const PATCH_TRIES := 16
## How many places are tried for a copper patch before one in dirt will do, and
## before giving up.
const FOREST_TRIES := 40
const COPPER_TRIES := 1000
const RUIN_TRIES := 6000
## Between samples when measuring how much of the map is above a height.
const SAMPLE_STEP := 16
const MAX_NEW_SEED := 999_999_999


class Chunk:
	## One index into RegionCatalog per tile, row by row.
	var regions := PackedByteArray()
	## One index into DepositCatalog plus one per tile, row by row.
	var deposits := PackedByteArray()
	## Tile -> index into GatherableCatalog, and sprite variant.
	var gatherables: Dictionary[Vector2i, Vector2i] = {}
	## Tile -> column of the sheet, plus 16 for each step of damage.
	var roads: Dictionary[Vector2i, int] = {}
	## Tile -> WorldDressing.Detail.
	var details: Dictionary[Vector2i, int] = {}


## Null in worlds from before version 24 of the save format, which have no roads.
var dressing: WorldDressing

var _settings: WorldSettings
var _chunks: Dictionary[Vector2i, Chunk] = {}
var _forest := FastNoiseLite.new()
var _ash := FastNoiseLite.new()
## Heights of the noise above which a region begins.
var _forest_height: float
var _ash_height: float
var _copper_center: Vector2
var _dirt_index: int
var _forest_index: int
var _ash_index: int
var _plant_salt: int
## Where nothing grows.
var _clear_areas: Array[Rect2i] = []
## Region index -> chance per tile of each gatherable, in tenths of a percent.
var _plant_chances: Array[PackedInt32Array] = []


## For new games.
static func create(p_seed: int) -> GeneratedWorld:
	return GeneratedWorld.new((load("res://data/world.tres") as WorldSettings).size, p_seed)


func _init(p_size: Vector2i, p_seed: int, p_generator: int = DANGEROUS) -> void:
	generator = p_generator
	super(p_size, p_seed)


static func get_random_seed() -> int:
	return randi_range(0, MAX_NEW_SEED)


func get_terrain(_tile: Vector2i) -> Terrain:
	return Terrain.DIRT


func get_region(tile: Vector2i) -> RegionDefinition:
	return RegionCatalog.get_all()[_get_chunk(Grid.tile_to_chunk(tile)).regions[Grid.get_index_in_chunk(tile)]]


func get_deposit_index(tile: Vector2i) -> int:
	return _get_chunk(Grid.tile_to_chunk(tile)).deposits[Grid.get_index_in_chunk(tile)] - 1


func get_gatherables_in(chunk: Vector2i) -> Dictionary[Vector2i, Vector2i]:
	return _get_chunk(chunk).gatherables


func get_roads_in(chunk: Vector2i) -> Dictionary[Vector2i, int]:
	return _get_chunk(chunk).roads


func get_details_in(chunk: Vector2i) -> Dictionary[Vector2i, int]:
	return _get_chunk(chunk).details


func has_road(tile: Vector2i) -> bool:
	return has_tile(tile) and _get_chunk(Grid.tile_to_chunk(tile)).roads.has(tile)


func has_railway(tile: Vector2i) -> bool:
	return dressing != null and dressing.has_railway(tile)


func _generate() -> void:
	start_tile = size / 2
	_settings = load("res://data/world.tres")
	var random := RandomNumberGenerator.new()
	# Spreads similar seeds far apart.
	random.seed = world_seed * 2654435761 + 104729
	_plan_regions(random)
	_plan_patches(random)
	_plan_ruins(random)
	_plant_salt = random.randi_range(0, 1 << 24)
	_clear_areas.append(Rect2i(start_tile, Vector2i.ONE).grow(_settings.start_clearance))
	for patch: Rect2i in patches:
		_clear_areas.append(patch.grow(_settings.place_clearance))
	for tile: Vector2i in ruins:
		_clear_areas.append(Rect2i(tile, ruins[tile].footprint).grow(_settings.place_clearance))
	_count_plant_chances()
	if generator >= DRESSED:
		dressing = WorldDressing.new(self, _ash_index)
		props = dressing.props
		radiation = dressing.radiation
		var house: RuinDefinition = (load("res://data/dressing.tres") as DressingSettings).house
		for tile: Vector2i in dressing.houses:
			ruins[tile] = house
		ruins.merge(dressing.places)


func _plan_regions(random: RandomNumberGenerator) -> void:
	_dirt_index = RegionCatalog.find_index(&"dirt")
	_forest_index = RegionCatalog.find_index(&"forest")
	_ash_index = RegionCatalog.find_index(&"ash")
	_copper_center = Vector2(start_tile) + _get_random_offset(random, _settings.copper_distance)
	for noise: FastNoiseLite in [_forest, _ash]:
		noise.seed = random.randi_range(0, MAX_SEED)
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = random.randf_range(_settings.region_frequency.x, _settings.region_frequency.y)
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 4
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = random.randf_range(_settings.region_warp.x, _settings.region_warp.y)
		noise.domain_warp_frequency = 0.012
		noise.domain_warp_fractal_octaves = 2
	_forest_height = _find_height(_forest, random.randf_range(_settings.region_share.x, _settings.region_share.y))
	_ash_height = _find_height(_ash, random.randf_range(_settings.region_share.x, _settings.region_share.y))


## The height that this share of the map is above.
func _find_height(noise: FastNoiseLite, share: float) -> float:
	var heights: Array[float] = []
	for y: int in range(0, size.y, SAMPLE_STEP):
		for x: int in range(0, size.x, SAMPLE_STEP):
			heights.append(noise.get_noise_2d(x, y))
	heights.sort()
	return heights[int(heights.size() * (1.0 - share))]


func _find_region(tile: Vector2i) -> int:
	var place := Vector2(tile)
	var copper_push: float = _get_push(place, _copper_center, _settings.copper_forest_radius)
	var start_push: float = _get_push(place, start_tile, _settings.start_dirt_radius)
	var forest: float = _forest.get_noise_2dv(place) - _forest_height + copper_push - start_push
	var ash: float = _ash.get_noise_2dv(place) - _ash_height - copper_push - start_push
	if ash > 0.0 and ash > forest:
		return _ash_index
	return _forest_index if forest > 0.0 else _dirt_index


## From PUSH at the center to 0 at about the radius, which is uneven.
func _get_push(place: Vector2, center: Vector2, radius: float) -> float:
	var distance: float = place.distance_to(center)
	if distance > 1.5 * radius:
		return 0.0
	distance += _ash.get_noise_2dv(place * 3.0) * _settings.place_roughness
	return PUSH * clampf(1.0 - distance / radius, 0.0, 1.0)


func _plan_patches(random: RandomNumberGenerator) -> void:
	_plan_start_patches(random)
	_plan_copper(random)
	var spacing: int = _settings.patch_spacing
	for y: int in range(0, size.y, spacing):
		for x: int in range(0, size.x, spacing):
			for attempt: int in PATCH_TRIES:
				var center := Vector2(x + random.randf() * spacing, y + random.randf() * spacing)
				if _add_random_patch(center, random):
					break


## Iron and coal beside the start, and copper in the forest made for it.
func _plan_start_patches(random: RandomNumberGenerator) -> void:
	var sides: Vector2i = _settings.start_patch_side
	var first: Vector2 = _get_random_offset(random, _settings.start_patch_distance)
	var angle: float = deg_to_rad(random.randf_range(_settings.start_patch_angle.x, _settings.start_patch_angle.y))
	var distance: float = random.randf_range(_settings.start_patch_distance.x, _settings.start_patch_distance.y)
	var second: Vector2 = first.normalized().rotated(angle if random.randf() < 0.5 else -angle) * distance
	var centers: Dictionary[StringName, Vector2] = {
		&"iron": Vector2(start_tile) + first, &"coal": Vector2(start_tile) + second, &"copper": _copper_center,
	}
	for id: StringName in centers:
		var side := Vector2i(random.randi_range(sides.x, sides.y), random.randi_range(sides.x, sides.y))
		patches[_get_area(centers[id], side)] = DepositCatalog.find_index(id)


## Enough copper for every world, before other patches take the space.
func _plan_copper(random: RandomNumberGenerator) -> void:
	var first_angle: float = random.randf() * TAU
	var stray: float = deg_to_rad(_settings.far_copper_stray)
	for index: int in _settings.far_copper_count:
		var middle: float = first_angle + TAU * index / _settings.far_copper_count
		_add_copper(func() -> Rect2i:
			var angle: float = middle + random.randf_range(-stray, stray)
			var distance: float = random.randf_range(_settings.far_copper_distance.x, _settings.far_copper_distance.y)
			var sides: Vector2i = _settings.far_copper_side
			var side := Vector2i(random.randi_range(sides.x, sides.y), random.randi_range(sides.x, sides.y))
			return _get_area(Vector2(start_tile) + Vector2.from_angle(angle) * distance, side))
	for index: int in _settings.more_copper_count:
		_add_copper(func() -> Rect2i:
			var center := Vector2(random.randf() * size.x, random.randf() * size.y)
			return _get_area(center, _get_random_side(center, random)))


## In the first forest that `pick_area` finds, or in dirt if that takes too long.
func _add_copper(pick_area: Callable) -> void:
	var in_dirt := Rect2i()
	for attempt: int in COPPER_TRIES:
		if attempt >= FOREST_TRIES and in_dirt.has_area():
			break
		var area: Rect2i = pick_area.call()
		if not _can_add_patch(area, &"copper"):
			continue
		var region: int = _find_region(area.get_center())
		if region == _forest_index:
			patches[area] = DepositCatalog.find_index(&"copper")
			return
		if region == _dirt_index:
			in_dirt = area
	if in_dirt.has_area():
		patches[in_dirt] = DepositCatalog.find_index(&"copper")


func _can_add_patch(area: Rect2i, id: StringName) -> bool:
	if area.get_center().distance_to(start_tile) < _settings.patch_min_distance or not _is_inside(area) or _is_near_patch(area):
		return false
	var item_id: StringName = DepositCatalog.get_all()[DepositCatalog.find_index(id)].item_id
	var around: Rect2i = area.grow(_settings.same_ore_gap)
	return not patches.keys().any(func(patch: Rect2i) -> bool:
		return patch.intersects(around) and DepositCatalog.get_all()[patches[patch]].item_id == item_id)


## Longer sides the farther it is.
func _get_random_side(center: Vector2, random: RandomNumberGenerator) -> Vector2i:
	var growth: float = _settings.patch_growth * center.distance_to(start_tile) / (size.x / 2.0)
	var side := Vector2i.ZERO
	for axis: int in 2:
		side[axis] = roundi(random.randi_range(_settings.patch_side.x, _settings.patch_side.y) + growth)
	return side


## Bigger and more often rich the farther it is. Returns false if there is no
## space.
func _add_random_patch(center: Vector2, random: RandomNumberGenerator) -> bool:
	var distance: float = center.distance_to(start_tile)
	var area: Rect2i = _get_area(center, _get_random_side(center, random))
	var region: int = _find_region(area.get_center())
	var id: StringName = &"iron" if random.randf() < 0.5 else &"coal"
	if region == _forest_index and random.randf() < _settings.copper_share:
		id = &"copper"
	else:
		var rich: Vector2 = _settings.rich_distance
		var chance: float = clampf((distance - rich.x) / (rich.y - rich.x), 0.0, 1.0)
		if random.randf() < chance * (1.0 if region == _ash_index else _settings.rich_share_elsewhere):
			id = StringName("rich_%s" % id)
	if not _can_add_patch(area, id):
		return false
	patches[area] = DepositCatalog.find_index(id)
	return true


## Every kind comes equally often, in a different order each time.
func _plan_ruins(random: RandomNumberGenerator) -> void:
	var count: int = random.randi_range(_settings.ruin_count.x, _settings.ruin_count.y)
	var deck: Array[RuinDefinition] = []
	for attempt: int in RUIN_TRIES:
		if ruins.size() == count:
			return
		if deck.is_empty():
			deck = RuinCatalog.get_all().duplicate()
			for index: int in range(deck.size() - 1, 0, -1):
				var other: int = random.randi_range(0, index)
				var card: RuinDefinition = deck[index]
				deck[index] = deck[other]
				deck[other] = card
		var place := Vector2(random.randf() * size.x, random.randf() * size.y)
		if ruins.is_empty():
			place = Vector2(start_tile) + _get_random_offset(random, _settings.first_ruin_distance)
		elif place.distance_to(start_tile) < _settings.ruin_min_distance:
			continue
		elif _find_region(Vector2i(place)) != _ash_index and random.randf() > _settings.ruin_share_elsewhere:
			continue
		var tile := Vector2i(place)
		var area := Rect2i(tile, deck.back().footprint)
		if not _is_inside(area) or _is_near_patch(area):
			continue
		if ruins.keys().any(func(other: Vector2i) -> bool: return place.distance_to(other) < _settings.ruin_gap):
			continue
		ruins[tile] = deck.pop_back()


func _get_random_offset(random: RandomNumberGenerator, distance: Vector2) -> Vector2:
	return Vector2.from_angle(random.randf() * TAU) * random.randf_range(distance.x, distance.y)


func _get_area(center: Vector2, side: Vector2i) -> Rect2i:
	return Rect2i(Vector2i((center - Vector2(side) / 2.0).round()), side)


func _is_inside(area: Rect2i) -> bool:
	return Rect2i(Vector2i.ZERO, size).grow(-_settings.edge_margin).encloses(area)


func _is_near_patch(area: Rect2i) -> bool:
	var around: Rect2i = area.grow(2 * _settings.place_clearance)
	return patches.keys().any(func(patch: Rect2i) -> bool: return patch.intersects(around))


## The same numbers as in older worlds, but all at once.
func _count_plant_chances() -> void:
	var plants: Array[GatherableDefinition] = GatherableCatalog.get_all()
	var total_share: int = 0
	for plant: GatherableDefinition in plants:
		total_share += plant.share
	for region: RegionDefinition in RegionCatalog.get_all():
		var chances := PackedInt32Array()
		for plant: GatherableDefinition in plants:
			var chance: int = GATHERABLE_CHANCE * plant.share / total_share + plant.added_chance + region.added.get(plant.id, 0)
			chances.append(0 if region.without.has(plant.id) else chance)
		_plant_chances.append(chances)


func _get_chunk(chunk: Vector2i) -> Chunk:
	var found: Chunk = _chunks.get(chunk)
	if found == null:
		found = _create_chunk(chunk)
		_chunks[chunk] = found
	return found


func _create_chunk(chunk: Vector2i) -> Chunk:
	var created := Chunk.new()
	var area: Rect2i = Grid.get_chunk_area(chunk)
	created.deposits.resize(Grid.CHUNK_SIZE * Grid.CHUNK_SIZE)
	for patch: Rect2i in patches:
		for tile: Vector2i in Grid.get_footprint_tiles(patch.intersection(area)):
			if is_in_patch(patch, tile):
				created.deposits[Grid.get_index_in_chunk(tile)] = patches[patch] + 1
	# One tile more on each side, because plants depend on what is beside them.
	var around: Rect2i = area.grow(1)
	var regions := PackedByteArray()
	regions.resize(around.get_area())
	var index: int = 0
	for y: int in range(around.position.y, around.end.y):
		for x: int in range(around.position.x, around.end.x):
			regions[index] = _find_region(Vector2i(x, y))
			index += 1
	for y: int in Grid.CHUNK_SIZE:
		var from: int = (y + 1) * around.size.x + 1
		created.regions.append_array(regions.slice(from, from + Grid.CHUNK_SIZE))
	_grow_plants(created, around, regions)
	if dressing != null:
		dressing.pave(created, around, regions)
	return created


## A rounded area with an uneven edge.
static func is_in_patch(patch: Rect2i, tile: Vector2i) -> bool:
	var half: Vector2 = Vector2(patch.size) / 2.0
	var offset: Vector2 = (Vector2(tile - patch.position) + Vector2(0.5, 0.5) - half) / half
	var phase: float = Grid.hash_tile(patch.position) % 628 / 100.0
	return pow(absf(offset.x), 3.0) + pow(absf(offset.y), 3.0) < 1.0 + 0.25 * sin(offset.angle() * 3.0 + phase)


## Where something wants to grow depends only on the tile. If two such tiles
## touch, the one with the higher number wins, so that plants never touch and
## can't form walls that trap the player, not even between chunks.
func _grow_plants(created: Chunk, around: Rect2i, regions: PackedByteArray) -> void:
	var totals := PackedInt32Array()
	for chances: PackedInt32Array in _plant_chances:
		var total: int = 0
		for chance: int in chances:
			total += chance
		totals.append(total)
	var width: int = around.size.x
	var wishes := PackedInt32Array()
	wishes.resize(regions.size())
	for index: int in regions.size():
		var number: int = Grid.hash_tile(around.position + Vector2i(index % width, index / width), _plant_salt)
		if number % 1000 < totals[regions[index]]:
			wishes[index] = number / 1000 + 1
	var map := Rect2i(Vector2i.ZERO, size)
	if not map.encloses(around):
		for index: int in wishes.size():
			if not map.has_point(around.position + Vector2i(index % width, index / width)):
				wishes[index] = 0
	for area: Rect2i in _clear_areas:
		for tile: Vector2i in Grid.get_footprint_tiles(area.intersection(around)):
			wishes[(tile.y - around.position.y) * width + tile.x - around.position.x] = 0
	for y: int in range(1, width - 1):
		for x: int in range(1, width - 1):
			var index: int = y * width + x
			var wish: int = wishes[index]
			if wish == 0:
				continue
			# Equal ones can't both win either.
			if wishes[index - width - 1] >= wish or wishes[index - width] >= wish or wishes[index - width + 1] >= wish:
				continue
			if wishes[index - 1] >= wish or wishes[index + 1] > wish:
				continue
			if wishes[index + width - 1] > wish or wishes[index + width] > wish or wishes[index + width + 1] > wish:
				continue
			var tile: Vector2i = around.position + Vector2i(x, y)
			if dressing != null and not dressing.is_overgrown(tile):
				continue
			created.gatherables[tile] = _choose_plant(tile, regions[index], totals[regions[index]])


func _choose_plant(tile: Vector2i, region_index: int, total: int) -> Vector2i:
	var roll: int = Grid.hash_tile(tile, _plant_salt + 1) % total
	var kind: int = 0
	while roll >= _plant_chances[region_index][kind]:
		roll -= _plant_chances[region_index][kind]
		kind += 1
	var plant: GatherableDefinition = GatherableCatalog.get_all()[kind]
	var region: RegionDefinition = RegionCatalog.get_all()[region_index]
	var variants: PackedInt32Array = region.variants.get(plant.id, PackedInt32Array(range(plant.sprites.size())))
	return Vector2i(kind, variants[Grid.hash_tile(tile, _plant_salt + 2) % variants.size()])
