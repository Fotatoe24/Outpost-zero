extends SceneTree
## Checks the generated worlds of new games: 200 seeds, in which everything must
## be reachable, that chunks don't depend on the order they are made in, that the
## worlds of released seeds never change, saves, and how fast a game starts. With
## two numbers after --, it only checks that many seeds from the first number on,
## so that parts can run at once: -- 50 50. The rest runs with seed 0.

const SAVE_PATH := "user://test_worlds.json"
const SEED_COUNT := 200
## What _get_fingerprint() gives for some seeds. Saves only hold the seed, so if
## these change, so do the worlds that people play in.
const FINGERPRINTS: Dictionary[int, String] = {
	1: "3a70e6d1efd08b188e0d977f833ce951fa61b5ff8ecab71bdb33c9d3a5ae2292",
	2: "ebfdd511f03b392c27458f5a3aa66c8e4aabd661ed50a295862d8cc2cde1b1bc",
	3: "1527a05b45f1ff5dd0a82837b70d389b89c754b12c1f6ade78b9115e36bd7df7",
}
## The same for worlds from before there was radiation, with generator 3.
const DRESSED_FINGERPRINTS: Dictionary[int, String] = {
	1: "7417e803c1ac4534e0498c0b40ea540316b1e02f4b0b620f1edd20cff0b38e35",
	2: "abe9c7b95f5ff824b9b5025322d206d98bf13483237366ff19a433a200b15a87",
	3: "98d319e0a1f34d0037432c27e3a2075b8a4e4104310760ead3dd7acaec1120a9",
}
## The same for worlds from before there were roads, with generator 2.
const BARE_FINGERPRINTS: Dictionary[int, String] = {
	1: "82a290d653b84c37f12b500fe4573ed0804a32186a24e4f7dfba30fab3e2c9d9",
	2: "e350bf2eeb57e8062755766bbd6422ab31b4ae9434fa164545597d29ea9eef07",
	3: "e85ee500bdebb90e7bb070552c52dfc323ca16ed3f83e2b421595d874488dce7",
}
## Land within this many tiles of anything people left counts as not open.
const NEAR_PEOPLE := 8
const PATCH_SEED_COUNT := 50
const PLANTS: Array[StringName] = [&"tree", &"rock", &"scrap_pile", &"berry_bush"]


## What was measured in one world.
class Report:
	var problems: Array[String] = []
	var region_shares: Dictionary[StringName, float] = {}
	## How far the nearest patch of each kind is, and the nearest ruin.
	var distances: Dictionary[StringName, float] = {}
	## Plants near the start.
	var plants: Dictionary[StringName, int] = {}
	var ruin_count: int = 0
	var ash_ruins: int = 0
	## Average area of the patches near the start and far away, and how many of
	## them are rich.
	var near_area: float = 0.0
	var far_area: float = 0.0
	var near_rich: float = 0.0
	var far_rich: float = 0.0
	## How far the nearest road is from the start, and the share of ruins on one.
	var road_distance: float = INF
	var linked_ruins: float = 0.0
	var open_land: float = 0.0
	var solid_land: float = 0.0
	## Share of road tiles that are broken or gone, in the ash and elsewhere.
	var broken_in_ash: float = 0.0
	var broken_elsewhere: float = 0.0
	var counts: Dictionary[StringName, int] = {}
	## The strongest on any deposit.
	var ore_radiation: float = 0.0


## Radiation per second that mining a deposit may cost at most, which is little
## more than what goes away in the same time elsewhere.
const MOST_ORE_RADIATION := 0.5

var _failures: int = 0
var _reports: Array[Report] = []
var _first_seed: int = 0
var _seed_count: int = SEED_COUNT


func _initialize() -> void:
	_run()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() == 2:
		_first_seed = int(args[0])
		_seed_count = int(args[1])
	_test_seeds()
	if _first_seed == 0:
		_test_patches()
		_test_order()
		_test_same_forever()
		_test_differences()
		_test_dressing_rules()
		_test_dismantling()
		_test_bare_worlds()
		_test_free_tile()
		_test_saves()
		await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_seeds() -> void:
	# Loaded before several threads need them at once.
	var loaded: GeneratedWorld = GeneratedWorld.create(0)
	loaded.get_region(Vector2i.ZERO)
	var radiation := Radiation.new(loaded, RuinData.new(loaded), PropData.new(loaded))
	# And kept, or every thread would load the settings again.
	var settings: Array[Resource] = [load("res://data/places.tres"), load("res://data/dressing.tres"), load("res://data/world.tres")]
	_reports.resize(_seed_count)
	var started: int = Time.get_ticks_msec()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_examine, _seed_count))
	assert(radiation != null and not settings.is_empty())
	print("      %d worlds in %d s" % [_seed_count, (Time.get_ticks_msec() - started) / 1000])
	var bad: Array[String] = []
	for index: int in _seed_count:
		for problem: String in _reports[index].problems:
			bad.append("seed %d: %s" % [_first_seed + index, problem])
	_expect(bad.is_empty(), "%d seeds: every patch, ruin and plant can be reached, and the start has everything %s" % [_seed_count, bad.slice(0, 10)])
	for id: StringName in [&"iron", &"coal"]:
		_expect(_get_most(func(report: Report) -> float: return report.distances[id]) <= 15.0, "%s within 15 tiles" % id)
	_expect(_get_most(func(report: Report) -> float: return report.distances[&"copper"]) <= 60.0, "copper within 60 tiles")
	_expect(_get_most(func(report: Report) -> float: return report.distances[&"ruin"]) <= 35.0, "a ruin within 35 tiles")
	print("      rich patches are at most %d tiles away" % _get_most(func(report: Report) -> float: return report.distances[&"rich"]))
	for id: StringName in PLANTS:
		var fewest: float = -_get_most(func(report: Report) -> float: return -report.plants[id])
		_expect(fewest >= 8, "at least %d of %s within 30 tiles" % [fewest, id])
	for id: StringName in [&"dirt", &"forest", &"ash"]:
		var least: float = -_get_most(func(report: Report) -> float: return -report.region_shares[id])
		var most: float = _get_most(func(report: Report) -> float: return report.region_shares[id])
		_expect(least > 0.08 and most > least + 0.15, "%s covers %d%% to %d%%" % [id, least * 100.0, most * 100.0])
	var fewest_ruins: float = -_get_most(func(report: Report) -> float: return -report.ruin_count)
	var most_ruins: float = _get_most(func(report: Report) -> float: return report.ruin_count)
	_expect(fewest_ruins >= 36 and most_ruins <= 44, "%d to %d ruins" % [fewest_ruins, most_ruins])
	var ash_density: float = _get_average(func(report: Report) -> float: return report.ash_ruins / report.region_shares[&"ash"])
	var other_density: float = _get_average(func(report: Report) -> float: return (report.ruin_count - report.ash_ruins) / (1.0 - report.region_shares[&"ash"]))
	_expect(ash_density > 1.5 * other_density, "%.1fx as many in the ash as elsewhere" % (ash_density / other_density))
	var near_area: float = _get_average(func(report: Report) -> float: return report.near_area)
	var far_area: float = _get_average(func(report: Report) -> float: return report.far_area)
	_expect(far_area > 1.5 * near_area, "patches are bigger farther out: %d and %d tiles" % [near_area, far_area])
	var near_rich: float = _get_average(func(report: Report) -> float: return report.near_rich)
	var far_rich: float = _get_average(func(report: Report) -> float: return report.far_rich)
	_expect(far_rich > 2.0 * near_rich, "and more often rich: %d%% and %d%%" % [near_rich * 100.0, far_rich * 100.0])


	var most_radiation: float = _get_most(func(report: Report) -> float: return report.ore_radiation)
	_expect(most_radiation > 0.0 and most_radiation <= MOST_ORE_RADIATION, "at most %.2f radiation per second on deposits" % most_radiation)
	for id: StringName in [&"hospital", &"warehouse", &"lab", &"power_plant"]:
		var fewest_places: float = -_get_most(func(report: Report) -> float: return -report.counts.get(id, 0))
		_expect(fewest_places >= 3.0, "at least %d of %s" % [fewest_places, id])
	_print_dressing()


