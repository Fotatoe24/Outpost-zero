extends SceneTree
## Checks gathering, costs, refunds, the Workbench and saves in the simulation,
## and that no situation leaves the player without a way on.

## Of the trees, rocks and scrap piles before berry bushes existed.
const OLDER_LAYOUT_HASH := 500857972
const SAVE_PATH := "user://test_gathering_and_costs.json"

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_layout()
	_test_gathering()
	_test_returning()
	_test_costs()
	_test_items_are_never_created()
	_test_workbench()
	_test_saves()
	_test_old_saves()
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_layout() -> void:
	var simulation := _create()
	_expect(WorldData.new().gatherables == _world_data.gatherables, "same layout every time")
	var counts: Dictionary[StringName, int] = {}
	var nearby: Dictionary[StringName, int] = {}
	var is_clear: bool = true
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		var item_id: StringName = gatherable.definition.item_id
		counts[item_id] = counts.get(item_id, 0) + 1
		var distance: Vector2i = (gatherable.tile - WorldData.START_TILE).abs()
		if maxi(distance.x, distance.y) <= 16:
			nearby[item_id] = nearby.get(item_id, 0) + gatherable.definition.amount
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(gatherable.tile, Vector2i.ONE).grow(2)):
			if WorldData.PATCHES.keys().any(func(patch: Rect2i) -> bool: return patch.has_point(tile)):
				is_clear = false
		is_clear = is_clear and maxi(distance.x, distance.y) > 6
	print("      on the map: %s, items within 16 tiles: %s" % [counts, nearby])
	_expect(nearby.get(&"food", 0) >= 12, "berries near the start")
	# Saves refer to tiles, so adding new types must never move the older ones.
	var older: Array[String] = []
	for tile: Vector2i in _world_data.gatherables:
		if _world_data.gatherables[tile].x < 3 and not _world_data.added_gatherables.has(tile):
			older.append("%s%s" % [tile, _world_data.gatherables[tile].x])
	older.sort()
	_expect(older.size() == 624 and hash(older) == OLDER_LAYOUT_HASH, "older ones are where they were (%d)" % hash(older))
	_expect(is_clear, "start area and deposits are clear")
	_expect(
		nearby.get(&"wood", 0) >= 20 and nearby.get(&"stone", 0) >= 35 and nearby.get(&"scrap", 0) >= 15,
		"enough for a first drill near the start"
	)
	var reached: Dictionary[Vector2i, bool] = {WorldData.START_TILE: true}
	var queue: Array[Vector2i] = [WorldData.START_TILE]
	while not queue.is_empty():
		var tile: Vector2i = queue.pop_back()
		for step: Vector2i in Grid.DIRECTIONS:
			var next: Vector2i = tile + step
			if _world_data.has_tile(next) and not reached.has(next) and not simulation.is_solid(next):
				reached[next] = true
				queue.append(next)
	var open_tiles: int = _world_data.size.x * _world_data.size.y - simulation.gatherables.get_all().size()
	for ruin: RuinDefinition in RuinCatalog.get_all():
		open_tiles -= ruin.footprint.x * ruin.footprint.y
	_expect(reached.size() == open_tiles, "every open tile can be reached on foot")


