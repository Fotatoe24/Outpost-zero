extends SceneTree
## Checks farms, Water Purifiers, shelter supplies and saves in the simulation,
## and runs a whole supply chain for three days without any input.

const SAVE_PATH := "user://test_food_and_water.json"
const DAY_TICKS := 6000
const CROP_TICKS := 2400

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_farm()
	_test_farm_rates()
	_test_purifier()
	_test_shelter_supplies()
	_test_automatic_use()
	_test_drinking_order()
	_test_hands_free_day()
	_test_supply_chain()
	_test_saves()
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_farm() -> void:
	var simulation := _create()
	var farm: MachineState = _place(simulation, &"farm", Vector2i(65, 65))
	_expect(simulation.is_solid(Vector2i(65, 65)) and simulation.is_solid(Vector2i(66, 66)), "farm: 2x2, can't be walked through")
	_run_ticks(simulation, 100)
	_expect(farm.status == MachineState.Status.NO_INPUT and farm.progress == 0, "farm: nothing grows without water")
	_expect(Diagnostics.get_stopped_machines(simulation).has(farm), "farm: which is reported")
	_expect(Diagnostics.explain(simulation, farm) == "Waiting for untreated water: needs 0.5/min", "farm: %s" % Diagnostics.explain(simulation, farm))
	farm.input.add(&"water", 1)
	_run_ticks(simulation, CROP_TICKS / 2 - 1)
	_expect(farm.input.get_total() == 1, "farm: the first water lasts 2 minutes")
	_run_ticks(simulation, 1)
	_expect(farm.input.get_total() == 0 and farm.progress == CROP_TICKS / 2, "farm: then half the crop has grown")
	_run_ticks(simulation, 1500)
	_expect(farm.progress == CROP_TICKS / 2 and farm.status == MachineState.Status.NO_INPUT, "farm: and waits for more")
	_expect(Diagnostics.is_stopped(farm), "farm: reported as stopped")
	farm.input.add(&"water", 1)
	_run_ticks(simulation, CROP_TICKS / 2 - 1)
	_expect(farm.output.get_total() == 0, "farm: no food too early")
	_run_ticks(simulation, 1)
	_expect(farm.output.get_count(&"food") == 2 and farm.input.get_total() == 0, "farm: 2 food for 2 water after 4 minutes")
	farm.input.add(&"water", 99)
	_expect(farm.input.get_total() == 10, "farm: holds 10 water")
	farm.output.add(&"food", 7)
	_run_ticks(simulation, 100)
	_expect(farm.status == MachineState.Status.OUTPUT_FULL, "farm: stops without room for 2 more")
	_expect(Diagnostics.explain(simulation, farm).begins_with("Output full"), "farm: says so")
	farm.output.remove(&"food", 1)
	_run_ticks(simulation, CROP_TICKS)
	_expect(farm.output.get_count(&"food") == 10, "farm: holds 10 food")
	_expect(farm.accepts(&"water") and not farm.accepts(&"clean_water") and not farm.accepts(&"wood"), "farm: only takes untreated water")


## Crops take longer than the minute that is measured.
func _test_farm_rates() -> void:
	var simulation := _create()
	var farm: MachineState = _place(simulation, &"farm", Vector2i(65, 65))
	farm.input.add(&"water", 10)
	_run_ticks(simulation, 600)
	var is_steady: bool = true
	for index: int in 60:
		_run_ticks(simulation, 100)
		is_steady = is_steady and is_equal_approx(Diagnostics.get_total_made(simulation, &"food"), 0.5)
		is_steady = is_steady and is_equal_approx(Diagnostics.get_total_used(simulation, &"water"), 0.5)
		is_steady = is_steady and not Diagnostics.is_stopped(farm)
	_expect(is_steady, "farm: always 0.5 food and water per minute while growing")
	_expect(Diagnostics.format_rate(0.5) == "0.5/min", "farm: shown as 0.5/min")