func _print_dressing() -> void:
	var get_least := func(get_value: Callable) -> float: return -_get_most(func(report: Report) -> float: return -get_value.call(report))
	var get_linked := func(report: Report) -> float: return report.linked_ruins
	var get_open := func(report: Report) -> float: return report.open_land
	_expect(_get_most(func(report: Report) -> float: return report.road_distance) <= 25.0, "a road within 25 tiles of the start")
	_expect(get_least.call(get_linked) > 0.5, "roads link %d%% of the ruins, at least %d%%" % [_get_average(get_linked) * 100.0, get_least.call(get_linked) * 100.0])
	_expect(absf(_get_average(get_open) - 0.6) < 0.06 and get_least.call(get_open) > 0.5, "%d%% to %d%% of the land is open, %d%% on average" % [get_least.call(get_open) * 100.0, _get_most(get_open) * 100.0, _get_average(get_open) * 100.0])
	var in_ash: float = _get_average(func(report: Report) -> float: return report.broken_in_ash)
	var elsewhere: float = _get_average(func(report: Report) -> float: return report.broken_elsewhere)
	_expect(in_ash > 3.0 * elsewhere, "%d%% of the roads in the ash are broken, and %d%% of others" % [in_ash * 100.0, elsewhere * 100.0])
	var ranges: Dictionary[StringName, String] = {}
	for id: StringName in _reports[0].counts:
		var get_count := func(report: Report) -> float: return report.counts[id]
		ranges[id] = "%d-%d" % [get_least.call(get_count), _get_most(get_count)]
		_expect(get_least.call(get_count) > 0, "every world has %s" % id) if id != &"water_tower" else null
	print("      in each world: %s" % ranges)


func _get_most(get_value: Callable) -> float:
	return _reports.map(get_value).max()


func _get_average(get_value: Callable) -> float:
	return _reports.map(get_value).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / _reports.size()


## Runs in a thread.
func _examine(index_in_part: int) -> void:
	var report := Report.new()
	_reports[index_in_part] = report
	var world: GeneratedWorld = GeneratedWorld.create(_first_seed + index_in_part)
	var width: int = world.size.x
	# 1 is solid, 2 is reached.
	var tiles := PackedByteArray()
	tiles.resize(width * world.size.y)
	var plants: Dictionary[Vector2i, Vector2i] = {}
	var counts := PackedInt32Array([0, 0, 0])
	for y: int in world.size.y / Grid.CHUNK_SIZE:
		for x: int in width / Grid.CHUNK_SIZE:
			plants.merge(world.get_gatherables_in(Vector2i(x, y)))
			var regions: PackedByteArray = world._get_chunk(Vector2i(x, y)).regions
			for index: int in 3:
				counts[index] += regions.count(index)
	for index: int in 3:
		report.region_shares[RegionCatalog.get_all()[index].id] = float(counts[index]) / tiles.size()
	for id: StringName in PLANTS:
		report.plants[id] = 0
	for tile: Vector2i in plants:
		tiles[tile.y * width + tile.x] = 1
		if tile.distance_to(world.start_tile) <= 30.0:
			report.plants[GatherableCatalog.get_all()[plants[tile].x].id] += 1
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
			if plants.has(tile + step):
				report.problems.append("plants touch at %s" % tile)
		if world.get_deposit_index(tile) >= 0:
			report.problems.append("a plant on a deposit at %s" % tile)
	_examine_props(world, tiles, plants, report)
	for tile: Vector2i in world.ruins:
		if world.ruins[tile].is_small:
			_expect_free(world, tiles, Rect2i(tile, world.ruins[tile].footprint), report)
			continue
		if world.ruins[tile].searches > 1:
			var place := Rect2i(tile, world.ruins[tile].footprint)
			_expect_free(world, tiles, place, report)
			_expect_by_road(world, place, report)
			report.counts[world.ruins[tile].id] = report.counts.get(world.ruins[tile].id, 0) + 1
			continue
		report.distances[&"ruin"] = minf(report.distances.get(&"ruin", INF), tile.distance_to(world.start_tile))
		report.ruin_count += 1
		report.ash_ruins += int(world.get_region(tile).id == &"ash")
		for covered: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, world.ruins[tile].footprint)):
			if tiles[covered.y * width + covered.x] == 1 or world.get_deposit_index(covered) >= 0:
				report.problems.append("a ruin on something at %s" % covered)
			tiles[covered.y * width + covered.x] = 1
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(world.start_tile, Vector2i.ONE).grow(12)):
		if world.get_region(tile).id != &"dirt":
			report.problems.append("%s at the start" % world.get_region(tile).id)
			break
	_examine_radiation(world, tiles, report)
	_flood(tiles, width, world.start_tile)
	_examine_patches(world, tiles, report)
	for tile: Vector2i in plants:
		if not _is_reached(tiles, width, Rect2i(tile, Vector2i.ONE)):
			report.problems.append("plant at %s can't be reached" % tile)
	for tile: Vector2i in world.ruins:
		if not _is_reached(tiles, width, Rect2i(tile, world.ruins[tile].footprint)):
			report.problems.append("ruin at %s can't be reached" % tile)
	for tile: Vector2i in world.props:
		if not _is_reached(tiles, width, _get_prop_area(world, tile)):
			report.problems.append("prop at %s can't be reached" % tile)