func _test_gathering() -> void:
	for definition: GatherableDefinition in GatherableCatalog.get_all():
		var simulation := _create()
		var gatherable: GatherableData.Gatherable = _find(simulation, definition.id)
		_stand_next_to(simulation, gatherable.tile)
		simulation.is_gathering = true
		_run_ticks(simulation, 4)
		_expect(simulation.player_inventory.get_total() == 0, "%s: nothing after 0.4 s" % definition.id)
		_run_ticks(simulation, 1)
		_expect(simulation.player_inventory.get_count(definition.item_id) == 1, "%s: 1 item after 0.5 s" % definition.id)
		_run_ticks(simulation, 3)
		simulation.is_gathering = false
		_run_ticks(simulation, 1)
		simulation.is_gathering = true
		_run_ticks(simulation, 4)
		_expect(simulation.player_inventory.get_total() == 1, "%s: letting go starts the item over" % definition.id)
		_run_ticks(simulation, 100)
		var expected: int = {&"tree": 5, &"rock": 5, &"scrap_pile": 4, &"berry_bush": 3}[definition.id]
		_expect(simulation.player_inventory.get_total() == expected, "%s: gives %d" % [definition.id, expected])
		var storage: BuildingDefinition = BuildingCatalog.find(&"storage")
		_expect(not simulation.is_solid(gatherable.tile), "%s: empty one doesn't block walking" % definition.id)
		_expect(simulation.can_place(storage, gatherable.tile), "%s: or building" % definition.id)
		var full: GatherableData.Gatherable = _find(simulation, definition.id)
		_expect(
			simulation.is_solid(full.tile) and not simulation.can_place(storage, full.tile),
			"%s: full one blocks both" % definition.id
		)
	for patch: Rect2i in WorldData.PATCHES:
		var simulation := _create()
		simulation.player_position = Vector2(patch.get_center()) + Vector2(0.5, 0.5)
		simulation.is_gathering = true
		_run_ticks(simulation, 14)
		var early: int = simulation.player_inventory.get_total()
		_run_ticks(simulation, 136)
		var item_id: StringName = DepositCatalog.get_all()[WorldData.PATCHES[patch]].item_id
		_expect(early == 0 and simulation.player_inventory.get_count(item_id) == 10, "%s: 1 per 1.5 s by hand" % item_id)


func _test_returning() -> void:
	var simulation := _create()
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		simulation.gatherables.clear(gatherable.tile)
	var all: Array[GatherableData.Gatherable] = simulation.gatherables.get_all()
	simulation.player_position = Vector2(all[0].tile) + Vector2(0.5, 0.5)
	simulation.buildings.place(BuildingCatalog.find(&"storage"), all[1].tile, 0)
	_run_ticks(simulation, 2999)
	_expect(all.all(func(one: GatherableData.Gatherable) -> bool: return one.is_empty()), "all still empty before 5 minutes")
	_run_ticks(simulation, 1)
	var empty: Array[GatherableData.Gatherable] = all.filter(
		func(one: GatherableData.Gatherable) -> bool: return one.remaining < one.definition.amount
	)
	_expect(empty.size() == 2, "all full after 5 minutes, except under the player and a building")
	simulation.player_position += Vector2(1.0, 0.0)
	_run_ticks(simulation, 1)
	_expect(not all[0].is_empty(), "returns when the player steps off")
	simulation.remove_building(1)
	_run_ticks(simulation, 2999)
	_expect(all[1].is_empty(), "waits 5 minutes after the building is removed")
	_run_ticks(simulation, 1)
	_expect(not all[1].is_empty(), "then returns")


