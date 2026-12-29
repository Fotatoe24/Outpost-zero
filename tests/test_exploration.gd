extends SceneTree
## Checks the new patches, ruins, what is explored, old saves, the map, the
## minimap and the darkness.

const SAVE_PATH := "user://test_exploration.json"

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_layout()
	_test_rich_deposits()
	_test_searching()
	_test_technologies()
	_test_exploring()
	_test_saves()
	_test_old_saves()
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_layout() -> void:
	var counts: Dictionary[StringName, int] = {}
	var nearest_rich: float = INF
	var farthest_normal: float = 0.0
	for patch: Rect2i in _world_data.patches:
		var deposit: DepositDefinition = DepositCatalog.get_all()[_world_data.patches[patch]]
		counts[deposit.id] = counts.get(deposit.id, 0) + 1
		var distance: float = Vector2(patch.get_center()).distance_to(WorldData.START_TILE)
		if deposit.drill_speed > 1.0:
			nearest_rich = minf(nearest_rich, distance)
		else:
			farthest_normal = maxf(farthest_normal, distance)
		_expect(_world_data.get_deposit_under(patch.grow(-1)) == deposit, "%s: is there" % patch)
		var is_clear: bool = Grid.get_footprint_tiles(patch.grow(1)).all(
			func(tile: Vector2i) -> bool: return Grid.is_tile_in_map(tile) and not _world_data.gatherables.has(tile)
		)
		_expect(is_clear, "%s: nothing on it or beside it" % patch)
	_expect(counts == {&"iron": 4, &"coal": 4, &"rich_iron": 1, &"rich_coal": 1}, "3 more iron, 3 more coal and 2 rich patches: %s" % counts)
	_expect(nearest_rich > farthest_normal + 10.0, "the rich ones are farthest: %.0f and %.0f tiles" % [nearest_rich, farthest_normal])

	var definitions: Array[RuinDefinition] = RuinCatalog.get_all()
	var technologies: Dictionary[StringName, bool] = {}
	var ids: Dictionary[StringName, bool] = {}
	for ruin: RuinDefinition in definitions:
		ids[ruin.id] = true
		if ruin.technology != &"":
			technologies[ruin.technology] = TechnologyCatalog.find(ruin.technology) != null
			_expect(not ruin.items_if_researched.is_empty(), "%s: has something for those who know it" % ruin.id)
		var are_items_known: bool = (ruin.items.keys() + ruin.items_if_researched.keys()).all(
			func(id: StringName) -> bool: return ItemCatalog.find(id) != null
		)
		_expect(are_items_known and not ruin.items.is_empty(), "%s: gives items" % ruin.id)
		var is_clear: bool = Grid.get_footprint_tiles(Rect2i(ruin.tile, ruin.footprint).grow(1)).all(
			func(tile: Vector2i) -> bool:
				return not _world_data.gatherables.has(tile) and _world_data.get_deposit_index(tile) < 0
		)
		_expect(is_clear, "%s: nothing on it or beside it" % ruin.id)
	_expect(definitions.size() == 8 and ids.size() == 8, "8 ruins")
	_expect(technologies.size() == 3 and technologies.values().all(func(is_known: bool) -> bool: return is_known), "3 of them with a technology")


func _test_rich_deposits() -> void:
	var simulation := _create()
	simulation.free_building = true
	simulation.exploration.reveal(WorldData.START_TILE, 100)
	var drills: Array[MachineState] = []
	for tile: Vector2i in [Vector2i(57, 61), Vector2i(110, 112), Vector2i(18, 17)]:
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
			func(searched: RuinData.Ruin, _items: Dictionary, _technology: TechnologyDefinition) -> void: announced.append(searched)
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
		_run_ticks(simulation, 200)
		_expect(_has_exactly(simulation, ruin.definition.items) and announced == [ruin], "%s: only once" % id)
		_expect(simulation.is_solid(ruin.tile), "%s: stays there" % id)
		simulation.free_building = true
		var storage: BuildingDefinition = BuildingCatalog.find(&"storage")
		_expect(not simulation.can_place(storage, ruin.tile) and simulation.can_place(storage, ruin.tile + Vector2i(ruin.definition.footprint.x, 0)), "%s: can't be built on, only beside" % id)