func _test_purifier() -> void:
	var simulation := _create()
	var purifier: MachineState = _place(simulation, &"water_purifier", Vector2i(65, 65))
	purifier.input.add(&"water", 10)
	_run_ticks(simulation, 100)
	_expect(purifier.status == MachineState.Status.NO_POWER, "purifier: needs power")
	_expect(Diagnostics.explain(simulation, purifier) == "No power: no generator in range", "purifier: says so")
	_place(simulation, &"generator", Vector2i(63, 65)).input.add(&"coal", 20)
	_run_ticks(simulation, 99)
	_expect(purifier.output.get_total() == 0, "purifier: nothing after 9.9 s")
	_run_ticks(simulation, 1)
	_expect(purifier.output.get_count(&"clean_water") == 1 and purifier.input.get_total() == 9, "purifier: 1 clean for 1 untreated after 10 s")
	_expect(simulation.get_power_networks()[0].used_kw == 10, "purifier: uses 10 kW")
	_run_ticks(simulation, 600)
	_expect(is_equal_approx(Diagnostics.get_total_made(simulation, &"clean_water"), 6.0), "purifier: 6 per minute")
	_run_ticks(simulation, 600)
	_expect(purifier.output.get_count(&"clean_water") == 10 and purifier.status == MachineState.Status.OUTPUT_FULL, "purifier: full at 10")
	purifier.output.remove(&"clean_water", 1)
	_run_ticks(simulation, 20)
	_expect(purifier.status == MachineState.Status.NO_INPUT, "purifier: or out of water")


func _test_shelter_supplies() -> void:
	var simulation := _create()
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(66, 64))
	for item: ItemDefinition in ItemCatalog.get_all():
		simulation.player_inventory.add(item.id, 15)
		simulation.insert_items(shelter, item.id, 15)
		var expected: int = 10 if item.id in [&"food", &"clean_water", &"meal"] else 0
		var held: int = simulation.player_inventory.get_count(item.id)
		_expect(shelter.input.get_count(item.id) == expected and held == 15 - expected, "shelter by hand: %d %s" % [expected, item.id])
	_expect(is_equal_approx(Diagnostics.get_supply_minutes(simulation, shelter, ItemCatalog.find(&"food")), 37.5), "shelter: food for 37.5 minutes")
	_expect(is_equal_approx(Diagnostics.get_supply_minutes(simulation, shelter, ItemCatalog.find(&"clean_water")), 35.0), "shelter: water for 35 minutes")
	simulation.remove_building(shelter.building.id)
	_expect(simulation.player_inventory.get_count(&"food") == 15, "shelter: gives its supplies back when removed")
	for item: ItemDefinition in ItemCatalog.get_all():
		simulation = _create()
		shelter = _place(simulation, &"shelter", Vector2i(66, 64))
		simulation.player_position = Vector2(20.5, 20.5)
		_place(simulation, &"conveyor", Vector2i(65, 64))
		_place(simulation, &"storage", Vector2i(64, 64)).input.add(item.id, 1)
		var belt: BeltState = simulation.belts.belts[simulation.buildings.get_at(Vector2i(65, 64)).id]
		var sent: int = 0
		for index: int in 400:
			if belt.has_room_at(0) and sent < 14:
				belt.items.append(BeltState.Item.new(item.id, 0, 0))
				sent += 1
			simulation.tick()
		var expected: int = 10 if item.id in [&"food", &"clean_water", &"meal"] else 0
		_expect(shelter.input.get_total() == expected and belt.items.size() == sent - expected, "shelter by conveyor: %d %s" % [expected, item.id])


func _test_automatic_use() -> void:
	var simulation := _create()
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(66, 64))
	shelter.input.add(&"food", 10)
	shelter.input.add(&"clean_water", 10)
	var used: Array[StringName] = []
	simulation.supply_used.connect(func(item: ItemDefinition) -> void: used.append(item.id))
	simulation.player_position = Vector2(66.0 - 8.01, 64.5)
	simulation.survival.set_all(40)
	_run_ticks(simulation, 5)
	_expect(used.is_empty(), "nothing more than 8 tiles away")
	simulation.player_position.x = 66.0 - 7.99
	simulation.survival.set_all(51)
	_run_ticks(simulation, 5)
	_expect(used.is_empty(), "nor above 50")
	simulation.survival.set_all(50)
	_run_ticks(simulation, 1)
	_expect(used == [&"food", &"clean_water"], "both as soon as they drop below 50, within 8 tiles")
	_expect(roundi(_value(simulation, Survival.Need.FOOD)) == 75 and roundi(_value(simulation, Survival.Need.WATER)) == 85, "food gives 25, clean water 35")
	_run_ticks(simulation, 50)
	_expect(used.size() == 2 and shelter.input.get_count(&"food") == 9, "only one of each")
	_expect(_value(simulation, Survival.Need.HEALTH) >= 50.0, "clean water costs no health")

	# Two shelters: the nearest that has something.
	var near: MachineState = _place(simulation, &"shelter", Vector2i(60, 66))
	near.input.add(&"food", 1)
	for expected: Array in [[0, 9], [0, 8]]:
		simulation.survival.set_all(49)
		_run_ticks(simulation, 1)
		_expect([near.input.get_count(&"food"), shelter.input.get_count(&"food")] == expected, "two shelters hold %s" % [expected])
	_expect(shelter.input.get_count(&"clean_water") == 7, "water comes from the one that has some")

	# Asleep.
	simulation = _create()
	shelter = _place(simulation, &"shelter", Vector2i(66, 64))
	shelter.input.add(&"food", 3)
	shelter.input.add(&"clean_water", 3)
	simulation.player_position = Vector2(65.5, 64.5)
	simulation.clock.ticks = 4300
	simulation.is_gathering = true
	simulation.survival.set_all(51)
	_run_ticks(simulation, 600)
	_expect(simulation.is_sleeping and shelter.input.get_count(&"food") == 2 and shelter.input.get_count(&"clean_water") == 2, "also while sleeping")