func _test_costs() -> void:
	var expected: Dictionary[StringName, Dictionary] = {
		&"workbench": {&"wood": 20},
		&"storage": {&"wood": 10, &"scrap": 5},
		&"generator": {&"stone": 10, &"scrap": 10},
		&"smelter": {&"stone": 20, &"scrap": 5},
		&"conveyor": {&"scrap": 1},
		&"assembler": {&"stone": 20, &"iron_ingot": 20, &"mechanical_component": 5},
		&"drill": {&"mechanical_component": 3, &"stone": 5},
		&"campfire": {&"wood": 10, &"stone": 5},
		&"water_collector": {&"wood": 10, &"scrap": 5},
		&"shelter": {&"wood": 40, &"stone": 20, &"scrap": 10},
		&"farm": {&"wood": 20, &"stone": 10},
		&"woodcutter": {&"stone": 10, &"scrap": 10, &"mechanical_component": 2},
		&"water_purifier": {&"stone": 10, &"scrap": 5, &"mechanical_component": 1},
		&"research_station": {&"stone": 30, &"scrap": 10, &"mechanical_component": 5},
		&"power_pole": {&"wood": 5, &"scrap": 5, &"mechanical_component": 1},
		&"solar_panel": {&"scrap": 20, &"iron_ingot": 10, &"mechanical_component": 5},
		&"battery": {&"scrap": 10, &"iron_ingot": 10, &"mechanical_component": 4},
		&"fast_conveyor": {&"steel": 1},
		&"fast_splitter": {&"steel": 5, &"mechanical_component": 2},
		&"advanced_generator": {&"stone": 40, &"steel": 20, &"circuit": 10},
		&"beacon": {&"mechanical_component": 30, &"steel": 50, &"circuit": 50},
		&"splitter": {&"scrap": 5, &"mechanical_component": 2},
		&"warehouse": {&"wood": 40, &"stone": 30, &"iron_ingot": 10},
		&"gun_turret": {&"iron_ingot": 15, &"mechanical_component": 4},
		&"shock_turret": {&"iron_ingot": 20, &"wire": 10, &"circuit": 3},
		&"wall": {&"stone": 5},
		&"gate": {&"stone": 5, &"iron_ingot": 2},
		&"floodlight": {&"iron_ingot": 5, &"mechanical_component": 1},
		&"repair_station": {&"iron_ingot": 20, &"mechanical_component": 8},
		&"garage": {&"stone": 40, &"steel": 30, &"mechanical_component": 10},
		&"loading_dock": {&"wood": 20, &"steel": 10, &"mechanical_component": 4},
		&"filter_splitter": {&"iron_ingot": 5, &"circuit": 2},
		&"sensor": {&"circuit": 2, &"wire": 2},
		&"kitchen": {&"stone": 30, &"iron_ingot": 10, &"mechanical_component": 4},
		&"chemistry_lab": {&"steel": 20, &"circuit": 6},
	}
	_expect(BuildingCatalog.get_all().size() == expected.size(), "every building has an expected cost")
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		var simulation := _create()
		_research_all(simulation)
		var tile := Vector2i(56, 62)
		_expect(definition.cost.recursive_equal(expected[definition.id], 1), "%s: cost" % definition.id)
		for item_id: StringName in definition.cost:
			simulation.player_inventory.add(item_id, definition.cost[item_id])
		var first: StringName = definition.cost.keys()[0]
		simulation.player_inventory.remove(first, 1)
		var before: Dictionary = simulation.player_inventory.to_dictionary()
		var is_refused: bool = simulation.place_building(definition, tile, 0) == null
		_expect(is_refused and simulation.player_inventory.to_dictionary() == before, "%s: refused with 1 missing" % definition.id)
		simulation.player_inventory.add(first, 1)
		before = simulation.player_inventory.to_dictionary()
		var building: PlacedBuilding = simulation.place_building(definition, tile, 0)
		_expect(building != null and simulation.player_inventory.get_total() == 0, "%s: takes its cost" % definition.id)
		simulation.remove_building(building.id)
		_expect(simulation.player_inventory.to_dictionary().recursive_equal(before, 1), "%s: full refund" % definition.id)
		simulation.player_inventory.move_all_to(Inventory.new())
		simulation.free_building = true
		building = simulation.place_building(definition, tile, 0)
		simulation.free_building = false
		_expect(building != null, "%s: free with free building" % definition.id)
		simulation.remove_building(building.id)
		_expect(simulation.player_inventory.get_total() == 0, "%s: then refunds nothing" % definition.id)


## Builds and removes at random, switching free building on and off.
func _test_items_are_never_created() -> void:
	seed(1)
	var simulation := _create()
	_research_all(simulation)
	for item: ItemDefinition in ItemCatalog.get_all():
		simulation.player_inventory.add(item.id, 60)
	var before: Dictionary = _count_items(simulation)
	var is_same: bool = true
	var built: int = 0
	for step: int in 4000:
		simulation.free_building = randi() % 3 == 0
		var buildings: Array[PlacedBuilding] = simulation.buildings.get_all()
		if randi() % 2 == 0 and not buildings.is_empty():
			simulation.remove_building(buildings.pick_random().id)
		else:
			var definition: BuildingDefinition = BuildingCatalog.get_all().pick_random()
			var tile := Vector2i(randi_range(50, 74), randi_range(50, 74))
			var building: PlacedBuilding = simulation.place_building(definition, tile, 0)
			built += int(building != null)
			if building != null and simulation.machines.has(building.id):
				simulation.player_inventory.move_to(simulation.machines[building.id].input, &"coal", randi() % 5)
		if step % 500 == 499:
			var saved: Dictionary = JSON.parse_string(JSON.stringify(simulation.to_dictionary()))
			is_same = simulation.load_dictionary(saved) and is_same
		is_same = is_same and _count_items(simulation).recursive_equal(before, 1)
	_expect(is_same and built > 500, "%d buildings, paid and free, never create or lose items" % built)