func _expect_by_road(world: GeneratedWorld, area: Rect2i, report: Report) -> void:
	if Grid.get_distance(Vector2(world.start_tile), area) < 60.0:
		report.problems.append("too near the start: %s" % area)
	if not Grid.get_footprint_tiles(area.grow(5)).any(func(tile: Vector2i) -> bool: return world.dressing.was_road(tile)):
		report.problems.append("no road beside %s" % area)


## Signs come before radiation, and there is a way to every deposit without any.
func _examine_radiation(world: GeneratedWorld, solid: PackedByteArray, report: Report) -> void:
	var radiation := Radiation.new(world, RuinData.new(world), PropData.new(world))
	var signs: Array[Vector2i] = []
	for tile: Vector2i in world.props:
		if PropCatalog.IDS[world.props[tile].x] == &"radiation_sign":
			signs.append(tile)
		elif PropCatalog.IDS[world.props[tile].x] == &"old_pump":
			_expect_by_road(world, Rect2i(tile, Vector2i.ONE), report)
	report.counts[&"radiation"] = world.radiation.size()
	var tiles: PackedByteArray = solid.duplicate()
	for source: Radiation.Source in radiation.get_all():
		var around: Rect2i = source.area.grow(ceili(source.reach))
		for tile: Vector2i in Grid.get_footprint_tiles(around.intersection(Rect2i(Vector2i.ZERO, world.size))):
			tiles[tile.y * world.size.x + tile.x] = 1
		if source.area.grow(ceili(source.reach)).has_point(world.start_tile):
			report.problems.append("radiation at the start")
		if source.reach < 3.0:
			continue
		var near: int = signs.filter(func(tile: Vector2i) -> bool: return around.grow(3).has_point(tile) and not around.has_point(tile)).size()
		if near < 2:
			report.problems.append("%d signs around %s at %s" % [near, source.name, source.area])
	for tile: Vector2i in signs:
		if radiation._sources.any(func(source: Radiation.Source) -> bool: return Grid.get_distance(Vector2(tile) + Vector2(0.5, 0.5), source.area) < source.reach):
			report.problems.append("a sign inside radiation at %s" % tile)
	for area: Rect2i in world.radiation:
		if world.get_region(area.get_center()).id != &"ash" or area.get_center().distance_to(world.start_tile) < 60.0:
			report.problems.append("radiation outside the deep ash at %s" % area)
		for tile: Vector2i in Grid.get_footprint_tiles(area):
			if world.has_road(tile) or world.get_deposit_index(tile) >= 0:
				report.problems.append("radiation on something at %s" % tile)
	_flood(tiles, world.size.x, world.start_tile)
	for patch: Rect2i in world.patches:
		if not _is_reached(tiles, world.size.x, patch):
			report.problems.append("only through radiation to %s" % patch)
		for tile: Vector2i in Grid.get_footprint_tiles(patch):
			report.ore_radiation = maxf(report.ore_radiation, radiation.get_rate(Vector2(tile) + Vector2(0.5, 0.5)))


func _get_prop_area(world: GeneratedWorld, tile: Vector2i) -> Rect2i:
	var definition: PropDefinition = PropCatalog.get_all()[world.props[tile].x]
	return Rect2i(tile, definition.get_footprint(definition.can_turn() and world.props[tile].y == 1))


## Marks an area as solid.
func _expect_free(world: GeneratedWorld, tiles: PackedByteArray, area: Rect2i, report: Report) -> void:
	for tile: Vector2i in Grid.get_footprint_tiles(area):
		var index: int = tile.y * world.size.x + tile.x
		if not world.has_tile(tile) or tiles[index] == 1 or world.get_deposit_index(tile) >= 0 or world.has_railway(tile):
			report.problems.append("something else at %s" % tile)
			return
		tiles[index] = 1


