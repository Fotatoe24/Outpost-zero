extends SceneTree
## Checks the new patches, ruins, what is explored, old saves, the map, the
## minimap and the darkness.

const SAVE_PATH := "user://test_exploration.json"
## What _get_fingerprint() gave for a new game and each old save in version 16,
## when the world was still the same in every game. Must never change.
const NEW_GAME_FINGERPRINT := "856b0e77390dfabfedb4f4352cb77bdc9665a424cc8db1cbd384089b80d8ab8d"
const FINGERPRINTS: Dictionary[int, String] = {
	4: "6f51558007a5746fda39f67c193873ac53df5eba923579b7562b57ec2c27463b",
	5: "9d91fbee86624609b1622aec8b327169aa09275827eaa21959e186f8ca89c577",
	6: "25e7c54fb9c4b95a0e01d177fbc9e174b56a25a747a88369d38555c5663acb58",
	7: "8ff12f9a5aa75d304a08bdb8c49d12c842c69adaaacd42b984dd5ad74e3757c0",
	8: "a35a4d3a476633a8626577ce62148509e73f8c955cb90ea1e739ebe1e194de2e",
	9: "b745fe6a5c1fe53db5f387abaf0fd654e06e726481be0843e147706d48ea8f43",
	10: "7a7b0b88d4f0a1a2f208e167428894649d2671cbcae4f49e9597288829b59e75",
	12: "fcc24473d93fea60577f8e7ebb41b46b413700c40db30bc4121b3fc2114fd3d0",
	13: "cfd96148eedea9d0525eeb125b0f9f8dc849fd6b545f2d3d966828331adde9fd",
	14: "6e48962e5a4f0c4248dacd39eedac136bb626979102cb4f46249647613979cea",
	15: "142b310cf7ab495e18861519486f0c06b81de4b8431227e11cbb2a81479faef7",
	16: "6aab424392f40863e4338bc5556c32361197b54787d79b58f0db5a1ca182083b",
	17: "95edaf207a73dcfd6846aef5111875405697a7dfe4d73690746ff44425e5c413",
	18: "7715c9f0eaea9f70bb1e2b54f3b066e634baf0028aa0ab57c8fd6c90c32bf256",
	19: "c12f285fb2942b9637923606b20bff5b1ba0808a6a8a096e5424a99585ebb323",
	20: "7d72fa7065528ce6bc1e0dba9cba00cf1edd870c9c82865627d7be01fb1a083a",
	21: "cbbcd33956f1648636d825994fd6efe0b86e9d4df5ea37b585fbf7fad68a66d2",
	22: "cbbcd33956f1648636d825994fd6efe0b86e9d4df5ea37b585fbf7fad68a66d2",
	23: "cbbcd33956f1648636d825994fd6efe0b86e9d4df5ea37b585fbf7fad68a66d2",
	24: "cbbcd33956f1648636d825994fd6efe0b86e9d4df5ea37b585fbf7fad68a66d2",
}

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_layout()
	_test_rich_deposits()
	_test_searching()
	_test_regions()
	_test_exploring()
	_test_saves()
	_test_old_saves()
	_test_same_worlds()
	_test_other_world()
	await _test_in_game()
	await _test_other_world_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_layout() -> void:
	var counts: Dictionary[StringName, int] = {}
	for patch: Rect2i in _world_data.patches:
		var deposit: DepositDefinition = DepositCatalog.get_all()[_world_data.patches[patch]]
		counts[deposit.id] = counts.get(deposit.id, 0) + 1
		if deposit.drill_speed > 1.0:
			var is_deep: bool = Grid.get_footprint_tiles(patch.grow(10)).all(func(tile: Vector2i) -> bool:
				return not _world_data.has_tile(tile) or _world_data.get_region(tile).id == &"ash"
			)
			_expect(is_deep, "%s: deep in the ash" % patch)
		if deposit.id == &"copper":
			var is_forest: bool = Grid.get_footprint_tiles(patch).all(func(tile: Vector2i) -> bool: return _world_data.get_region(tile).id == &"forest")
			_expect(is_forest and patch.get_center().distance_to(WorldData.START_TILE) > 40.0, "%s: copper in the forest, far from the start" % patch)
		_expect(_world_data.get_deposit_under(patch.grow(-1)) == deposit, "%s: is there" % patch)
		var is_clear: bool = Grid.get_footprint_tiles(patch.grow(1)).all(
			func(tile: Vector2i) -> bool: return _world_data.has_tile(tile) and not _world_data.gatherables.has(tile)
		)
		_expect(is_clear, "%s: nothing on it or beside it" % patch)
	_expect(counts == {&"iron": 4, &"coal": 4, &"rich_iron": 1, &"rich_coal": 1, &"copper": 3}, "3 more iron, 3 more coal, 3 copper and 2 rich patches: %s" % counts)

	var definitions: Array[RuinDefinition] = RuinCatalog.get_all()
	var ids: Dictionary[StringName, bool] = {}
	var kinds: Dictionary[String, int] = {}
	var allowed: Dictionary[String, Array] = {
		"ruin_truck": [&"food", &"clean_water", &"wood", &"fuel", &"cloth"],
		"ruin_factory": [&"mechanical_component", &"iron_ingot"],
		"ruin_tower": [],
	}
	for ruin: RuinDefinition in definitions:
		ids[ruin.id] = true
		var kind: String = ruin.sprite.resource_path.get_file().get_basename()
		kinds[kind] = kinds.get(kind, 0) + 1
		_expect(ruin.items.keys().all(allowed[kind].has), "%s: gives what a %s should: %s" % [ruin.id, kind, ruin.items])
		_expect(ruin.items.is_empty() == (kind == "ruin_tower") and ruin.reveal_radius == (25 if kind == "ruin_tower" else 0), "%s: only towers reveal the map" % ruin.id)
		_expect(ruin.footprint == (Vector2i.ONE if kind == "ruin_tower" else Vector2i(2, 2)), "%s: %s tiles" % [ruin.id, ruin.footprint])
		var is_clear: bool = Grid.get_footprint_tiles(Rect2i(ruin.tile, ruin.footprint).grow(1)).all(
			func(tile: Vector2i) -> bool:
				return not _world_data.gatherables.has(tile) and _world_data.get_deposit_index(tile) < 0
		)
		_expect(is_clear, "%s: nothing on it or beside it" % ruin.id)
	_expect(definitions.size() == 8 and ids.size() == 8 and kinds.size() == 3, "8 ruins of 3 kinds: %s" % kinds)


