extends PlayerBot
## Checks picking buildings, undoing without creating or losing items, copying
## settings, and the production of the last ten minutes with its graphs.

const RANDOM_STEPS := 3000

var _placer: BuildingPlacer
var _bar: BuildBar


func _initialize() -> void:
	_run()


func _run() -> void:
	_test_random_undo()
	_test_restored_state()
	_test_limit()
	_test_production()
	_test_saves()
	await _start_game()
	_placer = _main.get_node("BuildingPlacer")
	_bar = _main.get_node("Interface/BuildBar")
	_simulation.exploration.reveal(WorldData.START_TILE, 200)
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		_simulation.research.mark_researched(technology)
	for item: ItemDefinition in ItemCatalog.get_all():
		_simulation.player_inventory.add(item.id, 500)
	# The panel would cover some of the tiles to click.
	await _press(KEY_O)
	await _test_picking()
	await _test_undo_keys()
	await _test_copying()
	await _test_graphs()
	_test_controls_list()
	print("%d failures" % _failures)
	quit(_failures)


func _create() -> Simulation:
	var simulation := Simulation.new(WorldData.new())
	simulation.exploration.reveal(WorldData.START_TILE, 200)
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		simulation.research.mark_researched(technology)
	return simulation


## Every item there is: with the player, inside buildings, on conveyors, and what
## removing the buildings would give back.
func _count_items(simulation: Simulation) -> Dictionary[StringName, int]:
	var all := Inventory.new()
	var inventories: Array[Inventory] = [simulation.player_inventory]
	for machine: MachineState in simulation.machines.values():
		inventories.append(machine.input)
		if not machine.is_storage():
			inventories.append(machine.output)
	for inventory: Inventory in inventories:
		for item_id: StringName in inventory.get_item_ids():
			all.add(item_id, inventory.get_count(item_id))
	for belt: BeltState in simulation.belts.belts.values():
		for item: BeltState.Item in belt.items:
			all.add(item.id, 1)
	for splitter: SplitterState in simulation.belts.splitters.values():
		for item_id: StringName in splitter.items:
			all.add(item_id, 1)
	for building: PlacedBuilding in simulation.buildings.get_all():
		var refund: Dictionary[StringName, int] = building.get_refund()
		for item_id: StringName in refund:
			all.add(item_id, refund[item_id])
	var counts: Dictionary[StringName, int] = {}
	for item: ItemDefinition in ItemCatalog.get_all():
		counts[item.id] = all.get_count(item.id)
	return counts


## Nothing here makes or uses items, so their number must never change, whatever
## the player does. Also switches free building on and off.
func _test_random_undo() -> void:
	var simulation: Simulation = _create()
	for item: ItemDefinition in ItemCatalog.get_all():
		simulation.player_inventory.add(item.id, 6)
	# Far from the rest. While the items are in it, bringing buildings back is refused.
	var chest: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"warehouse"), Vector2i(75, 64), 0, true)
	var history := BuildHistory.new()
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var start: Dictionary[StringName, int] = _count_items(simulation)
	var ids: Array[StringName] = [&"conveyor", &"fast_conveyor", &"splitter", &"storage", &"warehouse", &"smelter", &"workbench"]
	var counts: Dictionary[String, int] = {"placed": 0, "removed": 0, "undone": 0, "refused": 0, "wrong": 0}
	for index: int in RANDOM_STEPS:
		var tile := Vector2i(random.randi_range(60, 69), random.randi_range(60, 69))
		var building: PlacedBuilding = simulation.buildings.get_at(tile)
		var roll: int = random.randi_range(0, 99)
		if roll < 40:
			var definition: BuildingDefinition = BuildingCatalog.find(ids[random.randi_range(0, ids.size() - 1)])
			building = simulation.place_building(definition, tile, random.randi_range(0, definition.get_rotation_count() - 1))
			if building != null:
				counts["placed"] += 1
				history.add_placed(building, random.randi_range(0, 2) == 0)
		elif roll < 60:
			if building != null:
				counts["removed"] += 1
				history.add_removed(simulation, building)
				simulation.remove_building(building.id)
		elif roll < 85:
			var is_empty: bool = history.is_empty()
			if history.undo(simulation):
				counts["undone"] += 1
			elif not is_empty:
				counts["refused"] += 1
		elif roll < 90:
			if building != null and building.get_next_upgrade() != null:
				simulation.upgrade_building(building.id)
		elif roll < 97:
			if building != null and simulation.machines.has(building.id):
				for item_id: StringName in simulation.player_inventory.get_item_ids():
					if simulation.machines[building.id].is_storage():
						simulation.insert_items(simulation.machines[building.id], item_id, random.randi_range(1, 100))
		elif roll == 97:
			simulation.free_building = not simulation.free_building
		elif roll == 98:
			for item_id: StringName in simulation.player_inventory.get_item_ids():
				simulation.insert_items(simulation.machines[chest.id], item_id, 100)
		elif roll == 99:
			simulation.machines[chest.id].input.move_all_to(simulation.player_inventory)
		for tick: int in 3:
			simulation.belts.tick()
		if _count_items(simulation) != start:
			counts["wrong"] += 1
	_expect(counts["wrong"] == 0, "random: no item created or lost in %d steps %s" % [RANDOM_STEPS, counts])
	_expect(counts["undone"] > 300 and counts["refused"] > 0, "random: enough was undone and refused")