func _examine_props(world: GeneratedWorld, tiles: PackedByteArray, plants: Dictionary[Vector2i, Vector2i], report: Report) -> void:
	var dressing: WorldDressing = world.dressing
	var solid: int = 0
	var areas: Array[Rect2i] = dressing.railways.duplicate()
	for definition: PropDefinition in PropCatalog.get_all():
		report.counts[definition.id] = 0
	for tile: Vector2i in world.props:
		var area: Rect2i = _get_prop_area(world, tile)
		var definition: PropDefinition = PropCatalog.get_all()[world.props[tile].x]
		_expect_free(world, tiles, area, report)
		areas.append(area)
		solid += area.get_area()
		report.counts[definition.id] += 1
		if area.grow(8).has_point(world.start_tile) or definition.harm > 0.0 and area.grow(30).has_point(world.start_tile):
			report.problems.append("%s near the start at %s" % [definition.id, tile])
		if definition.sheet_rows == 0:
			for near: Vector2i in Grid.get_footprint_tiles(area.grow(1)):
				if world.props.has(near) and near != tile:
					report.problems.append("%s at %s touches something" % [definition.id, tile])
	for tile: Vector2i in dressing.houses:
		areas.append(Rect2i(tile, Vector2i(2, 2)))
	report.counts[&"houses"] = dressing.houses.size()
	report.counts[&"yards"] = dressing.yards.size()
	report.counts[&"railways"] = dressing.railways.size()
	report.solid_land = float(solid) / tiles.size()
	# Broken ones count, those that are gone don't.
	var planned: Array[int] = [0, 0]
	var broken: Array[int] = [0, 0]
	for y: int in world.size.y / Grid.CHUNK_SIZE:
		for x: int in world.size.x / Grid.CHUNK_SIZE:
			var chunk := Vector2i(x, y)
			var paved: Dictionary[Vector2i, int] = world.get_roads_in(chunk)
			for tile: Vector2i in Grid.get_footprint_tiles(Grid.get_chunk_area(chunk)) if not paved.is_empty() else ([] as Array[Vector2i]):
				if dressing.was_road(tile):
					var kind: int = int(world.get_region(tile).id == &"ash")
					planned[kind] += 1
					broken[kind] += int(paved.get(tile, 32) >= 32)
					if plants.has(tile):
						report.problems.append("a plant on the road at %s" % tile)
	report.broken_elsewhere = float(broken[0]) / maxi(planned[0], 1)
	report.broken_in_ash = float(broken[1]) / maxi(planned[1], 1)
	for road: WorldDressing.Road in dressing.roads:
		areas.append(road.area)
		var last: Vector2i = road.area.end - Vector2i.ONE
		report.road_distance = minf(report.road_distance, world.start_tile.distance_to(world.start_tile.clamp(road.area.position, last)))
	var ruins: int = 0
	for tile: Vector2i in world.ruins:
		if not world.ruins[tile].is_small:
			ruins += 1
			var area := Rect2i(tile, world.ruins[tile].footprint)
			report.linked_ruins += float(dressing.roads.any(func(road: WorldDressing.Road) -> bool: return PathFinder.get_gap(area, road.area) <= 4))
	report.linked_ruins /= ruins
	var near_people := PackedByteArray()
	near_people.resize(tiles.size())
	for area: Rect2i in areas:
		var around: Rect2i = area.grow(NEAR_PEOPLE).intersection(Rect2i(Vector2i.ZERO, world.size))
		for y: int in range(around.position.y, around.end.y):
			for x: int in range(around.position.x, around.end.x):
				near_people[y * world.size.x + x] = 1
	report.open_land = float(near_people.count(0)) / tiles.size()


func _examine_patches(world: GeneratedWorld, tiles: PackedByteArray, report: Report) -> void:
	var near := Vector3.ZERO
	var far := Vector3.ZERO
	for patch: Rect2i in world.patches:
		var deposit: DepositDefinition = DepositCatalog.get_all()[world.patches[patch]]
		var center: Vector2i = patch.get_center()
		var distance: float = center.distance_to(world.start_tile)
		var id: StringName = &"rich" if deposit.drill_speed > 1.0 else deposit.id
		report.distances[id] = minf(report.distances.get(id, INF), distance)
		var measured := Vector3(patch.get_area(), float(deposit.drill_speed > 1.0), 1.0)
		if distance < 100.0:
			near += measured
		elif distance > 200.0:
			far += measured
		if deposit.id == &"copper" and world.get_region(center).id == &"ash":
			report.problems.append("copper in the ash at %s" % patch)
		var drill_places: int = 0
		for tile: Vector2i in Grid.get_footprint_tiles(patch):
			drill_places += int(world.get_deposit_under(Rect2i(tile, Vector2i(2, 2))) == deposit)
			if world.get_deposit_index(tile) >= 0 and tiles[tile.y * world.size.x + tile.x] != 2:
				report.problems.append("%s at %s can't be reached" % [deposit.id, tile])
		if drill_places < 9:
			report.problems.append("no space for drills on %s" % patch)
	for id: StringName in [&"iron", &"coal", &"copper", &"rich"]:
		if not report.distances.has(id):
			report.problems.append("no %s" % id)
			report.distances[id] = INF
	report.near_area = near.x / near.z
	report.near_rich = near.y / near.z
	report.far_area = far.x / far.z
	report.far_rich = far.y / far.z


func _flood(tiles: PackedByteArray, width: int, start: Vector2i) -> void:
	var queue := PackedInt32Array([start.y * width + start.x])
	tiles[queue[0]] = 2
	var from: int = 0
	while from < queue.size():
		var index: int = queue[from]
		from += 1
		var x: int = index % width
		if x > 0 and tiles[index - 1] == 0:
			tiles[index - 1] = 2
			queue.append(index - 1)
		if x < width - 1 and tiles[index + 1] == 0:
			tiles[index + 1] = 2
			queue.append(index + 1)
		if index >= width and tiles[index - width] == 0:
			tiles[index - width] = 2
			queue.append(index - width)
		if index + width < tiles.size() and tiles[index + width] == 0:
			tiles[index + width] = 2
			queue.append(index + width)


## Whether the player can stand beside an area.
func _is_reached(tiles: PackedByteArray, width: int, area: Rect2i) -> bool:
	for tile: Vector2i in Grid.get_footprint_tiles(area.grow(1).intersection(Rect2i(0, 0, width, width))):
		if tiles[tile.y * width + tile.x] == 2:
			return true
	return false