func _test_drinking_order() -> void:
	var simulation := _create()
	simulation.survival.set_all(20)
	simulation.player_inventory.add(&"water", 1)
	simulation.player_inventory.add(&"clean_water", 1)
	_expect(simulation.consume(Survival.Need.WATER).id == &"clean_water", "clean water first")
	_expect(is_equal_approx(_value(simulation, Survival.Need.WATER), 55.0) and _value(simulation, Survival.Need.HEALTH) == 20.0, "gives 35 and costs no health")
	_expect(simulation.consume(Survival.Need.WATER).id == &"water" and _value(simulation, Survival.Need.HEALTH) == 15.0, "then untreated water")


func _test_hands_free_day() -> void:
	# Ignoring all needs for a day.
	var simulation := _create()
	_run_ticks(simulation, DAY_TICKS + 100)
	_expect(_get_minutes(simulation) == 9 and not _is_done(simulation), "a day without any supplies stays at 9 of 10 minutes")
	# With a shelter, and different ways to start over.
	for interruption: String in ["none", "eating", "drinking", "death"]:
		simulation = _create()
		var shelter: MachineState = _place(simulation, &"shelter", Vector2i(66, 64))
		shelter.input.add(&"food", 10)
		shelter.input.add(&"clean_water", 10)
		simulation.player_inventory.add(&"food", 1)
		simulation.player_inventory.add(&"water", 1)
		_run_ticks(simulation, DAY_TICKS - 100)
		_expect(_get_minutes(simulation) == 9 and not _is_done(simulation), "9 of 10 minutes just before a day")
		match interruption:
			"eating":
				simulation.consume(Survival.Need.FOOD)
			"drinking":
				simulation.consume(Survival.Need.WATER)
			"death":
				simulation.survival.set_all(0)
		_run_ticks(simulation, 100)
		_expect(_is_done(simulation) == (interruption == "none"), "after a day with interruption: %s" % interruption)
		if interruption != "none":
			_expect(_get_minutes(simulation) == 0, "starts over at 0")
			_run_ticks(simulation, DAY_TICKS)
			_expect(_is_done(simulation), "and is done a day later")