## An upgraded smelter with everything set comes back the same.
func _test_restored_state() -> void:
	var simulation: Simulation = _create()
	var smelter: BuildingDefinition = BuildingCatalog.find(&"smelter")
	simulation.player_inventory.add(&"stone", 20)
	simulation.player_inventory.add(&"scrap", 5)
	simulation.player_inventory.add(&"iron_ingot", 10)
	simulation.player_inventory.add(&"mechanical_component", 4)
	var building: PlacedBuilding = simulation.place_building(smelter, Vector2i(64, 64), 0)
	_expect(simulation.upgrade_building(building.id), "restored: upgraded")
	var machine: MachineState = simulation.machines[building.id]
	machine.priority = BuildingDefinition.Priority.LOW
	machine.output_limit = 4
	machine.is_on = false
	simulation.set_recipe(machine, smelter.other_recipes[1])
	machine.input.add(&"coal", 3)
	var history := BuildHistory.new()
	history.add_removed(simulation, building)
	simulation.remove_building(building.id)
	simulation.player_inventory.remove(&"stone", 1)
	var before: Dictionary = simulation.to_dictionary()
	_expect(not history.undo(simulation) and simulation.to_dictionary() == before, "restored: not without its cost, and nothing changes")
	simulation.player_inventory.add(&"stone", 1)
	var count: int = simulation.progress._counts[&"built_smelter"]
	_expect(history.undo(simulation) and history.is_empty(), "restored: placed again")
	building = simulation.buildings.get_at(Vector2i(64, 64))
	machine = simulation.machines[building.id]
	_expect(building.upgrades == [false] and machine.duration == 80, "restored: upgraded, and as fast as research allows")
	_expect(machine.recipe == smelter.other_recipes[1] and machine.output_limit == 4 and not machine.is_on and machine.priority == BuildingDefinition.Priority.LOW, "restored: its settings")
	_expect(simulation.player_inventory.get_item_ids() == [&"coal"] and machine.input.get_total() == 0, "restored: what was inside stays with the player")
	_expect(simulation.progress._counts[&"built_smelter"] == count, "restored: doesn't count as built again")
	# Only one Research Station is allowed.
	simulation.free_building = true
	var station: BuildingDefinition = BuildingCatalog.find(&"research_station")
	building = simulation.place_building(station, Vector2i(68, 64), 0)
	history.add_removed(simulation, building)
	simulation.remove_building(building.id)
	simulation.place_building(station, Vector2i(68, 68), 0)
	_expect(not history.undo(simulation), "restored: never more than allowed")


func _test_limit() -> void:
	var simulation: Simulation = _create()
	simulation.free_building = true
	var history := BuildHistory.new()
	for index: int in 25:
		history.add_placed(simulation.place_building(BuildingCatalog.find(&"conveyor"), Vector2i(55 + index % 20, 66 + index / 20), 0))
	var undone: int = 0
	while history.undo(simulation):
		undone += 1
	_expect(undone == 20 and simulation.buildings.get_all().size() == 5, "limit: the last 20 are undone")


