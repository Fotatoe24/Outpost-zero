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
	1: "82a290d653b84c37f12b500fe4573ed0804a32186a24e4f7dfba30fab3e2c9d9",
	2: "e350bf2eeb57e8062755766bbd6422ab31b4ae9434fa164545597d29ea9eef07",
	3: "e85ee500bdebb90e7bb070552c52dfc323ca16ed3f83e2b421595d874488dce7",
}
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
		_test_free_tile()
		_test_saves()
		await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_seeds() -> void:
	# Loaded before several threads need them at once.
	GeneratedWorld.create(0).get_region(Vector2i.ZERO)
	_reports.resize(_seed_count)
	var started: int = Time.get_ticks_msec()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_examine, _seed_count))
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
	for tile: Vector2i in world.ruins:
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
	_flood(tiles, width, world.start_tile)
	_examine_patches(world, tiles, report)
	for tile: Vector2i in plants:
		if not _is_reached(tiles, width, Rect2i(tile, Vector2i.ONE)):
			report.problems.append("plant at %s can't be reached" % tile)
	for tile: Vector2i in world.ruins:
		if not _is_reached(tiles, width, Rect2i(tile, world.ruins[tile].footprint)):
			report.problems.append("ruin at %s can't be reached" % tile)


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
	return "%s %s %s" % [made.regions.hex_encode(), made.deposits.hex_encode(), made.gatherables]


## All patches and ruins, and some chunks at the start and elsewhere.
func _get_fingerprint(world: GeneratedWorld) -> String:
	var parts := PackedStringArray([str(world.patches)])
	for tile: Vector2i in world.ruins:
		parts.append("%s %s" % [tile, world.ruins[tile].id])
	for chunk: Vector2i in [Vector2i(0, 0), Vector2i(7, 7), Vector2i(8, 8), Vector2i(9, 7), Vector2i(3, 12), Vector2i(15, 15)]:
		parts.append(_describe_chunk(world, chunk))
	return "\n".join(parts).sha256_text()


func _test_same_forever() -> void:
	for world_seed: int in FINGERPRINTS:
		var found: String = _get_fingerprint(GeneratedWorld.create(world_seed))
		_expect(found == FINGERPRINTS[world_seed], "seed %d: the same world as ever (%s)" % [world_seed, found])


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
	_expect(saved["world"] == {"generator": 2.0, "width": 512.0, "height": 512.0, "seed": 42.0}, "saves the seed: %s" % saved["world"])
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
		"an unknown generator": func(contents: Dictionary) -> void: contents["world"]["generator"] = 3.0,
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
	_expect(manager.load_game("res://tests/data/save_v16.json") == OK and ruins._views.size() == 8, "loading an older game shows its ruins")
	await _wait(3)
	var other := Simulation.new(GeneratedWorld.create(9))
	SaveManager.save_game(other, SAVE_PATH)
	_expect(manager.load_game(SAVE_PATH) == OK and ruins._views.size() == other.ruins.get_all().size(), "and a newer one all of its own")
	await _wait(3)
	_expect(world_manager.get_loaded_chunks().all(simulation.world_data.has_chunk) and world_manager.is_chunk_loaded(Vector2i(8, 8)), "with the right chunks")
	main.free()
	DirAccess.remove_absolute(SAVE_PATH)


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