## Only counts and measures, so it is quick.
func _test_patches() -> void:
	var bad: Array[String] = []
	var totals: Array[int] = []
	var copper: Array[int] = []
	var far_copper: Array[int] = []
	var in_dirt: int = 0
	var least_gap: float = INF
	for world_seed: int in PATCH_SEED_COUNT:
		var world: GeneratedWorld = GeneratedWorld.create(world_seed)
		var areas: Dictionary[StringName, Array] = {}
		var angles: Array[float] = []
		for patch: Rect2i in world.patches:
			var deposit: DepositDefinition = DepositCatalog.get_all()[world.patches[patch]]
			for other: Rect2i in areas.get_or_add(deposit.item_id, []):
				var between: Vector2i = (patch.position - other.end).max(other.position - patch.end).max(Vector2i.ZERO)
				least_gap = minf(least_gap, between.length())
				if between.length() < 12.0:
					bad.append("seed %d: %s and %s are too close" % [world_seed, patch, other])
			areas[deposit.item_id].append(patch)
			if deposit.id != &"copper":
				continue
			in_dirt += int(world.get_region(patch.get_center()).id == &"dirt")
			var offset: Vector2i = patch.get_center() - world.start_tile
			if offset.length() > 150.0 and mini(patch.size.x, patch.size.y) >= 11:
				angles.append(Vector2(offset).angle())
		totals.append(world.patches.size())
		copper.append(areas[&"copper_ore"].size())
		far_copper.append(angles.size())
		if copper.back() < 8:
			bad.append("seed %d: only %d copper patches" % [world_seed, copper.back()])
		# One in every direction: no half of the map is without.
		angles.sort()
		for index: int in angles.size():
			if fposmod(angles[(index + 1) % angles.size()] - angles[index], TAU) > deg_to_rad(135.0):
				bad.append("seed %d: large copper only on one side" % world_seed)
		if angles.size() < 4:
			bad.append("seed %d: only %d large copper patches" % [world_seed, angles.size()])
	print("      %d to %d patches, %d to %d of copper, %d to %d large and far, %d of all in dirt, same ore at least %.1f tiles apart" % [
		totals.min(), totals.max(), copper.min(), copper.max(), far_copper.min(), far_copper.max(), in_dirt, least_gap])
	_expect(bad.is_empty(), "%d seeds: enough copper on all sides, and the same ore never close together %s" % [PATCH_SEED_COUNT, bad.slice(0, 10)])


## Chunks give the same whether they are made first, last or alone.
func _test_order() -> void:
	var chunks: Array[Vector2i] = Grid.get_footprint_tiles(Rect2i(4, 5, 5, 4))
	var forward: GeneratedWorld = GeneratedWorld.create(77)
	var texts: Dictionary[Vector2i, String] = {}
	for chunk: Vector2i in chunks:
		texts[chunk] = _describe_chunk(forward, chunk)
	var backward: GeneratedWorld = GeneratedWorld.create(77)
	var is_same: bool = true
	chunks.reverse()
	for chunk: Vector2i in chunks:
		is_same = is_same and _describe_chunk(backward, chunk) == texts[chunk]
	_expect(is_same, "chunks are the same in the opposite order")
	is_same = true
	for chunk: Vector2i in [Vector2i(4, 5), Vector2i(6, 7), Vector2i(8, 8)]:
		var alone: GeneratedWorld = GeneratedWorld.create(77)
		is_same = is_same and _describe_chunk(alone, chunk) == texts[chunk] and alone._chunks.size() == 1
	_expect(is_same, "and without any others")


func _describe_chunk(world: GeneratedWorld, chunk: Vector2i) -> String:
	var made: GeneratedWorld.Chunk = world._get_chunk(chunk)
	var text: String = "%s %s %s" % [made.regions.hex_encode(), made.deposits.hex_encode(), made.gatherables]
	return text if world.dressing == null else "%s %s %s" % [text, made.roads, made.details]


## All patches and ruins, and some chunks at the start and elsewhere.
func _get_fingerprint(world: GeneratedWorld) -> String:
	var parts := PackedStringArray([str(world.patches)])
	for tile: Vector2i in world.ruins:
		parts.append("%s %s" % [tile, world.ruins[tile].id])
	if world.dressing != null:
		parts.append(str(world.props))
	if not world.radiation.is_empty():
		parts.append(str(world.radiation))
	for chunk: Vector2i in [Vector2i(0, 0), Vector2i(7, 7), Vector2i(8, 8), Vector2i(9, 7), Vector2i(3, 12), Vector2i(15, 15)]:
		parts.append(_describe_chunk(world, chunk))
	return "\n".join(parts).sha256_text()


func _test_same_forever() -> void:
	for world_seed: int in FINGERPRINTS:
		var found: String = _get_fingerprint(GeneratedWorld.create(world_seed))
		_expect(found == FINGERPRINTS[world_seed], "seed %d: the same world as ever (%s)" % [world_seed, found])
	for world_seed: int in DRESSED_FINGERPRINTS:
		var world := GeneratedWorld.new(Vector2i(512, 512), world_seed, WorldData.DRESSED)
		_expect(_get_fingerprint(world) == DRESSED_FINGERPRINTS[world_seed] and world.radiation.is_empty(), "seed %d: and without radiation for older saves" % world_seed)
	for world_seed: int in BARE_FINGERPRINTS:
		var world := GeneratedWorld.new(Vector2i(512, 512), world_seed, WorldData.GENERATED)
		_expect(_get_fingerprint(world) == BARE_FINGERPRINTS[world_seed] and world.props.is_empty(), "seed %d: and without roads for older saves" % world_seed)