## Compares with what is counted here from the cycles.
func _test_production() -> void:
	var simulation: Simulation = _create()
	simulation.free_building = true
	simulation.place_building(BuildingCatalog.find(&"generator"), Vector2i(63, 62), 0)
	simulation.place_building(BuildingCatalog.find(&"smelter"), Vector2i(61, 59), 0)
	var generator: MachineState = simulation.machines.values()[0]
	var smelter: MachineState = simulation.machines.values()[1]
	var made: Array[int] = []
	for step: int in 75:
		var count: int = 0
		for tick: int in ProductionLog.STEP_TICKS:
			generator.input.add(&"coal", 1)
			if step < 5 or step > 30:
				smelter.input.add(&"iron_ore", 1)
			var before: int = smelter.output.get_total()
			simulation.tick()
			count += maxi(smelter.output.get_total() - before, 0)
			smelter.output.clear()
		made.append(count)
	var series: PackedInt32Array = simulation.production.get_series(&"iron_ingot")
	_expect(Array(series) == made.slice(-60) and made.max() > 0 and made.min() == 0, "production: as counted, for ten minutes")
	_expect(simulation.production.get_series(&"wire").is_empty(), "production: nothing for what isn't made")
	simulation.remove_building(smelter.building.id)
	for tick: int in 100:
		simulation.tick()
	_expect(simulation.production.get_series(&"iron_ingot").size() == 60, "production: stays when the machine is removed")
	for tick: int in 6000:
		simulation.tick()
	_expect(simulation.production.get_series(&"iron_ingot").is_empty(), "production: forgotten after ten minutes")


func _test_saves() -> void:
	var simulation: Simulation = _create()
	for index: int in 1234:
		if index % 50 == 0:
			simulation.production.record(&"iron_ingot", 2)
		simulation.production.tick()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(simulation.to_dictionary()))
	var loaded: Simulation = _create()
	_expect(loaded.load_dictionary(saved), "saves: loads")
	_expect(loaded.production.to_dictionary() == simulation.production.to_dictionary(), "saves: keeps the production")
	for change: Array in [["ticks", -1.0], ["ticks", 100.0], ["current", {"nothing": 1.0}], ["series", {"iron_ingot": [1.0]}], ["series", 3.0]]:
		var broken: Dictionary = saved.duplicate(true)
		broken["production"][change[0]] = change[1]
		_expect(not loaded.load_dictionary(broken), "saves: %s of %s is refused" % change)
	var old: Simulation = _create()
	_expect(SaveManager.load_game(old, "res://tests/data/save_v15.json") == OK, "saves: version 15 loads")
	_expect(old.buildings.get_all().size() > 20 and old.production.get_series(&"iron_ingot").is_empty(), "saves: without any production")
	var contents: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/save_v15.json"))
	var again: Dictionary = JSON.parse_string(JSON.stringify(old.to_dictionary()))
	again.erase("production")
	contents.erase("version")
	_expect(again["weather"] == null, "saves: version 15 has no weather")
	again.erase("weather")
	_expect(again["markers"] == [], "saves: version 15 has no markers")
	again.erase("markers")
	_expect(again["story"]["found"].is_empty(), "saves: version 15 has no logs without searched ruins")
	again.erase("story")
	_expect(again["workers"]["workers"].is_empty(), "saves: version 15 has no workers yet")
	again.erase("workers")
	_expect(again["combat"]["difficulty"] == "peaceful" and again["combat"]["enemies"].is_empty(), "saves: version 15 is peaceful")
	again.erase("combat")
	for building: Dictionary in again["buildings"]:
		_expect(building["damage"] == 0.0, "saves: %s of version 15 is whole" % building["type"])
		building.erase("damage")
	_expect(again["removed_props"] == [], "saves: version 15 has no props")
	again.erase("removed_props")
	_expect(again["gear"]["worn"].is_empty() and not again["gear"]["has_weight"] and not again["gear"]["has_wear"], "saves: version 15 has no gear, weight or wear")
	again.erase("gear")
	# Version 17 holds these in another way.
	_expect(again["world"] == {"generator": 1.0, "width": 128.0, "height": 128.0, "seed": 68.0}, "saves: version 15 gets the world of its time")
	var bits: PackedByteArray = Marshalls.base64_to_raw(contents["explored"])
	var is_same: bool = true
	for index: int in 128 * 128:
		var was_explored: bool = (bits[index / 8] >> (index % 8)) & 1 == 1
		is_same = is_same and old.exploration.is_explored(Vector2i(index % 128, index / 128)) == was_explored
	_expect(is_same, "saves: what version 15 explored is the same")
	var missing: Array = []
	for gatherable: GatherableData.Gatherable in old.gatherables.get_layout():
		if not gatherable.exists:
			missing.append([float(gatherable.tile.x), float(gatherable.tile.y)])
	_expect(missing == contents["missing_gatherables"], "saves: version 15 lacks the same gatherables")
	for key: String in ["world", "explored", "changed_gatherables"]:
		again.erase(key)
	for key: String in ["explored", "missing_gatherables"]:
		contents.erase(key)
	_expect(again == contents, "saves: everything else of version 15 is the same")