func _test_rich_deposits() -> void:
	var simulation := _create()
	simulation.free_building = true
	simulation.exploration.reveal(WorldData.START_TILE, 100)
	var drills: Array[MachineState] = []
	for tile: Vector2i in [Vector2i(57, 61), Vector2i(110, 112), Vector2i(101, 95)]:
		_place(simulation, &"generator", tile + Vector2i(0, 5)).input.add(&"coal", 100)
		drills.append(_place(simulation, &"drill", tile))
	for index: int in 1200:
		simulation.tick()
	var made: Array[int] = []
	for drill: MachineState in drills:
		made.append(drill.output.get_total())
	_expect(made == [4, 8, 8], "drills mine 2x on rich patches: %s in 2 minutes" % [made])
	_expect(drills[1].output.get_count(&"iron_ore") == 8 and drills[2].output.get_count(&"coal") == 8, "the same items")
	simulation.upgrade_building(drills[0].building.id)
	simulation.upgrade_building(drills[1].building.id)
	_expect(drills[0].duration == 150 and drills[1].duration == 75, "also when upgraded")
	simulation.research.mark_researched(TechnologyCatalog.find(&"autonomous_industry"))
	_expect(drills[0].duration == 120 and drills[1].duration == 60, "and with faster machines")
	_expect(simulation.can_place(BuildingCatalog.find(&"drill"), Vector2i(108, 111)), "a drill fits at the side")

	simulation = _create()
	simulation.player_position = Vector2(111.5, 113.5)
	simulation.is_gathering = true
	_run_ticks(simulation, 150)
	_expect(simulation.player_inventory.get_count(&"iron_ore") == 10, "by hand it is as fast as elsewhere")


func _test_searching() -> void:
	for ruin_index: int in RuinCatalog.get_all().size():
		var simulation := _create()
		var ruin: RuinData.Ruin = simulation.ruins.get_all()[ruin_index]
		var id: StringName = ruin.definition.id
		var announced: Array[RuinData.Ruin] = []
		simulation.ruin_searched.connect(
			func(searched: RuinData.Ruin) -> void: announced.append(searched)
		)
		_expect(simulation.is_solid(ruin.tile) and simulation.is_solid(ruin.get_footprint().end - Vector2i.ONE), "%s: is solid" % id)
		_stand_at(simulation, ruin)
		_expect(simulation.gathering.get_target_ruin() == ruin, "%s: is the target" % id)
		# Better tools must not help.
		simulation.gathering.speed = 2.0
		simulation.is_gathering = true
		_run_ticks(simulation, 49)
		_expect(simulation.player_inventory.get_total() == 0 and not ruin.is_searched, "%s: nothing after 4.9 s" % id)
		simulation.is_gathering = false
		_run_ticks(simulation, 1)
		simulation.is_gathering = true
		_run_ticks(simulation, 49)
		_expect(not ruin.is_searched, "%s: letting go starts over" % id)
		_run_ticks(simulation, 1)
		_expect(ruin.is_searched and _has_exactly(simulation, ruin.definition.items), "%s: its items after 5 s" % id)
		var is_far_seen: bool = Grid.DIRECTIONS.all(func(step: Vector2i) -> bool:
			return not _world_data.has_tile(ruin.tile + step * 25) or simulation.exploration.is_explored(ruin.tile + step * 25)
		)
		_expect(is_far_seen == (ruin.definition.reveal_radius == 25), "%s: %s 25 tiles around it" % [id, "shows" if is_far_seen else "doesn't show"])
		_expect(not simulation.exploration.is_explored(ruin.tile + Vector2i(0, -26)), "%s: and no farther" % id)
		_run_ticks(simulation, 200)
		_expect(_has_exactly(simulation, ruin.definition.items) and announced == [ruin], "%s: only once" % id)
		_expect(simulation.is_solid(ruin.tile), "%s: stays there" % id)
		simulation.free_building = true
		var storage: BuildingDefinition = BuildingCatalog.find(&"storage")
		_expect(not simulation.can_place(storage, ruin.tile) and simulation.can_place(storage, ruin.tile + Vector2i(ruin.definition.footprint.x, 0)), "%s: can't be built on, only beside" % id)