## Collector -> farm and purifier -> shelter, with a coal drill for the generator.
func _test_supply_chain() -> void:
	var simulation := _create()
	var generator: MachineState = _place(simulation, &"generator", Vector2i(63, 62))
	generator.input.add(&"coal", 20)
	_place(simulation, &"drill", Vector2i(66, 57))
	_place_belts(simulation, [Vector2i(66, 59), Vector2i(66, 62), Vector2i(63, 62)])
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(67, 64))
	_place(simulation, &"water_collector", Vector2i(70, 62))
	var purifier: MachineState = _place(simulation, &"water_purifier", Vector2i(68, 62))
	var farm: MachineState = _place(simulation, &"farm", Vector2i(66, 67))
	_place_belts(simulation, [Vector2i(69, 62), Vector2i(68, 62)])
	_place_belts(simulation, [Vector2i(68, 63), Vector2i(68, 64)])
	_place_belts(simulation, [Vector2i(70, 63), Vector2i(70, 67), Vector2i(67, 67)])
	_place_belts(simulation, [Vector2i(67, 66), Vector2i(67, 65)])

	var eaten: Dictionary[StringName, int] = {&"food": 0, &"clean_water": 0}
	simulation.supply_used.connect(func(item: ItemDefinition) -> void: eaten[item.id] += 1)
	var deaths: Array[bool] = []
	simulation.player_died.connect(func(_lost: Dictionary, is_at_shelter: bool) -> void: deaths.append(is_at_shelter))
	var lowest: Dictionary[Survival.Need, float] = {}
	var burned: int = 0
	var is_balanced: bool = true
	for tick: int in DAY_TICKS * 3:
		var generator_before: int = generator.progress
		simulation.tick()
		burned += int(generator.progress < generator_before)
		for need: Survival.Need in Survival.NAMES:
			lowest[need] = minf(lowest.get(need, 100.0), _value(simulation, need))
		# Untreated water becomes clean water, or food at two moments of growth.
		var growing: int = farm.progress * 2 / CROP_TICKS
		var expected: Dictionary[StringName, int] = {
			&"coal": 20 + _count(simulation, "made_coal") - burned,
			&"water": _count(simulation, "made_water") - _count(simulation, "made_clean_water") - _count(simulation, "made_food") - growing,
			&"clean_water": _count(simulation, "made_clean_water") - eaten[&"clean_water"],
			&"food": _count(simulation, "made_food") - eaten[&"food"],
		}
		for item: ItemDefinition in ItemCatalog.get_all():
			is_balanced = is_balanced and _count_everywhere(simulation, item.id) == expected.get(item.id, 0)
	print("      lowest in 3 days: %s, used: %s, coal burned: %d" % [lowest, eaten, burned])
	print("      made: %d food, %d clean water, %d untreated water" % [
		_count(simulation, "made_food"), _count(simulation, "made_clean_water"), _count(simulation, "made_water")
	])
	_expect(is_balanced, "supply chain: every item accounted for in every tick")
	_expect(deaths.is_empty(), "supply chain: nobody dies")
	for need: Survival.Need in lowest:
		_expect(lowest[need] >= 40.0, "supply chain: %s never below 40" % Survival.NAMES[need])
	_expect(eaten[&"food"] >= 6 and eaten[&"clean_water"] >= 6, "supply chain: the player lives on it")
	_expect(shelter.input.get_count(&"food") >= 8 and shelter.input.get_count(&"clean_water") >= 9, "supply chain: the shelter is full in the end")
	_expect(generator.input.get_total() > 10 and purifier.status != MachineState.Status.NO_POWER, "supply chain: with coal to spare")
	_expect(_is_done(simulation), "supply chain: a full day hands-free")