func _test_picking() -> void:
	await _place(&"conveyor", Vector2i(66, 63), 2)
	_bar.show_category(BuildingDefinition.Category.SURVIVAL)
	await _point_at(Vector2i(66, 63))
	await _press(KEY_Q)
	_expect(_placer._definition == BuildingCatalog.find(&"conveyor") and _placer._get_rotation() == 2, "Q: the conveyor with its rotation")
	_expect(_bar._shown == BuildingDefinition.Category.LOGISTICS and _bar._slots[_placer._definition].button_pressed, "Q: shown in the build bar")
	await _click_tile(Vector2i(67, 63))
	_expect(_simulation.buildings.get_at(Vector2i(67, 63)).rotation == 2, "Q: placed the same way")
	await _point_at(Vector2i(68, 66))
	await _press(KEY_Q)
	_expect(_placer.is_active(), "Q: nothing happens on empty ground")
	await _cancel()


func _test_undo_keys() -> void:
	var start: Dictionary[StringName, int] = _count_items(_simulation)
	var carried: Dictionary = _simulation.player_inventory.to_dictionary()
	# The two conveyors from before can also be undone.
	await _press_with_control(KEY_Z)
	_expect(_simulation.buildings.get_at(Vector2i(67, 63)) == null, "Ctrl+Z: the last conveyor is gone")
	await _drag_conveyors([Vector2i(66, 66), Vector2i(67, 66), Vector2i(68, 66), Vector2i(68, 65)])
	_expect(_simulation.buildings.get_at(Vector2i(68, 65)) != null, "Ctrl+Z: a line is there")
	await _press_with_control(KEY_Z)
	_expect(_simulation.buildings.get_all().size() == 1, "Ctrl+Z: the whole line at once")
	carried[&"scrap"] = carried[&"scrap"] + BuildingCatalog.find(&"conveyor").cost[&"scrap"]
	_expect(_simulation.player_inventory.to_dictionary() == carried, "Ctrl+Z: everything is back")
	await _build(&"storage", Vector2i(66, 66))
	_simulation.insert_items(_machine(Vector2i(66, 66)), &"coal", 30)
	await _point_at(Vector2i(66, 66))
	await _press(KEY_X)
	_expect(not _simulation.buildings.get_at(Vector2i(66, 66)) and _simulation.player_inventory.get_count(&"coal") == 500, "X: storage removed")
	await _press_with_control(KEY_Z)
	_expect(_simulation.buildings.get_at(Vector2i(66, 66)) != null, "Ctrl+Z: storage is back")
	await _press_with_control(KEY_Z)
	_expect(_simulation.buildings.get_at(Vector2i(66, 66)) == null, "Ctrl+Z: and then it was never placed")
	await _press_with_control(KEY_Z)
	_expect(_simulation.buildings.get_at(Vector2i(66, 63)) == null, "Ctrl+Z: nor the first conveyor")
	await _press_with_control(KEY_Z)
	_expect(_bar._status.text == "Nothing to undo", "Ctrl+Z: nothing is left")
	_expect(_count_items(_simulation) == start, "Ctrl+Z: no item created or lost")
	# Not onto the player.
	var under: Vector2i = Grid.screen_to_tile(_player.global_position)
	_placer._history.add_removed(_simulation, _simulation.buildings.place(BuildingCatalog.find(&"storage"), under, 0))
	_simulation.remove_building(_simulation.buildings.get_at(under).id)
	await _press_with_control(KEY_Z)
	_expect(_simulation.buildings.get_at(under) == null and _bar._status.text.begins_with("Something is in the way"), "Ctrl+Z: not onto the player")
	_simulation.load_dictionary(JSON.parse_string(JSON.stringify(_simulation.to_dictionary())))
	_expect(_placer._history.is_empty(), "Ctrl+Z: nothing from before loading")