func _test_regions() -> void:
	var counts: Dictionary[StringName, int] = {}
	var is_same: bool = true
	var again := WorldData.new()
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, _world_data.size)):
		var id: StringName = _world_data.get_region(tile).id
		counts[id] = counts.get(id, 0) + 1
		is_same = is_same and again.get_region(tile).id == id
	_expect(is_same and again.gatherables == _world_data.gatherables, "the same every time")
	_expect(counts.size() == 3 and counts.values().min() > 3000, "three regions: %s" % counts)
	_expect(Grid.get_footprint_tiles(Rect2i(WorldData.START_TILE, Vector2i.ONE).grow(10)).all(
		func(tile: Vector2i) -> bool: return _world_data.get_region(tile).id == &"dirt"
	), "dirt around the start")
	_expect(_world_data.get_region(Vector2i(5, 5)).id == &"forest" and _world_data.get_region(Vector2i(122, 122)).id == &"ash", "forest on one side, ash on the other")
	var edges: Dictionary[int, bool] = {}
	for across: int in range(-30, 31):
		var down: int = 0
		while _world_data.get_region(WorldData.START_TILE + Vector2i(across + down, down - across)).id != &"ash":
			down += 1
		edges[down] = true
	_expect(edges.size() >= 6, "the ash has an uneven edge: %s" % [edges.keys()])

	var simulation := _create()
	var amounts: Dictionary[String, float] = {}
	var is_dead: bool = true
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		var region: StringName = _world_data.get_region(gatherable.tile).id
		var key: String = "%s %s" % [region, gatherable.definition.id]
		amounts[key] = amounts.get(key, 0.0) + 1000.0 / counts[region]
		if gatherable.definition.id == &"tree" and region != &"dirt":
			is_dead = is_dead and (gatherable.variant == 2) == (region == &"ash")
		for near: Vector2i in Grid.get_footprint_tiles(Rect2i(gatherable.tile, Vector2i.ONE).grow(1)):
			if near != gatherable.tile and _world_data.gatherables.has(near):
				_expect(false, "%s touches another" % gatherable.tile)
	print("      per 1000 tiles: %s" % amounts)
	_expect(amounts["forest tree"] > 2.0 * amounts["dirt tree"] and amounts["forest berry_bush"] > 1.2 * amounts["dirt berry_bush"], "the forest has more trees and berries")
	_expect(amounts["ash scrap_pile"] > 1.7 * amounts["dirt scrap_pile"] and not amounts.has("ash berry_bush"), "the ash has more scrap and no berries")
	_expect(is_dead, "all trees are dead in the ash and none in the forest")

	# Needs, for one minute of night away from warmth.
	var lost: Array[Vector2] = []
	for place: Vector2 in [Vector2(64.5, 64.5), Vector2(20.5, 22.5), Vector2(105.5, 104.5)]:
		simulation = _create()
		simulation.player_position = place
		simulation.clock.ticks = 4500
		_run_ticks(simulation, 600)
		lost.append(Vector2(100.0 - simulation.survival.get_value(Survival.Need.WATER), 100.0 - simulation.survival.get_value(Survival.Need.WARMTH)))
		_expect(is_equal_approx(simulation.survival.get_value(Survival.Need.FOOD), 100.0 - 100.0 / 15.0), "food drops as fast as everywhere")
	_expect(lost[0].is_equal_approx(lost[1]) and lost[2].is_equal_approx(lost[0] * 1.5), "water and warmth drop 1.5x as fast in the ash: %s" % [lost])