## What can be built on, how fast people are, and what hurts.
func _test_dressing_rules() -> void:
	var simulation := Simulation.new(GeneratedWorld.create(5))
	var world: GeneratedWorld = simulation.world_data
	simulation.free_building = true
	simulation.exploration.reveal(world.start_tile, 512)
	var storage: BuildingDefinition = BuildingCatalog.find(&"storage")
	var road: Vector2i = Vector2i.ZERO
	var decal: Vector2i = Vector2i.ZERO
	var rail: Vector2i = Vector2i.ZERO
	for y: int in 16:
		for x: int in 16:
			for tile: Vector2i in world.get_roads_in(Vector2i(x, y)):
				if simulation.props.get_at(tile) == null:
					road = tile
			for tile: Vector2i in world.get_details_in(Vector2i(x, y)):
				if world.has_railway(tile):
					rail = tile
				elif not world.has_road(tile):
					decal = tile
	for tile: Vector2i in [road, decal, rail]:
		_expect(simulation.can_place(storage, tile) and not simulation.is_solid(tile), "roads, decals and rails can be built and walked on: %s" % tile)
	simulation.player_position = Vector2(road) + Vector2(0.5, 0.5)
	_expect(is_equal_approx(simulation.get_walk_speed(), 1.2), "20% faster on a road")
	simulation.place_building(storage, road, 0)
	_expect(simulation.get_walk_speed() == 1.0, "but not where something was built on it")
	var is_solid: bool = true
	for tile: Vector2i in world.props:
		for covered: Vector2i in Grid.get_footprint_tiles(simulation.props.get_at(tile).get_footprint()):
			is_solid = is_solid and simulation.is_solid(covered) and simulation.path_finder.is_closed(covered) and not simulation.can_place(storage, covered)
	_expect(is_solid, "every prop is solid for all and can't be built on")
	var toxic: PropData.Prop = null
	for tile: Vector2i in world.props:
		if simulation.props.get_at(tile).definition.id == &"toxic_barrels":
			toxic = simulation.props.get_at(tile)
	simulation.player_position = Vector2(toxic.tile) + Vector2(-1.0, 0.5)
	_run_ticks(simulation, 50)
	_expect(absf(simulation.survival.get_value(Survival.Need.HEALTH) - 90.0) < 1.0, "toxic barrels take 2 health per second: %.1f left" % simulation.survival.get_value(Survival.Need.HEALTH))
	simulation.player_position = Vector2(toxic.tile) + Vector2(-2.0, 0.5)
	var health: float = simulation.survival.get_value(Survival.Need.HEALTH)
	_run_ticks(simulation, 20)
	_expect(simulation.survival.get_value(Survival.Need.HEALTH) >= health, "but not from farther away")


## Every kind, with what it gives, and saves without them.
func _test_dismantling() -> void:
	var simulation := Simulation.new(GeneratedWorld.create(5))
	var kinds: Dictionary[StringName, bool] = {}
	var places: Array[Vector2i] = []
	for tile: Vector2i in simulation.world_data.props:
		var prop: PropData.Prop = simulation.props.get_at(tile)
		if prop == null or kinds.has(prop.definition.id):
			continue
		kinds[prop.definition.id] = true
		if prop.definition.can_be_repaired():
			continue
		places.append(tile)
		var area: Rect2i = prop.get_footprint()
		var beside: Vector2i = area.position
		for near: Vector2i in Grid.get_footprint_tiles(area.grow(1)):
			if PathFinder.is_beside(near, area) and not simulation.is_solid(near) and simulation.props.get_harmful_at(Vector2(near) + Vector2(0.5, 0.5)) == null:
				beside = near
		var before: Dictionary[StringName, int] = {}
		for item: ItemDefinition in ItemCatalog.get_all():
			before[item.id] = simulation.player_inventory.get_count(item.id)
		# Nothing else is nearer than right at the middle of its edge.
		simulation.player_position = (Vector2(beside) + Vector2(0.5, 0.5)).clamp(Vector2(area.position) - Vector2(0.1, 0.1), Vector2(area.end) + Vector2(0.1, 0.1))
		simulation.is_gathering = true
		var ticks: int = 0
		while simulation.props.get_at(tile) != null and ticks < 400:
			simulation.survival.set_all(100)
			simulation.tick()
			ticks += 1
		simulation.is_gathering = false
		_run_ticks(simulation, 1)
		var is_paid: bool = prop.definition.items.keys().all(func(id: StringName) -> bool:
			return id in [&"scrap", &"wood", &"steel", &"cloth"] and simulation.player_inventory.get_count(id) == before[id] + prop.definition.items[id])
		_expect(is_paid and ticks <= prop.definition.seconds * 10 + 10 and not simulation.is_solid(tile), "%s gives %s in %.1f s" % [prop.definition.display_name, prop.definition.items, ticks / 10.0])
	_expect(kinds.size() == PropCatalog.get_all().size(), "all %d kinds" % kinds.size())
	_expect(simulation.progress.has_counted(ObjectiveProgress.get_gathered_key(&"scrap")), "it counts as gathering")
	_run_ticks(simulation, 3200)
	_expect(places.all(func(tile: Vector2i) -> bool: return simulation.props.get_at(tile) == null), "none return")
	SaveManager.save_game(simulation, SAVE_PATH)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_expect(saved["removed_props"].size() == places.size(), "saves only hold those that are gone")
	for world: GeneratedWorld in [GeneratedWorld.create(5), GeneratedWorld.create(6)]:
		var loaded := Simulation.new(world)
		_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "and load over world %d" % world.world_seed)
		_expect(places.all(func(tile: Vector2i) -> bool: return not loaded.is_solid(tile)) and loaded.props._by_tile.size() == simulation.props._by_tile.size(), "with the same props")
	var running := Simulation.new(GeneratedWorld.create(5))
	var text: String = _to_text(running)
	var other: Vector2i = running.world_data.props.keys().filter(func(tile: Vector2i) -> bool: return not places.has(tile))[0]
	var damages: Dictionary[String, Callable] = {
		"no list": func(contents: Dictionary) -> void: contents.erase("removed_props"),
		"a prop that isn't there": func(contents: Dictionary) -> void: contents["removed_props"][0] = [256.0, 256.0],
		"one twice": func(contents: Dictionary) -> void: contents["removed_props"].append(contents["removed_props"][0]),
		"half a place": func(contents: Dictionary) -> void: contents["removed_props"][0] = [3.5, 2.0],
		"a building on one": func(contents: Dictionary) -> void:
			var building: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/save_v23_generated.json"))["buildings"][0]
			building["id"] = 1.0
			building["x"] = float(other.x)
			building["y"] = float(other.y)
			contents["buildings"] = [building],
	}
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_expect(not running.load_dictionary(contents) and _to_text(running) == text, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(SAVE_PATH)


## Games from before there were roads keep their world.
func _test_bare_worlds() -> void:
	for save: String in ["save_v18_generated", "save_v20_generated", "save_v21_generated", "save_v22_generated", "save_v23_generated"]:
		var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/%s.json" % save))
		var simulation := Simulation.new(GeneratedWorld.create(int(old["world"]["seed"])))
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads over the same seed with roads" % save)
		var world: WorldData = simulation.world_data
		var chunk: Vector2i = Grid.tile_to_chunk(world.start_tile)
		_expect(world.generator == WorldData.GENERATED and world.props.is_empty() and world.get_roads_in(chunk).is_empty() and world.get_details_in(chunk).is_empty(), "without roads or props")
		_expect(world.ruins.values().all(func(ruin: RuinDefinition) -> bool: return not ruin.is_small), "or houses")
		SaveManager.save_game(simulation, SAVE_PATH)
		var again := Simulation.new(WorldData.new())
		_expect(SaveManager.load_game(again, SAVE_PATH) == OK and _to_text(again) == _to_text(simulation) and again.world_data.generator == WorldData.GENERATED, "and stays so when saved again")
	DirAccess.remove_absolute(SAVE_PATH)


## Regions, patches and ruins, not only plants.
func _test_differences() -> void:
	var worlds: Array[GeneratedWorld] = []
	for world_seed: int in 12:
		worlds.append(GeneratedWorld.create(world_seed))
	var most_alike: float = 0.0
	var shared_places: int = 0
	for first: int in worlds.size():
		for second: int in first:
			var same: int = 0
			var count: int = 0
			for y: int in range(0, 512, 8):
				for x: int in range(0, 512, 8):
					count += 1
					same += int(worlds[first]._find_region(Vector2i(x, y)) == worlds[second]._find_region(Vector2i(x, y)))
			most_alike = maxf(most_alike, float(same) / count)
			for patch: Rect2i in worlds[first].patches:
				shared_places += int(worlds[second].patches.has(patch))
			for tile: Vector2i in worlds[first].ruins:
				shared_places += int(worlds[second].ruins.has(tile))
	_expect(most_alike < 0.6, "the regions of two worlds agree on at most %d%% of the map" % (most_alike * 100.0))
	_expect(shared_places <= 2, "%d of all patches and ruins are at the same place in two of 12 worlds" % shared_places)


## The quick search must give what looking at every tile does.
func _test_free_tile() -> void:
	var simulation := Simulation.new(WorldData.new())
	var random := RandomNumberGenerator.new()
	random.seed = 5
	simulation.exploration.reveal(WorldData.START_TILE, 200)
	simulation.free_building = true
	for x: int in range(70, 92, 2):
		for y: int in range(70, 92, 2):
			simulation.place_building(BuildingCatalog.find(&"smelter"), Vector2i(x, y), 0)
	var is_same: bool = true
	for attempt: int in 25:
		var near := Vector2(random.randf_range(0.0, 128.0), random.randf_range(0.0, 128.0))
		if attempt < 12:
			near = Vector2(random.randf_range(70.0, 92.0), random.randf_range(70.0, 92.0))
		var best := Vector2i.ZERO
		var best_distance: float = INF
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(0, 0, 128, 128)):
			var distance: float = near.distance_squared_to(Vector2(tile) + Vector2(0.5, 0.5))
			if distance < best_distance and not simulation.is_solid(tile):
				best = tile
				best_distance = distance
		is_same = is_same and simulation.find_free_tile(near) == best
	_expect(is_same, "the nearest free tile is found")