func _test_technologies() -> void:
	var simulation := _create()
	var ruin: RuinData.Ruin = _find(simulation, &"radio_tower")
	var technology: TechnologyDefinition = TechnologyCatalog.find(&"power_poles")
	var finished: Array[TechnologyDefinition] = []
	simulation.research.finished.connect(finished.append)
	_expect(simulation.get_building_lock(BuildingCatalog.find(&"power_pole")) == technology, "power poles are locked before")
	_search(simulation, ruin)
	_expect(simulation.research.is_done(technology) and simulation.get_building_lock(BuildingCatalog.find(&"power_pole")) == null, "a ruin gives the technology")
	_expect(simulation.research.get_state(TechnologyCatalog.find(&"solar")) == Research.State.AVAILABLE, "and what comes after it can be researched")
	_expect(finished.is_empty() and not simulation.progress.has_counted(ObjectiveProgress.RESEARCHED), "but it doesn't count as researched in a station")

	simulation = _create()
	simulation.research.mark_researched(technology)
	_search(simulation, _find(simulation, &"radio_tower"))
	_expect(_has_exactly(simulation, {&"mechanical_component": 12}), "more items if it was researched before")

	# In the middle of researching it.
	simulation = _create()
	simulation.free_building = true
	var station: MachineState = _place(simulation, &"research_station", Vector2i(65, 65))
	simulation.free_building = false
	simulation.research.mark_researched(TechnologyCatalog.find(&"hand_tools"))
	var gear: TechnologyDefinition = TechnologyCatalog.find(&"field_gear")
	simulation.choose_technology(gear)
	var item_id: StringName = gear.cost.keys()[0]
	simulation.player_inventory.add(item_id, 2)
	simulation.insert_items(station, item_id, 2)
	_expect(simulation.player_inventory.get_total() == 0, "the station has the items")
	_search(simulation, _find(simulation, &"weather_tower"))
	var expected: Dictionary[StringName, int] = _find(simulation, &"weather_tower").definition.items.duplicate()
	expected[item_id] = expected.get(item_id, 0) + 2
	_expect(simulation.research.is_done(gear) and _has_exactly(simulation, expected), "what the station had received comes back")
	_expect(simulation.research.current == null, "and it can work on something else")
	_run_ticks(simulation, 10)
	_expect(simulation.research.warmth_time > 1.0, "the effects work")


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
		"no ruins": func(contents: Dictionary) -> void: contents.erase("ruins"),
		"a ruin outside the map": func(contents: Dictionary) -> void: contents["ruins"][0]["x"] = 127.0,
		"a ruin without a state": func(contents: Dictionary) -> void: contents["ruins"][0].erase("searched"),
		"a ruin twice": func(contents: Dictionary) -> void: contents["ruins"].append(contents["ruins"][0]),
		"ruins on each other": func(contents: Dictionary) -> void:
			contents["ruins"][0]["x"] = contents["ruins"][1]["x"]
			contents["ruins"][0]["y"] = contents["ruins"][1]["y"],
		"nothing about exploring": func(contents: Dictionary) -> void: contents.erase("explored"),
		"too little explored": func(contents: Dictionary) -> void: contents["explored"] = "AAAA",
		"broken text": func(contents: Dictionary) -> void: contents["explored"] = "%&!?",
		"a number": func(contents: Dictionary) -> void: contents["explored"] = 5.0,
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
	for version: int in [4, 5, 6, 7, 8, 9, 10, 12]:
		var path: String = "res://tests/data/save_v%d.json" % version
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var simulation := _create()
		_expect(SaveManager.load_game(simulation, path) == OK, "version %d loads" % version)
		var buildings: Array[PlacedBuilding] = simulation.buildings.get_all()
		_expect(buildings.size() == saved["buildings"].size() and not buildings.is_empty(), "version %d: keeps its %d buildings" % [version, buildings.size()])
		var is_free: bool = simulation.ruins.get_all().all(
			func(ruin: RuinData.Ruin) -> bool:
				return not ruin.is_searched and Grid.get_footprint_tiles(ruin.get_footprint().grow(1)).all(
					func(tile: Vector2i) -> bool:
						return simulation.buildings.get_at(tile) == null and not _world_data.gatherables.has(tile)
				)
		)
		_expect(is_free and simulation.ruins.get_all().size() == 8, "version %d: 8 ruins, where nothing is in the way" % version)
		_expect(buildings.all(func(building: PlacedBuilding) -> bool: return simulation.exploration.is_explored(building.tile)), "version %d: no building is in the dark" % version)
		_expect(simulation.exploration.get_share() < 0.5, "version %d: %d%% explored" % [version, simulation.exploration.get_share() * 100.0])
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

	_expect(fog._image.get_pixel(64, 64).a == 0.0 and fog._image.get_pixel(64, 90).a == 1.0, "only unexplored tiles are dark")
	_expect(fog.to_global(Vector2(64.5, 64.5)).is_equal_approx(Grid.tile_to_screen(Vector2i(64, 64))), "the darkness lies exactly on the tiles")
	var iron: Color = DepositCatalog.get_all()[0].map_color
	_expect(_is_pixel(picture, Vector2i(56, 62), iron) and _is_pixel(picture, Vector2i(60, 97), MapPicture.UNEXPLORED_COLOR), "the map shows the first patch and hides the others")
	var ruin: RuinData.Ruin = _find(simulation, &"old_workshop")
	var view: RuinView = (main.get_node("RuinManager") as RuinManager)._views[ruin]
	_expect(not view.visible, "the ruin can't be seen yet")
	player.move_to(Vector2(ruin.tile) + Vector2(1.0, 2.6))
	await _wait(15)
	_expect(view.visible and fog._image.get_pixelv(ruin.tile).a == 0.0, "now it can")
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
	_expect(_is_pixel(picture, storage.tile, MapPicture.GROUND_COLOR), "and forgets removed ones")
	await _press(KEY_M)

	var manager: BuildingManager = main.get_node("BuildingManager")
	_expect(manager.load_game("res://tests/data/save_v12.json") == OK, "loading in the game")
	await _wait(3)
	_expect(fog._image.get_pixel(25, 70).a == 0.0 and _is_pixel(picture, Vector2i(25, 64), MapPicture.BUILDING_COLOR), "updates the darkness and the map")
	_expect(view.position == Grid.get_footprint_center(ruin.get_footprint()) and ruin.tile != ruin.definition.tile, "and the ruins")
	main.free()


func _is_pixel(picture: MapPicture, tile: Vector2i, color: Color) -> bool:
	# Images hold whole numbers.
	return absf(picture._image.get_pixelv(tile).get_luminance() - color.get_luminance()) < 0.01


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