func _test_exploring() -> void:
	var simulation := _create()
	var exploration: Exploration = simulation.exploration
	_expect(exploration.is_explored(Vector2i(54, 60)) and exploration.is_explored(Vector2i(69, 59)), "both patches at the start are explored")
	_expect(not exploration.is_explored(Vector2i(64, 80)) and not exploration.is_explored(Vector2i(-1, 0)), "farther places aren't")
	for patch: Rect2i in _world_data.patches:
		if not WorldData.PATCHES.has(patch):
			_expect(not exploration.is_any_explored(patch), "%s: has to be found" % patch)
	for ruin: RuinData.Ruin in simulation.ruins.get_all():
		_expect(not exploration.is_any_explored(ruin.get_footprint()), "%s: has to be found" % ruin.definition.id)
	simulation.free_building = true
	var storage: BuildingDefinition = BuildingCatalog.find(&"storage")
	_expect(not simulation.can_place(storage, Vector2i(64, 80)), "nothing can be built in the dark")
	var before: float = exploration.get_share()
	simulation.player_position = Vector2(64.5, 72.5)
	simulation.tick()
	_expect(exploration.is_explored(Vector2i(64, 84)) and not exploration.is_explored(Vector2i(64, 85)), "the player sees 12 tiles far")
	_expect(exploration.is_explored(Vector2i(64, 52)) and exploration.get_share() > before, "and doesn't forget")
	_expect(simulation.can_place(storage, Vector2i(64, 80)), "then it can be built on")
	exploration.reveal(Vector2i(0, 0), 5)
	exploration.reveal(Vector2i(127, 127), 5)
	_expect(exploration.is_explored(Vector2i(127, 127)) and not exploration.is_explored(Vector2i(127, 5)), "map edges don't wrap around")
	exploration.reveal(WorldData.START_TILE, 100)
	_expect(is_equal_approx(exploration.get_share(), 1.0), "all of it is 100%")


func _test_saves() -> void:
	var simulation := _create()
	_search(simulation, _find(simulation, &"supply_truck"))
	simulation.player_position = Vector2(100.5, 20.5)
	simulation.tick()
	_expect(SaveManager.save_game(simulation, SAVE_PATH) == OK, "saves")
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "loading gives the same state")
	_expect(_find(loaded, &"supply_truck").is_searched and loaded.ruins.get_searched_count() == 1, "the searched ruin stays searched")
	_expect(loaded.exploration.is_explored(Vector2i(100, 30)) and is_equal_approx(loaded.exploration.get_share(), simulation.exploration.get_share()), "and explored places explored")
	loaded.tick()
	simulation.tick()
	_expect(_to_text(loaded) == _to_text(simulation), "also a tick later")

	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"nothing about gatherables": func(contents: Dictionary) -> void: contents.erase("changed_gatherables"),
		"a broken place": func(contents: Dictionary) -> void: contents["changed_gatherables"] = [[1.0]],
		"no ruins": func(contents: Dictionary) -> void: contents.erase("ruins"),
		"a ruin outside the map": func(contents: Dictionary) -> void: contents["ruins"][0]["x"] = 127.0,
		"a ruin without a state": func(contents: Dictionary) -> void: contents["ruins"][0].erase("searched"),
		"a ruin twice": func(contents: Dictionary) -> void: contents["ruins"].append(contents["ruins"][0]),
		"ruins on each other": func(contents: Dictionary) -> void:
			contents["ruins"][0]["x"] = contents["ruins"][1]["x"]
			contents["ruins"][0]["y"] = contents["ruins"][1]["y"],
		"nothing about exploring": func(contents: Dictionary) -> void: contents.erase("explored"),
		"too little explored": func(contents: Dictionary) -> void: contents["explored"][0]["tiles"] = "AAAA",
		"broken text": func(contents: Dictionary) -> void: contents["explored"][0]["tiles"] = "%&!?",
		"a number": func(contents: Dictionary) -> void: contents["explored"] = 5.0,
		"the text of older versions": func(contents: Dictionary) -> void: contents["explored"] = "AAAA",
		"a chunk twice": func(contents: Dictionary) -> void: contents["explored"].append(contents["explored"][0]),
		"a chunk outside the map": func(contents: Dictionary) -> void: contents["explored"][0]["x"] = 4.0,
		"no world": func(contents: Dictionary) -> void: contents.erase("world"),
		"a world without a seed": func(contents: Dictionary) -> void: contents["world"].erase("seed"),
		"a negative seed": func(contents: Dictionary) -> void: contents["world"]["seed"] = -1.0,
		"half a chunk": func(contents: Dictionary) -> void: contents["world"]["width"] = 144.0,
		"no size": func(contents: Dictionary) -> void: contents["world"]["height"] = 0.0,
		"a huge world": func(contents: Dictionary) -> void: contents["world"]["width"] = 1000000000.0,
	}
	var before: String = _to_text(loaded)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_write(contents)
		_expect(SaveManager.load_game(loaded, SAVE_PATH) == ERR_FILE_CORRUPT and _to_text(loaded) == before, "rejects %s and changes nothing" % damage)
	# A ruin that a later version adds.
	var older: Dictionary = saved.duplicate(true)
	older["ruins"].remove_at(0)
	_write(older)
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == JSON.stringify(_without_version(saved)), "a ruin that isn't in the save gets its place")
	DirAccess.remove_absolute(SAVE_PATH)