## Everything the player has, holds in machines or would get back.
func _count_items(simulation: Simulation) -> Dictionary:
	var total := Inventory.new()
	var parts: Array[Dictionary] = [simulation.player_inventory.to_dictionary()]
	for machine: MachineState in simulation.machines.values():
		parts.append(machine.input.to_dictionary())
		if not machine.is_storage():
			parts.append(machine.output.to_dictionary())
	for building: PlacedBuilding in simulation.buildings.get_all():
		if not building.is_free:
			parts.append(building.definition.cost)
	for part: Dictionary in parts:
		for item_id: Variant in part:
			total.add(StringName(item_id), part[item_id])
	return total.to_dictionary()


func _test_workbench() -> void:
	var simulation := _create()
	simulation.free_building = true
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(&"workbench"), Vector2i(63, 63), 0)
	simulation.place_building(BuildingCatalog.find(&"conveyor"), Vector2i(62, 63), 0)
	var out: PlacedBuilding = simulation.place_building(BuildingCatalog.find(&"conveyor"), Vector2i(64, 63), 0)
	var workbench: MachineState = simulation.machines[building.id]
	_run_ticks(simulation, 700)
	_expect(workbench.status == MachineState.Status.IDLE, "workbench: idle without ingots")
	_expect(Diagnostics.get_stopped_machines(simulation).is_empty(), "workbench: idle isn't a problem")
	workbench.input.add(&"iron_ingot", 5)
	_run_ticks(simulation, 99)
	_expect(workbench.output.get_total() == 0, "workbench: nothing after 9.9 s")
	_run_ticks(simulation, 1)
	_expect(
		workbench.output.get_count(&"mechanical_component") == 1 and workbench.input.get_total() == 3,
		"workbench: 2 ingots become 1 component in 10 s, without power"
	)
	_run_ticks(simulation, 300)
	_expect(workbench.output.get_total() == 2 and workbench.input.get_total() == 1, "workbench: stops with 1 ingot left")
	_expect(simulation.belts.belts[out.id].items.is_empty(), "workbench: belts don't empty it")
	_expect(not workbench.accepts(&"iron_ingot"), "workbench: belts don't load it")


func _test_saves() -> void:
	var simulation := _create()
	var tree: GatherableData.Gatherable = _find(simulation, &"tree")
	_stand_next_to(simulation, tree.tile)
	simulation.is_gathering = true
	_run_ticks(simulation, 10)
	var rock: GatherableData.Gatherable = _find(simulation, &"rock")
	_stand_next_to(simulation, rock.tile)
	_run_ticks(simulation, 100)
	simulation.is_gathering = false
	simulation.player_inventory.add(&"scrap", 1)
	simulation.place_building(BuildingCatalog.find(&"conveyor"), Vector2i(64, 64), 0)
	simulation.free_building = true
	simulation.place_building(BuildingCatalog.find(&"conveyor"), Vector2i(65, 64), 0)
	_expect(SaveManager.save_game(simulation, SAVE_PATH) == OK, "saves")
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK, "loads")
	_expect(_to_text(loaded) == _to_text(simulation), "save: same contents")
	var loaded_rock: GatherableData.Gatherable = loaded.gatherables.get_at(rock.tile)
	_expect(loaded.gatherables.get_at(tree.tile).remaining == 3, "save: partly gathered tree")
	_expect(loaded_rock.is_empty() and loaded_rock.return_ticks == rock.return_ticks, "save: empty rock with its time")
	loaded.remove_building(2)
	_expect(loaded.player_inventory.get_count(&"scrap") == 0, "save: free building still refunds nothing")
	loaded.remove_building(1)
	_expect(loaded.player_inventory.get_count(&"scrap") == 1, "save: paid building still refunds")

	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"no gatherables": func(contents: Dictionary) -> void: contents.erase("gatherables"),
		"gatherables of wrong type": func(contents: Dictionary) -> void: contents["gatherables"] = 3.0,
		"entry of wrong type": func(contents: Dictionary) -> void: contents["gatherables"][0] = "tree",
		"negative amount": func(contents: Dictionary) -> void: contents["gatherables"][0]["remaining"] = -1.0,
		"fractional amount": func(contents: Dictionary) -> void: contents["gatherables"][0]["remaining"] = 0.5,
		"missing time": func(contents: Dictionary) -> void: contents["gatherables"][0].erase("return_ticks"),
		"same tile twice": func(contents: Dictionary) -> void: contents["gatherables"].append(contents["gatherables"][0]),
		"free of wrong type": func(contents: Dictionary) -> void: contents["buildings"][0]["free"] = "yes",
	}
	var before: String = _to_text(loaded)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_write(contents)
		var is_rejected: bool = SaveManager.load_game(loaded, SAVE_PATH) == ERR_FILE_CORRUPT
		_expect(is_rejected and _to_text(loaded) == before, "rejects %s and changes nothing" % damage)