func _test_saves() -> void:
	var simulation := _create()
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(66, 64))
	shelter.input.add(&"food", 7)
	shelter.input.add(&"clean_water", 6)
	var farm: MachineState = _place(simulation, &"farm", Vector2i(62, 66))
	farm.input.add(&"water", 5)
	_run_ticks(simulation, 4000)
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "same after loading")
	_run_ticks(simulation, 2500)
	_run_ticks(loaded, 2500)
	_expect(_to_text(loaded) == _to_text(simulation), "and continues exactly the same")
	_expect(_is_done(loaded), "including the day without eating by hand")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"no hands-free time": func(contents: Dictionary) -> void: contents.erase("hands_free_ticks"),
		"negative hands-free time": func(contents: Dictionary) -> void: contents["hands_free_ticks"] = -1.0,
		"no supplied needs": func(contents: Dictionary) -> void: contents.erase("supplied_needs"),
		"an unknown need": func(contents: Dictionary) -> void: contents["supplied_needs"] = ["sleep"],
		"a need of wrong type": func(contents: Dictionary) -> void: contents["supplied_needs"] = [1.0],
		"wood in the shelter": func(contents: Dictionary) -> void: contents["machines"][0]["input"] = {"wood": 1.0},
	}
	var before: String = _to_text(loaded)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(contents))
		file.close()
		var is_rejected: bool = SaveManager.load_game(loaded, SAVE_PATH) == ERR_FILE_CORRUPT
		_expect(is_rejected and _to_text(loaded) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(SAVE_PATH)

	# Written by version 7, with a shelter, on day 2 at 10:00.
	_expect(SaveManager.load_game(loaded, "res://tests/data/save_v7.json") == OK, "version 7 loads")
	_expect(loaded.clock.get_day() == 2 and loaded.clock.get_time_text() == "10:00", "version 7: same time")
	_expect(loaded.player_inventory.get_count(&"food") == 5 and loaded.player_inventory.get_count(&"water") == 3, "version 7: same items")
	shelter = loaded.machines[loaded.buildings.get_at(Vector2i(67, 64)).id]
	_expect(shelter.input.get_total() == 0, "version 7: the shelter starts without supplies")
	loaded.player_inventory.add(&"clean_water", 1)
	loaded.insert_items(shelter, &"food", 5)
	loaded.insert_items(shelter, &"clean_water", 1)
	loaded.survival.set_all(45)
	loaded.player_position = Vector2(66.5, 64.5)
	_run_ticks(loaded, 1)
	_expect(shelter.input.get_count(&"food") == 4 and shelter.input.get_count(&"clean_water") == 0, "version 7: and can be used")


## What is only visible in the game: sprites, icons and the shelter's panel.
func _test_in_game() -> void:
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var runner: SimulationRunner = main.get_node("SimulationRunner")
	runner.set_physics_process(false)
	var simulation: Simulation = runner.simulation
	simulation.free_building = true
	var farm: MachineState = _place(simulation, &"farm", Vector2i(66, 66))
	var view: Building = (main.get_node("BuildingManager") as BuildingManager)._views[farm.building.id]
	farm.input.add(&"water", 1)
	for minute: int in 5:
		await _wait(2)
		var shown: String = view._sprite.texture.resource_path.get_file()
		# The second water arrives after minute 3 of waiting for it.
		var expected: String = "farm_%d.png" % [0, 1, 2, 2, 3][minute]
		_expect(shown == expected, "minute %d: shows %s" % [minute, shown])
		if minute == 3:
			farm.input.add(&"water", 1)
		_run_ticks(simulation, 600)
	await _wait(2)
	_expect(view._sprite.texture.resource_path.get_file() == "farm_0.png", "planted again after the harvest")
	farm.output.add(&"food", 8)
	_run_ticks(simulation, 20)
	await _wait(2)
	_expect(view._sprite.texture.resource_path.get_file() == "farm_3.png", "ripe while there is no room")

	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(62, 62))
	shelter.input.add(&"food", 4)
	shelter.input.add(&"clean_water", 10)
	var panel: MachinePanel = main.get_node("Interface/MachinePanel")
	panel._open(shelter)
	_expect(panel._input_slots.size() == 3, "the shelter's panel has three items")
	_expect(panel._notes.text == "Food lasts 15 min\nClean water lasts 35 min\nMeal lasts 0 min" and panel._input_slots[&"food"].get_count_text() == "4/10", panel._notes.text)
	panel._open(farm)
	_expect(not panel._storage.visible and panel._rate.get_text().ends_with("/ 0.5 per min"), "farm panel: %s" % panel._rate.get_text())
	panel.close()
	var icons: SupplyIconView = main.get_node("SupplyIcons")
	simulation.survival.set_all(45)
	_run_ticks(simulation, 1)
	_expect(icons._icons.size() == 2, "an icon for food and one for water")
	icons._process(SupplyIconView.SECONDS)
	_expect(icons._icons.is_empty(), "which disappear")


func _create() -> Simulation:
	var simulation := Simulation.new(_world_data)
	simulation.free_building = true
	simulation.exploration.reveal(WorldData.START_TILE, 100)
	return simulation


## Null for conveyors.
func _place(simulation: Simulation, id: StringName, tile: Vector2i, rotation: int = 0) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, rotation)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
		return null
	return simulation.machines.get(building.id)


## Conveyors through all corners. The last tile is the building they lead to.
func _place_belts(simulation: Simulation, corners: Array[Vector2i]) -> void:
	for index: int in corners.size() - 1:
		var step: Vector2i = (corners[index + 1] - corners[index]).sign()
		var tile: Vector2i = corners[index]
		while tile != corners[index + 1]:
			_place(simulation, &"conveyor", tile, Grid.DIRECTIONS.find(step))
			tile += step


func _count_everywhere(simulation: Simulation, item_id: StringName) -> int:
	var total: int = simulation.player_inventory.get_count(item_id)
	for machine: MachineState in simulation.machines.values():
		total += machine.input.get_count(item_id)
		if not machine.is_storage():
			total += machine.output.get_count(item_id)
	for belt: BeltState in simulation.belts.belts.values():
		for item: BeltState.Item in belt.items:
			total += int(item.id == item_id)
	return total


func _count(simulation: Simulation, counter: String) -> int:
	return simulation.progress._counts.get(StringName(counter), 0)


func _get_minutes(simulation: Simulation) -> int:
	return _count(simulation, "hands_free_minutes")


func _is_done(simulation: Simulation) -> bool:
	return simulation.progress._done.has(&"hands_free_day")


func _value(simulation: Simulation, need: Survival.Need) -> float:
	return simulation.survival.get_value(need)


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _wait(frames: int) -> void:
	for index: int in frames:
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