## Version 12 was written with storages where two ruins would be, a Warehouse on
## an iron patch and a smelter on the rich one.
func _test_old_saves() -> void:
	for version: int in [4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24]:
		var path: String = "res://tests/data/save_v%d.json" % version
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var simulation := _create()
		_expect(SaveManager.load_game(simulation, path) == OK, "version %d loads" % version)
		var buildings: Array[PlacedBuilding] = simulation.buildings.get_all()
		_expect(buildings.size() == saved["buildings"].size() and not buildings.is_empty(), "version %d: keeps its %d buildings" % [version, buildings.size()])
		var is_free: bool = simulation.ruins.get_all().all(
			func(ruin: RuinData.Ruin) -> bool:
				return (version >= 13 or not ruin.is_searched) and Grid.get_footprint_tiles(ruin.get_footprint().grow(1)).all(
					func(tile: Vector2i) -> bool:
						return simulation.buildings.get_at(tile) == null and not simulation.gatherables.is_blocked(tile)
				)
		)
		_expect(is_free and simulation.ruins.get_all().size() == 8, "version %d: 8 ruins, where nothing is in the way" % version)
		_expect(buildings.all(func(building: PlacedBuilding) -> bool: return simulation.exploration.is_explored(building.tile)), "version %d: no building is in the dark" % version)
		_expect(simulation.exploration.get_share() < 0.7, "version %d: %d%% explored" % [version, simulation.exploration.get_share() * 100.0])
		_test_kept_gatherables(simulation, saved, version)
		var again := _create()
		SaveManager.save_game(simulation, SAVE_PATH)
		_expect(SaveManager.load_game(again, SAVE_PATH) == OK and _to_text(again) == _to_text(simulation), "version %d: can be saved again" % version)
	var simulation := _create()
	SaveManager.load_game(simulation, "res://tests/data/save_v12.json")
	var moved: Array[StringName] = []
	for ruin: RuinData.Ruin in simulation.ruins.get_all():
		if ruin.tile != ruin.definition.tile:
			moved.append(ruin.definition.id)
			_expect(ruin.tile.distance_to(ruin.definition.tile) < 8.0, "%s moved from %s to %s" % [ruin.definition.id, ruin.definition.tile, ruin.tile])
	_expect(moved == [&"old_workshop", &"supply_truck"], "only the two that had buildings on them moved")
	_expect(simulation.buildings.get_at(Vector2i(25, 64)).definition.id == &"warehouse", "the Warehouse on the patch is still there")
	_expect(simulation.can_place(BuildingCatalog.find(&"drill"), Vector2i(23, 63)) and not simulation.can_place(BuildingCatalog.find(&"drill"), Vector2i(26, 65)), "drills fit beside it")
	_expect(simulation.exploration.is_explored(Vector2i(88, 88)), "where the player was is explored")
	_test_version_13()
	DirAccess.remove_absolute(SAVE_PATH)


func _test_kept_gatherables(simulation: Simulation, saved: Dictionary, version: int) -> void:
	var is_kept: bool = true
	var is_free: bool = true
	var new_count: int = 0
	for tile: Vector2i in _world_data.gatherables:
		var gatherable: GatherableData.Gatherable = simulation.gatherables.get_at(tile)
		if not _world_data.added_gatherables.has(tile):
			is_kept = is_kept and (gatherable != null or (version >= 14 and _world_data.removed_gatherables.has(tile)))
		elif gatherable != null:
			new_count += 1
			for near: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, Vector2i.ONE).grow(1)):
				is_free = is_free and simulation.buildings.get_at(near) == null and simulation.ruins.get_at(near) == null
	for entry: Dictionary in saved.get("gatherables", []):
		# Copper came later, and has nothing growing on it or beside it.
		if not _world_data.gatherables.has(Vector2i(entry["x"], entry["y"])):
			is_kept = is_kept and _world_data.patches.keys().any(func(patch: Rect2i) -> bool:
				return patch.grow(1).has_point(Vector2i(entry["x"], entry["y"])) and _world_data.patches[patch] == DepositCatalog.find_index(&"copper")
			)
			continue
		is_kept = is_kept and simulation.gatherables.get_at(Vector2i(entry["x"], entry["y"])).remaining == int(entry["remaining"])
	_expect(is_kept, "version %d: keeps everything that grew there, with what was left" % version)
	_expect(is_free and new_count > 200, "version %d: %d new ones, none at a building or ruin" % [version, new_count])