## The file was written by the last version before gathering existed.
func _test_old_saves() -> void:
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/save_v4.json"))
	# One more building, on a tile that now has a tree.
	var tree: Vector2i = _find(_create(), &"tree").tile
	original["buildings"].append({
		"id": original["next_id"], "type": "storage", "x": float(tree.x), "y": float(tree.y), "rotation": 0.0,
	})
	original["next_id"] += 1.0
	for version: int in [4, 3, 2, 1]:
		var contents: Dictionary = original.duplicate(true)
		contents["version"] = float(version)
		if version < 4:
			contents.erase("second_ticks")
			for machine: Dictionary in contents["machines"]:
				machine.erase("history")
		if version < 3:
			contents.erase("belts")
		if version < 2:
			contents.erase("machines")
			contents.erase("player_inventory")
		_write(contents)
		var simulation := _create()
		_expect(SaveManager.load_game(simulation, SAVE_PATH) == OK, "version %d loads" % version)
		var is_same: bool = simulation.buildings.get_all().size() == original["buildings"].size()
		for entry: Dictionary in original["buildings"]:
			var building: PlacedBuilding = simulation.buildings.get_at(Vector2i(int(entry["x"]), int(entry["y"])))
			is_same = is_same and building != null and building.definition.id == StringName(entry["type"])
		_expect(is_same, "version %d: every building is there" % version)
		_expect(simulation.player_inventory.get_count(&"coal") == 20, "version %d: the player's items" % version)
		if version >= 2:
			var saved: Dictionary = JSON.parse_string(_to_text(simulation))
			var is_equal: bool = true
			for index: int in original["machines"].size():
				for key: String in ["input", "output"]:
					is_equal = is_equal and saved["machines"][index].get(key) == original["machines"][index].get(key)
			_expect(is_equal, "version %d: items in machines" % version)
		_expect(simulation.gatherables.get_at(tree).is_empty(), "version %d: no tree inside a building" % version)
		simulation.remove_building(int(original["next_id"]) - 1)
		_expect(simulation.player_inventory.get_count(&"wood") == 10, "version %d: old buildings refund" % version)