func _test_copying() -> void:
	await _walk_to(Vector2i(64, 63))
	var first: Vector2i = Vector2i(65, 65)
	var second := Vector2i(61, 63)
	for tile: Vector2i in [first, second]:
		_simulation.place_building(BuildingCatalog.find(&"smelter"), tile, 0)
	_simulation.place_building(BuildingCatalog.find(&"generator"), Vector2i(66, 62), 0)
	var far := Vector2i(74, 64)
	_simulation.place_building(BuildingCatalog.find(&"smelter"), far, 0)
	var steel: RecipeDefinition = BuildingCatalog.find(&"smelter").other_recipes[1]
	await _point_at(second)
	await _press_with_control(KEY_V)
	_expect(_bar._status.text.begins_with("Copy settings"), "Ctrl+V: nothing to paste yet")
	var from: MachineState = _machine(first)
	_simulation.set_recipe(from, steel)
	from.priority = BuildingDefinition.Priority.HIGH
	from.output_limit = 7
	_machine(second).input.add(&"iron_ore", 5)
	var start: Dictionary[StringName, int] = _count_items(_simulation)
	await _point_at(first)
	await _press_with_control(KEY_C)
	await _point_at(second)
	await _press_with_control(KEY_V)
	_expect(_machine(second).get_settings() == from.get_settings() and _machine(second).recipe == steel, "Ctrl+V: the same settings")
	_expect(_count_items(_simulation) == start and _machine(second).input.get_total() == 0, "Ctrl+V: the player gets what no longer fits")
	await _point_at(Vector2i(66, 62))
	await _press_with_control(KEY_V)
	_expect(_machine(Vector2i(66, 62)).output_limit == 0 and _bar._status.text.contains("Smelter"), "Ctrl+V: not to another type")
	await _point_at(far)
	await _press_with_control(KEY_V)
	_expect(_machine(far).recipe != steel and _bar._status.text == "Too far away", "Ctrl+V: not from far away")


func _test_graphs() -> void:
	var overview: FactoryOverview = _main.get_node("Interface/FactoryOverview")
	for index: int in 1500:
		if index % 100 < 50:
			_simulation.production.record(&"iron_ingot", 1)
		_simulation.production.tick()
	await _press(KEY_TAB)
	var graph: ProductionGraph = overview._item_graphs[&"iron_ingot"]
	_expect(graph.is_visible_in_tree() and graph.amounts.size() == 60 and graph.get_highest() == 50, "graph: shows the ingots")
	_expect(graph.tooltip_text == "Made in the last 10 minutes, at most 300/min", "graph: %s" % graph.tooltip_text)
	_expect(not overview._item_graphs[&"wire"].visible, "graph: none for what wasn't made")
	await _press(KEY_TAB)


func _test_controls_list() -> void:
	var inputs: Array = ControlsPanel.CONTROLS.map(func(control: Array) -> String: return control[0])
	_expect(inputs.has("Q") and inputs.has("Ctrl+Z") and inputs.has("Ctrl+C / Ctrl+V"), "F1 lists the new keys")


## With the mouse, turned `rotation` times first.
func _place(id: StringName, tile: Vector2i, rotation: int) -> void:
	await _choose(BuildingCatalog.find(id))
	for turn: int in rotation:
		await _press(KEY_R)
	await _click_tile(tile)
	await _cancel()


func _point_at(tile: Vector2i) -> void:
	await _move_mouse(root.get_canvas_transform() * Grid.tile_to_screen(tile))


func _press_with_control(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.ctrl_pressed = true
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await _wait(2)