## Version 13 was written with drills on both rich patches of then and the coal
## patch that is rich now, two searched ruins, 161 conveyors where the forest is
## now, and berries picked in what is now ash.
func _test_version_13() -> void:
	var simulation := _create()
	SaveManager.load_game(simulation, "res://tests/data/save_v13.json")
	var drills: Array[MachineState] = simulation.machines.values().filter(func(machine: MachineState) -> bool: return machine.definition.is_drill())
	_expect(drills.size() == 3 and drills.all(func(drill: MachineState) -> bool: return drill.get_readiness() == MachineState.Status.WORKING), "all three drills still stand on a deposit")
	_expect(drills.map(func(drill: MachineState) -> int: return drill.duration) == [150, 300, 150], "two of them on rich ones")
	_expect(simulation.ruins.get_searched_count() == 2, "searched ruins stay searched")
	_expect(simulation.research.is_done(TechnologyCatalog.find(&"power_poles")), "a technology from a ruin stays")
	_expect(simulation.gatherables.get_at(Vector2i(124, 67)).definition.id == &"berry_bush" and _create().gatherables.get_at(Vector2i(124, 67)) == null, "berries in the ash stay, but new games have none")
	var left_out: int = 0
	for tile: Vector2i in _world_data.added_gatherables:
		left_out += int(simulation.gatherables.get_at(tile) == null)
	_expect(left_out > 5, "%d new trees left out for the conveyors" % left_out)
	for building: PlacedBuilding in simulation.buildings.get_all():
		simulation.remove_building(building.id)
	_run_ticks(simulation, 3100)
	var still_out: int = 0
	for tile: Vector2i in _world_data.added_gatherables:
		still_out += int(simulation.gatherables.get_at(tile) == null)
	_expect(still_out == left_out, "also after those are gone")


func _test_same_worlds() -> void:
	_expect(_get_fingerprint(_create()) == NEW_GAME_FINGERPRINT, "new games have the same world as ever")
	var other := Simulation.new(WorldData.new(Vector2i(160, 192), 5))
	for version: int in FINGERPRINTS:
		var path: String = "res://tests/data/save_v%d.json" % version
		var simulation := _create()
		_expect(SaveManager.load_game(simulation, path) == OK and _get_fingerprint(simulation) == FINGERPRINTS[version], "version %d: exactly the same world" % version)
		_expect(SaveManager.save_game(simulation, SAVE_PATH) == OK and SaveManager.load_game(other, SAVE_PATH) == OK, "version %d: saved again, loads over a game in another world" % version)
		_expect(_get_fingerprint(other) == FINGERPRINTS[version], "version %d: and is still the same" % version)
		SaveManager.load_game(other, _save_other_world())
	# Older versions with a broken map are still rejected.
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/save_v16.json"))
	for broken: Variant in ["AAAA", "%&!?", 5.0]:
		saved["explored"] = broken
		_write(saved)
		_expect(SaveManager.load_game(_create(), SAVE_PATH) == ERR_FILE_CORRUPT, "version 16: rejects %s as explored" % broken)
	DirAccess.remove_absolute(SAVE_PATH)


## The size and seed come from the save, and only visited chunks are in it.
func _test_other_world() -> void:
	var path: String = _save_other_world()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_expect(saved["world"] == {"generator": 1.0, "width": 160.0, "height": 192.0, "seed": 5.0}, "the world is in the save: %s" % saved["world"])
	_expect(saved["explored"].size() == 5 and saved["changed_gatherables"].is_empty(), "with %d visited chunks of 30" % saved["explored"].size())
	var simulation := _create()
	_expect(SaveManager.load_game(simulation, path) == OK and simulation.world_data.size == Vector2i(160, 192), "a larger world loads over another one")
	_expect(_world_data.size == WorldData.DEFAULT_SIZE and _get_fingerprint(_create()) == NEW_GAME_FINGERPRINT, "other games keep theirs")
	var same := WorldData.new(Vector2i(160, 192), 5)
	_expect(simulation.world_data.gatherables == same.gatherables and same.gatherables != _world_data.gatherables, "its seed gives the same plants again, and others than before")
	_expect(simulation.get_region().id == &"ash" and simulation.exploration.is_explored(Vector2i(159, 191)), "the player stands in its far corner")
	var storage: BuildingDefinition = BuildingCatalog.find(&"storage")
	_expect(simulation.buildings.can_place(storage, Vector2i(159, 191)) and not simulation.buildings.can_place(storage, Vector2i(160, 191)), "and can build up to its edge")
	var again := _create()
	SaveManager.save_game(simulation, SAVE_PATH)
	_expect(SaveManager.load_game(again, SAVE_PATH) == OK and _to_text(again) == _to_text(simulation), "and it can be saved again")
	_run_ticks(simulation, 50)
	_run_ticks(again, 50)
	_expect(_to_text(again) == _to_text(simulation), "and goes on the same way")
	DirAccess.remove_absolute(SAVE_PATH)


## Returns the path of a save in a larger world, with the player in its corner.
func _save_other_world() -> String:
	var simulation := Simulation.new(WorldData.new(Vector2i(160, 192), 5))
	simulation.player_position = Vector2(159.5, 191.5)
	simulation.tick()
	SaveManager.save_game(simulation, SAVE_PATH)
	return SAVE_PATH