## The parts that need the scene: collision, F2, and getting out of a corner.
func _test_in_game() -> void:
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var runner: SimulationRunner = main.get_node("SimulationRunner")
	var simulation: Simulation = runner.simulation
	var player: Player = main.get_node("Entities/Player")
	var manager: BuildingManager = main.get_node("BuildingManager")
	await _wait(3)

	runner.allows_testing = false
	await _press(KEY_F2)
	_expect(not simulation.free_building, "F2 does nothing in a release build")
	runner.allows_testing = OS.is_debug_build()
	await _press(KEY_F2)
	var label: Label = main.get_node("Interface/Hud")._free_building
	_expect(simulation.free_building and label.visible, "F2 turns free building on in a debug build")

	var views: Dictionary = main.get_node("GatherableManager")._views
	var missing: int = 0
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		var chunk: Vector2i = Grid.tile_to_chunk(gatherable.tile)
		var is_shown: bool = views.has(gatherable.tile) and views[gatherable.tile].visible
		missing += int(is_shown != (manager.world_manager.is_chunk_loaded(chunk) and simulation.exploration.is_explored(gatherable.tile)))
	_expect(missing == 0 and not views.is_empty(), "shows exactly those in loaded chunks and explored places (%d)" % views.size())

	# Walk into a rock from every side.
	var rock: GatherableData.Gatherable = _find(simulation, &"rock")
	player.global_position = Grid.tile_to_screen(rock.tile + Vector2i(1, 0))
	await _wait(3)
	await _hold([KEY_A, KEY_W], 12)
	_expect(not _is_on(player, rock.tile), "a rock blocks the player")
	player.global_position = Grid.tile_to_screen(rock.tile + Vector2i(1, 0))
	await _wait(8)
	_expect(simulation.gathering.target == rock.tile, "and can be gathered from there")
	await _hold([KEY_E], 200)
	_expect(rock.is_empty() and not views[rock.tile].visible, "an empty rock disappears")
	await _hold([KEY_A, KEY_W], 12)
	_expect(_is_on(player, rock.tile), "and can be walked over")
	player.global_position = Grid.tile_to_screen(rock.tile)
	await _wait(3)
	for index: int in 3100:
		simulation.tick()
	_expect(rock.is_empty(), "it doesn't return on top of the player")

	# Loading a save in which a rock stands where the player is.
	_write_new_game(rock.tile)
	manager.load_game(SAVE_PATH)
	_expect(not rock.is_empty() and not player.overlaps_footprint(Rect2i(rock.tile, Vector2i.ONE)), "loading moves the player off a rock")

	# Boxed in by buildings on all sides, with nothing in the inventory.
	var home := Vector2i(64, 64)
	player.global_position = Grid.tile_to_screen(home)
	await _wait(3)
	var ring: Array[Vector2i] = []
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(home, Vector2i.ONE).grow(1)):
		if tile != home:
			simulation.place_building(BuildingCatalog.find(&"storage"), tile, 0)
			ring.append(tile)
	await _hold([KEY_D, KEY_S], 40)
	_expect(_is_on(player, home), "eight storages box the player in")
	await _press(KEY_F2)
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * (root.get_canvas_transform() * Grid.tile_to_screen(Vector2i(65, 64)))
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(3)
	await _press(KEY_X)
	await _hold([KEY_D, KEY_S], 40)
	_expect(not _is_on(player, home), "X always opens a way out")
	_expect(simulation.player_inventory.get_total() == 0, "without a refund for free storages")
	DirAccess.remove_absolute(SAVE_PATH)


func _write_new_game(player_tile: Vector2i = WorldData.START_TILE) -> void:
	var simulation := _create()
	simulation.player_position = Vector2(player_tile) + Vector2(0.5, 0.5)
	SaveManager.save_game(simulation, SAVE_PATH)


func _is_on(player: Player, tile: Vector2i) -> bool:
	return Grid.screen_to_tile(player.global_position) == tile


func _create() -> Simulation:
	return Simulation.new(_world_data)


func _research_all(simulation: Simulation) -> void:
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		simulation.research.mark_researched(technology)


## A full one of a type that has nothing else in reach.
func _find(simulation: Simulation, id: StringName) -> GatherableData.Gatherable:
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		if gatherable.definition.id != id or gatherable.is_empty():
			continue
		var area: Rect2i = Rect2i(gatherable.tile, Vector2i.ONE).grow(2)
		if Rect2i(40, 40, 48, 48).encloses(area):
			var others: Array[Vector2i] = Grid.get_footprint_tiles(area).filter(simulation.gatherables.is_blocked)
			if others.size() == 1:
				return gatherable
	_expect(false, "found a separate %s" % id)
	return null


func _stand_next_to(simulation: Simulation, tile: Vector2i) -> void:
	simulation.player_position = Vector2(tile) + Vector2(1.5, 0.5)


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _write(contents: Dictionary) -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(contents))
	file.close()


func _hold(keys: Array[Key], frames: int) -> void:
	for key: Key in keys:
		_set_key(key, true)
	await _wait(frames)
	for key: Key in keys:
		_set_key(key, false)
	await _wait(2)


func _press(key: Key) -> void:
	await _hold([key], 2)


func _set_key(key: Key, is_pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = is_pressed
	Input.parse_input_event(event)


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