func _test_saves() -> void:
	var simulation := Simulation.new(GeneratedWorld.create(42))
	var start := Vector2(simulation.world_data.start_tile)
	_expect(simulation.player_position == start + Vector2(0.5, 0.5) and start == Vector2(256.0, 256.0), "the player starts in the middle")
	var ruin: RuinData.Ruin = simulation.ruins.get_all()[0]
	simulation.is_gathering = true
	simulation.player_position = Vector2(ruin.tile) + Vector2(ruin.definition.footprint.x / 2.0, ruin.definition.footprint.y + 0.5)
	_run_ticks(simulation, 60)
	_expect(ruin.is_searched, "a ruin can be searched")
	for plant: GatherableData.Gatherable in simulation.gatherables.get_layout_in(Vector2i(8, 8)).slice(0, 3):
		simulation.player_position = Vector2(plant.tile) + Vector2(0.5, 1.5)
		_run_ticks(simulation, 30)
	simulation.free_building = true
	simulation.place_building(BuildingCatalog.find(&"storage"), simulation.world_data.start_tile, 0)
	simulation.free_building = false
	simulation.is_gathering = false
	SaveManager.save_game(simulation, SAVE_PATH)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_expect(saved["world"] == {"generator": 4.0, "width": 512.0, "height": 512.0, "seed": 42.0}, "saves the seed: %s" % saved["world"])
	_expect(saved["ruins"].size() == 1 and saved["explored"].size() < 16 and saved["gatherables"].size() in range(1, 10), "and only what was changed or visited")
	_expect(simulation.world_data._chunks.size() < 20, "only %d of 256 chunks were made" % simulation.world_data._chunks.size())
	for world: WorldData in [simulation.world_data, WorldData.new(), GeneratedWorld.create(42), GeneratedWorld.create(43)]:
		var loaded := Simulation.new(world)
		_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "loads over a game in world %d of kind %d" % [world.world_seed, world.generator])
	var loaded := Simulation.new(GeneratedWorld.create(1))
	SaveManager.load_game(loaded, SAVE_PATH)
	_run_ticks(loaded, 3100)
	_run_ticks(simulation, 3100)
	_expect(_to_text(loaded) == _to_text(simulation) and loaded.gatherables.to_array().is_empty(), "and goes on the same way, until all has grown back")
	_expect(SaveManager.load_game(loaded, "res://tests/data/save_v16.json") == OK and not loaded.world_data.is_generated() and loaded.ruins.get_all().size() == 8, "an older game loads over it with its own world")
	_expect(SaveManager.load_game(loaded, "res://tests/data/save_v18_generated.json") == OK and loaded.world_data.world_seed == 7, "version 18 loads in its generated world")
	_expect(loaded.buildings.get_all().size() == 3 and loaded.ruins.get_searched_count() == 1 and loaded.markers.get_all().is_empty(), "with its shelters and its searched ruin, and no markers")
	var before: String = _to_text(loaded)
	var damages: Dictionary[String, Callable] = {
		"an unknown generator": func(contents: Dictionary) -> void: contents["world"]["generator"] = 5.0,
		"no generator": func(contents: Dictionary) -> void: contents["world"].erase("generator"),
		"a ruin that isn't there": func(contents: Dictionary) -> void: contents["ruins"][0]["x"] += 3.0,
		"another ruin there": func(contents: Dictionary) -> void: contents["ruins"][0]["id"] = "nothing",
		"a building on a ruin": func(contents: Dictionary) -> void:
			contents["buildings"][0]["x"] = contents["ruins"][0]["x"]
			contents["buildings"][0]["y"] = contents["ruins"][0]["y"],
	}
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(contents))
		file.close()
		_expect(SaveManager.load_game(loaded, SAVE_PATH) == ERR_FILE_CORRUPT and _to_text(loaded) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(SAVE_PATH)


func _test_in_game() -> void:
	var started: int = Time.get_ticks_msec()
	var main: Node = MainMenu.create_game(GeneratedWorld.create(123456))
	root.add_child(main)
	await _wait(2)
	var seconds: float = (Time.get_ticks_msec() - started) / 1000.0
	_expect(seconds < 3.0, "a new game starts in %.2f s" % seconds)
	var simulation: Simulation = (main.get_node("SimulationRunner") as SimulationRunner).simulation
	var player: Player = main.get_node("Entities/Player")
	var world_manager: WorldManager = main.get_node("WorldManager")
	var ruins: RuinManager = main.get_node("RuinManager")
	_expect(simulation.player_position.distance_to(Vector2(256.5, 256.5)) < 0.1 and world_manager.is_chunk_loaded(Vector2i(8, 8)), "the player stands at the start")
	_expect(ruins._views.size() == simulation.ruins.get_all().size(), "every ruin has its view")
	var ruin: RuinData.Ruin = simulation.ruins.get_all()[0]
	_expect(not ruins._views[ruin].visible, "in the dark")
	var slowest: int = 0
	# Straight on through ten chunks.
	for step: int in 160:
		player.move_to(Vector2(256.5 + step, 256.5))
		var frame: int = Time.get_ticks_msec()
		await _wait(1)
		slowest = maxi(slowest, Time.get_ticks_msec() - frame)
	print("      slowest frame while new chunks appear: %d ms" % slowest)
	player.move_to(Vector2(ruin.tile) + Vector2(1.0, 2.6))
	await _wait(3)
	_expect(ruins._views[ruin].visible, "and appears when the player gets there")
	var manager: BuildingManager = main.get_node("BuildingManager")
	await _test_props_in_game(main)
	_expect(manager.load_game("res://tests/data/save_v16.json") == OK and ruins._views.size() == 8, "loading an older game shows its ruins")
	await _wait(3)
	var other := Simulation.new(GeneratedWorld.create(9))
	SaveManager.save_game(other, SAVE_PATH)
	_expect(manager.load_game(SAVE_PATH) == OK and ruins._views.size() == other.ruins.get_all().size(), "and a newer one all of its own")
	await _wait(3)
	_expect(world_manager.get_loaded_chunks().all(simulation.world_data.has_chunk) and world_manager.is_chunk_loaded(Vector2i(8, 8)), "with the right chunks")
	main.free()
	DirAccess.remove_absolute(SAVE_PATH)


## The pictures of props come and go with their chunks, and fences close up.
func _test_props_in_game(main: Node) -> void:
	var simulation: Simulation = (main.get_node("SimulationRunner") as SimulationRunner).simulation
	var player: Player = main.get_node("Entities/Player")
	var props: PropManager = main.get_node("PropManager")
	var panel: SurvivalPanel = main.get_node("Interface/SurvivalPanel")
	var fence: PropData.Prop = null
	for tile: Vector2i in simulation.world_data.props:
		var prop: PropData.Prop = simulation.props.get_at(tile)
		if prop.definition.sheet_rows > 0 and simulation.props.get_neighbors(prop) == 5:
			fence = prop
	player.move_to(Vector2(fence.tile) + Vector2(0.5, 1.4))
	await _wait(15)
	_expect(props._views.has(fence) and props._views[fence].visible and props._views[fence]._sprite.frame_coords == Vector2i(5, fence.damage), "a fence shows its neighbors")
	_expect(props._views.size() < 700, "%d of %d props have views" % [props._views.size(), simulation.world_data.props.size()])
	var next: PropData.Prop = simulation.props.get_at(fence.tile + Vector2i.RIGHT)
	var target: PropData.Prop = simulation.gathering.get_target_prop()
	_expect(target != null and panel._message.begins_with("Hold E to dismantle the"), "says so: %s" % panel._message)
	Input.action_press("gather")
	for index: int in 200:
		if simulation.props.get_at(target.tile) != target:
			break
		await _wait(1)
	_expect(not props._views.has(target) and simulation.props.get_at(target.tile) == null, "holding E dismantles it")
	Input.action_release("gather")
	await _wait(2)
	simulation.props.remove(next) if simulation.props.get_at(next.tile) == next else null
	await _wait(1)
	_expect(simulation.props.get_at(fence.tile) == null or props._views[fence]._sprite.frame_coords.x & 1 == 0, "and the fence ends there")


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