## Everything about the world of a game: ground, plants, ruins, buildings, what
## is explored and where the player is.
func _get_fingerprint(simulation: Simulation) -> String:
	var parts := PackedStringArray()
	for y: int in 128:
		for x: int in 128:
			var tile := Vector2i(x, y)
			var plant: GatherableData.Gatherable = simulation.gatherables.find_in_layout(tile)
			var ruin: RuinData.Ruin = simulation.ruins.get_at(tile)
			var building: PlacedBuilding = simulation.buildings.get_at(tile)
			parts.append("%s %d %d %d %s %s %s" % [
				simulation.world_data.get_region(tile).id, simulation.world_data.get_deposit_index(tile),
				simulation.world_data.get_terrain(tile), int(simulation.exploration.is_explored(tile)),
				"" if plant == null else "%s %d %d %d %s" % [plant.definition.id, plant.variant, plant.remaining, plant.return_ticks, plant.exists],
				"" if ruin == null else "%s %s" % [ruin.definition.id, ruin.is_searched],
				"" if building == null else "%s %d" % [building.definition.id, building.id],
			])
	parts.append(str(simulation.world_data.patches))
	parts.append(str(simulation.exploration.get_share()))
	parts.append(str(simulation.player_position))
	return "\n".join(parts).sha256_text()


## Loads a game in a larger world over a running one, and goes back.
func _test_other_world_in_game() -> void:
	var path: String = _save_other_world()
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var simulation: Simulation = (main.get_node("SimulationRunner") as SimulationRunner).simulation
	var world_manager: WorldManager = main.get_node("WorldManager")
	var manager: BuildingManager = main.get_node("BuildingManager")
	var views: Dictionary = (main.get_node("GatherableManager") as GatherableManager)._views
	var fog: FogView = main.get_node("FogView")
	var picture: MapPicture = main.get_node("MapPicture")
	manager.load_game("res://tests/data/save_v13.json")
	await _wait(3)
	for place: String in [path, "res://tests/data/save_v16.json"]:
		_expect(manager.load_game(place) == OK, "%s loads in the game" % place)
		await _wait(3)
		var size: Vector2i = simulation.world_data.size
		var chunks: Array[Vector2i] = world_manager.get_loaded_chunks()
		_expect(not chunks.is_empty() and chunks.all(simulation.world_data.has_chunk), "only chunks of the %s world are shown" % size)
		var is_right: bool = true
		for gatherable: GatherableData.Gatherable in simulation.gatherables.get_layout():
			is_right = is_right and views.has(gatherable.tile) == chunks.has(Grid.tile_to_chunk(gatherable.tile))
		_expect(is_right and views.keys().all(func(tile: Vector2i) -> bool: return simulation.gatherables.find_in_layout(tile) != null), "with exactly its %d plants" % views.size())
		var is_same: bool = true
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, size)):
			var is_explored: bool = simulation.exploration.is_explored(tile)
			is_same = is_same and fog.is_dark(tile) != is_explored and (is_explored or _is_pixel(picture, tile, MapPicture.UNEXPLORED_COLOR))
		_expect(is_same, "the darkness and the map match")
		_expect(picture._pictures.get_chunks().size() == JSON.parse_string(JSON.stringify(simulation.to_dictionary()))["explored"].size(), "and only have visited chunks")
	var player: Player = main.get_node("Entities/Player")
	manager.load_game(path)
	player.move_to(Vector2(500.0, 500.0))
	await _wait(2)
	_expect(simulation.player_position.distance_to(Vector2(159.5, 191.5)) < 0.1, "the player can walk to its edge and no farther")
	main.free()
	DirAccess.remove_absolute(SAVE_PATH)


func _test_in_game() -> void:
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var simulation: Simulation = (main.get_node("SimulationRunner") as SimulationRunner).simulation
	var player: Player = main.get_node("Entities/Player")
	var screen: MapScreen = main.get_node("Interface/MapScreen")
	var research: ResearchScreen = main.get_node("Interface/ResearchScreen")
	var minimap: Minimap = main.get_node("Interface/Minimap")
	var machine_panel: MachinePanel = main.get_node("Interface/MachinePanel")
	var pause_menu: PauseMenu = main.get_node("Interface/PauseMenu")
	var fog: FogView = main.get_node("FogView")
	var picture: MapPicture = main.get_node("MapPicture")
	await _wait(3)
	_expect(minimap.visible and not screen.visible, "the minimap is there and the map isn't")
	await _press(KEY_M)
	_expect(screen.visible, "M opens the map")
	await _press(KEY_ESCAPE)
	_expect(not screen.visible and not pause_menu.visible, "Esc closes it without pausing")
	await _press(KEY_Y)
	await _press(KEY_M)
	_expect(screen.visible and not research.visible, "M replaces the research screen")
	await _press(KEY_Y)
	_expect(not screen.visible and research.visible, "and Y the map")
	await _press(KEY_Y)
	await _press(KEY_M)
	await _press(KEY_M)
	_expect(not screen.visible, "M closes it")

	_expect(not fog.is_dark(Vector2i(64, 64)) and fog.is_dark(Vector2i(64, 90)), "only unexplored tiles are dark")
	_expect(fog.to_global(Vector2(64.5, 64.5)).is_equal_approx(Grid.tile_to_screen(Vector2i(64, 64))), "the darkness lies exactly on the tiles")
	var iron: Color = DepositCatalog.get_all()[0].map_color
	_expect(_is_pixel(picture, Vector2i(56, 62), iron) and _is_pixel(picture, Vector2i(60, 97), MapPicture.UNEXPLORED_COLOR), "the map shows the first patch and hides the others")
	var ruin: RuinData.Ruin = _find(simulation, &"old_workshop")
	var view: RuinView = (main.get_node("RuinManager") as RuinManager)._views[ruin]
	_expect(not view.visible, "the ruin can't be seen yet")
	player.move_to(Vector2(ruin.tile) + Vector2(1.0, 2.6))
	await _wait(15)
	_expect(view.visible and not fog.is_dark(ruin.tile), "now it can")
	var warning: Label = main.get_node("Interface/BuildBar/%Warning")
	_expect(warning.visible and warning.text == "Hold E to search the old workshop.", "a hint says how to search it")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)
	await _wait(280)
	_expect(not ruin.is_searched, "not searched after 4.7 s")
	await _wait(40)
	_expect(ruin.is_searched, "searched after 5.3 s")
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await _wait(10)
	var status: Label = main.get_node("Interface/BuildBar/%Status")
	_expect(status.visible and status.text.begins_with("Old workshop: found ") and not warning.visible, "a message says what was in it: %s" % status.text)
	_expect((view.get_node("Sprite2D") as Sprite2D).modulate == RuinView.SEARCHED_COLOR, "and it looks searched")

	simulation.free_building = true
	var storage: PlacedBuilding = simulation.place_building(BuildingCatalog.find(&"storage"), ruin.tile + Vector2i(3, 3), 0)
	_expect(_is_pixel(picture, storage.tile, MapPicture.BUILDING_COLOR), "the map shows buildings")
	machine_panel._open(simulation.machines[storage.id])
	await _wait(2)
	_expect(machine_panel.visible and not minimap.visible, "a machine's window takes the place of the minimap")
	await _press(KEY_M)
	_expect(screen.visible and not machine_panel.visible, "and the map closes it")
	simulation.remove_building(storage.id)
	_expect(_is_pixel(picture, storage.tile, RegionCatalog.get_all()[0].map_color), "and forgets removed ones")
	await _press(KEY_M)

	var manager: BuildingManager = main.get_node("BuildingManager")
	_expect(manager.load_game("res://tests/data/save_v12.json") == OK, "loading in the game")
	await _wait(3)
	_expect(not fog.is_dark(Vector2i(25, 70)) and _is_pixel(picture, Vector2i(25, 64), MapPicture.BUILDING_COLOR), "updates the darkness and the map")
	_expect(view.position == Grid.get_footprint_center(ruin.get_footprint()) and ruin.tile != ruin.definition.tile, "and the ruins")
	var region_map: Color = RegionCatalog.get_all()[2].map_color
	player.move_to(Vector2(105.5, 104.5))
	await _wait(15)
	_expect(status.text == "Ash wasteland: water and warmth drop faster" and _is_pixel(picture, Vector2i(106, 105), region_map), "entering the ash is announced, and the map shows it")
	_expect(manager.load_game("res://tests/data/save_v13.json") == OK, "version 13 loads in the game")
	player.move_to(Vector2(120.5, 67.5))
	await _wait(20)
	var views: Dictionary = (main.get_node("GatherableManager") as GatherableManager)._views
	_expect(views[Vector2i(124, 67)].visible, "with its berries in the ash")
	main.free()


func _is_pixel(picture: MapPicture, tile: Vector2i, color: Color) -> bool:
	# Images hold whole numbers.
	return absf(picture.get_pixel(tile).get_luminance() - color.get_luminance()) < 0.01


func _find(simulation: Simulation, id: StringName) -> RuinData.Ruin:
	for ruin: RuinData.Ruin in simulation.ruins.get_all():
		if ruin.definition.id == id:
			return ruin
	return null


func _stand_at(simulation: Simulation, ruin: RuinData.Ruin) -> void:
	simulation.player_position = Vector2(ruin.tile) + Vector2(ruin.definition.footprint.x / 2.0, ruin.definition.footprint.y + 0.5)
	simulation.tick()


func _search(simulation: Simulation, ruin: RuinData.Ruin) -> void:
	_stand_at(simulation, ruin)
	simulation.is_gathering = true
	_run_ticks(simulation, 50)
	simulation.is_gathering = false


func _has_exactly(simulation: Simulation, items: Dictionary) -> bool:
	var total: int = 0
	for item_id: StringName in items:
		total += items[item_id]
		if simulation.player_inventory.get_count(item_id) != items[item_id]:
			return false
	return simulation.player_inventory.get_total() == total


func _create() -> Simulation:
	return Simulation.new(_world_data)


func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, 0)
	_expect(building != null, "%s fits at %s" % [id, tile])
	return simulation.machines[building.id]


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(simulation.to_dictionary())))


func _without_version(saved: Dictionary) -> Dictionary:
	var contents: Dictionary = saved.duplicate()
	contents.erase("version")
	return contents


func _write(contents: Dictionary) -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(contents))
	file.close()


func _press(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait(2)


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
