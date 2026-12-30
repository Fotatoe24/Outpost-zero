extends SceneTree
## Checks each objective on its own, out of order and at its limits, as well as
## saves, the panel, the top bar and the controls list.

const SAVE_PATH := "user://test_objectives.json"

var _failures: int = 0
var _world_data := WorldData.new()
## Objective ID -> function that does it, from nothing, in a given simulation.
var _actions: Dictionary[StringName, Callable] = {
	&"welcome_worker": func(simulation: Simulation) -> void: _welcome(simulation, 1),
	&"give_jobs": func(simulation: Simulation) -> void:
		_welcome(simulation, 3)
		for index: int in 3:
			var smelter: MachineState = _build(simulation, &"smelter", Vector2i(61 + index * 3, 69))
			simulation.workers.assign(simulation.workers.get_all()[index], simulation.workers.settings.jobs[0], [smelter.building.id]),
	&"gather_wood": func(simulation: Simulation) -> void: _gather(simulation, &"wood", 20),
	&"build_workbench": func(simulation: Simulation) -> void: _build(simulation, &"workbench", Vector2i(65, 65)),
	&"gather_stone_and_scrap": func(simulation: Simulation) -> void:
		_gather(simulation, &"scrap", 15)
		_gather(simulation, &"stone", 30),
	&"make_tool": func(simulation: Simulation) -> void:
		var workbench: MachineState = _build(simulation, &"workbench", Vector2i(65, 65))
		simulation.set_recipe(workbench, ItemCatalog.find(&"axe_scrap").gear.recipe)
		workbench.input.add(&"scrap", 5)
		workbench.input.add(&"wood", 2)
		_run_ticks(simulation, 110),
	&"repair_tool": func(simulation: Simulation) -> void:
		_build(simulation, &"workbench", Vector2i(65, 65))
		simulation.gear.has_wear = true
		simulation.player_inventory.add(&"axe_scrap", 1)
		simulation.gear.wear(&"axe_scrap")
		simulation.gear.use_tool(&"axe")
		simulation.player_inventory.add(&"scrap", 1)
		simulation.player_inventory.add(&"wood", 1)
		simulation.player_position = Vector2(66.5, 65.5)
		simulation.repair_gear(),
	&"build_generator_and_smelter": func(simulation: Simulation) -> void:
		_build(simulation, &"smelter", Vector2i(61, 63))
		_build(simulation, &"generator", Vector2i(65, 65)),
	&"fuel_generator": func(simulation: Simulation) -> void:
		var generator: MachineState = _build(simulation, &"generator", Vector2i(65, 65))
		_gather(simulation, &"coal", 2)
		simulation.insert_items(generator, &"coal", 1),
	&"smelt_ingots": func(simulation: Simulation) -> void:
		_power(simulation)
		_build(simulation, &"smelter", Vector2i(61, 63)).input.add(&"iron_ore", 6)
		_run_ticks(simulation, 610),
	&"craft_components": func(simulation: Simulation) -> void:
		_build(simulation, &"workbench", Vector2i(65, 65)).input.add(&"iron_ingot", 6)
		_run_ticks(simulation, 310),
	&"cook_meal": func(simulation: Simulation) -> void:
		_power(simulation)
		var kitchen: MachineState = _build(simulation, &"kitchen", Vector2i(61, 63))
		kitchen.input.add(&"food", 2)
		kitchen.input.add(&"clean_water", 1)
		_run_ticks(simulation, 210),
	&"use_sensor": func(simulation: Simulation) -> void:
		_power(simulation)
		var smelter: MachineState = _build(simulation, &"smelter", Vector2i(61, 63))
		var storage: MachineState = _build(simulation, &"storage", Vector2i(65, 65))
		var sensor: MachineState = _build(simulation, &"sensor", Vector2i(66, 65))
		smelter.is_on = false
		simulation.sensors.watch(sensor, storage.building)
		sensor.sensor.item_id = &"iron_ingot"
		simulation.sensors.toggle(sensor, smelter.building)
		_run_ticks(simulation, 10),
	&"build_iron_drill": func(simulation: Simulation) -> void: _build(simulation, &"drill", Vector2i(57, 61)),
	&"build_campfire": func(simulation: Simulation) -> void: _build(simulation, &"campfire", Vector2i(65, 65)),
	&"build_water_collector": func(simulation: Simulation) -> void:
		_build(simulation, &"water_collector", Vector2i(65, 65)),
	&"build_shelter": func(simulation: Simulation) -> void: _build(simulation, &"shelter", Vector2i(65, 65)),
	&"survive_night": func(simulation: Simulation) -> void:
		while not simulation.clock.is_nightfall():
			simulation.tick()
		while simulation.clock.is_night():
			simulation.tick(),
	&"convey_ore": func(simulation: Simulation) -> void:
		_power(simulation)
		_build(simulation, &"drill", Vector2i(57, 61))
		_build(simulation, &"conveyor", Vector2i(59, 61))
		_build(simulation, &"smelter", Vector2i(60, 61))
		_run_ticks(simulation, 350),
	&"convey_ingots": func(simulation: Simulation) -> void:
		_power(simulation)
		_build(simulation, &"smelter", Vector2i(60, 61)).input.add(&"iron_ore", 1)
		_build(simulation, &"conveyor", Vector2i(62, 61))
		_build(simulation, &"storage", Vector2i(63, 61))
		_run_ticks(simulation, 150),
	&"convey_coal": func(simulation: Simulation) -> void:
		_power(simulation)
		_build(simulation, &"drill", Vector2i(67, 56))
		_build(simulation, &"conveyor", Vector2i(69, 56))
		_build(simulation, &"generator", Vector2i(70, 56))
		_run_ticks(simulation, 350),
	&"ingots_per_minute": func(simulation: Simulation) -> void:
		_power(simulation)
		var smelter: MachineState = _build(simulation, &"smelter", Vector2i(61, 63))
		for index: int in 6:
			smelter.add_from_belt(&"iron_ore")
		_run_ticks(simulation, 610),
	&"find_ruin": func(simulation: Simulation) -> void:
		var ruin: RuinData.Ruin = simulation.ruins.get_all().filter(
			func(one: RuinData.Ruin) -> bool: return not one.is_searched
		)[0]
		simulation.player_position = Vector2(ruin.tile) + Vector2(1.0, 2.5)
		simulation.is_gathering = true
		_run_ticks(simulation, 51)
		simulation.is_gathering = false,
	&"make_detector": func(simulation: Simulation) -> void:
		var workbench: MachineState = _build(simulation, &"workbench", Vector2i(61, 63))
		simulation.set_recipe(workbench, load("res://data/recipes/make_detector.tres"))
		workbench.input.add(&"circuit", 2)
		workbench.input.add(&"mechanical_component", 2)
		_run_ticks(simulation, 105),
	# This world has neither. tests/test_radiation.gd does them for real.
	&"search_hospital": func(simulation: Simulation) -> void: simulation.progress.add(&"searched_hospital"),
	&"repair_pump": func(simulation: Simulation) -> void: simulation.progress.add(&"repaired_pump"),
	# There are no vehicles here, either. tests/test_vehicles.gd does them for real.
	&"repair_vehicle": func(simulation: Simulation) -> void: simulation.progress.add(&"repaired_vehicle"),
	&"drive_vehicle": func(simulation: Simulation) -> void: simulation.progress.add(&"driven_tiles", 200),
	&"build_rich_drill": func(simulation: Simulation) -> void:
		simulation.player_position = Vector2(101.5, 100.5)
		simulation.tick()
		_build(simulation, &"drill", Vector2i(101, 95)),
	&"make_steel": func(simulation: Simulation) -> void:
		_power(simulation)
		var smelter: MachineState = _build(simulation, &"smelter", Vector2i(61, 63))
		simulation.set_recipe(smelter, smelter.definition.other_recipes[1])
		for index: int in 2:
			smelter.input.add(&"iron_ingot", 10)
			smelter.input.add(&"coal", 5)
			_run_ticks(simulation, 1010),
	&"make_circuits": func(simulation: Simulation) -> void:
		_power(simulation)
		var assembler: MachineState = _build(simulation, &"assembler", Vector2i(61, 63))
		simulation.set_recipe(assembler, assembler.definition.other_recipes[0])
		for index: int in 3:
			assembler.input.add(&"wire", 12)
			assembler.input.add(&"iron_ingot", 4)
			_run_ticks(simulation, 410),
	&"build_research_station": func(simulation: Simulation) -> void:
		_build(simulation, &"research_station", Vector2i(65, 65)),
	&"research_technology": func(simulation: Simulation) -> void:
		_power(simulation)
		_build(simulation, &"research_station", Vector2i(61, 63))
		for technology: TechnologyDefinition in TechnologyCatalog.get_all():
			if simulation.choose_technology(technology):
				break
		_run_ticks(simulation, 1000),
	&"build_farm": func(simulation: Simulation) -> void: _build(simulation, &"farm", Vector2i(65, 65)),
	&"build_water_purifier": func(simulation: Simulation) -> void:
		_build(simulation, &"water_purifier", Vector2i(65, 65)),
	&"convey_food": func(simulation: Simulation) -> void:
		var farm: MachineState = _build(simulation, &"farm", Vector2i(61, 63))
		farm.output.add(&"food", 1)
		_build(simulation, &"conveyor", Vector2i(63, 63))
		_build(simulation, &"shelter", Vector2i(64, 63))
		_run_ticks(simulation, 30),
	&"convey_clean_water": func(simulation: Simulation) -> void:
		_power(simulation)
		_build(simulation, &"water_purifier", Vector2i(62, 63)).input.add(&"water", 1)
		_build(simulation, &"conveyor", Vector2i(63, 63))
		_build(simulation, &"shelter", Vector2i(64, 63))
		_run_ticks(simulation, 130),
	&"build_woodcutter": func(simulation: Simulation) -> void: _build(simulation, &"woodcutter", Vector2i(65, 65)),
	&"upgrade_workbench": func(simulation: Simulation) -> void:
		simulation.upgrade_building(_build(simulation, &"workbench", Vector2i(65, 65)).building.id),
	&"convey_fuel": func(simulation: Simulation) -> void:
		_deliver_fuel(simulation, &"generator"),
	&"hands_free_day": func(simulation: Simulation) -> void:
		var shelter: MachineState = _build(simulation, &"shelter", Vector2i(65, 65))
		shelter.input.add(&"food", 10)
		shelter.input.add(&"clean_water", 10)
		simulation.player_position = Vector2(64.5, 65.5)
		simulation.survival.set_all(49)
		_run_ticks(simulation, 6000),
	&"research_everything": func(simulation: Simulation) -> void:
		_power(simulation)
		_build(simulation, &"research_station", Vector2i(61, 63))
		for technology: TechnologyDefinition in TechnologyCatalog.get_all():
			if technology.id != &"autonomous_industry":
				simulation.research.mark_researched(technology)
		simulation.choose_technology(TechnologyCatalog.find(&"autonomous_industry"))
		_run_ticks(simulation, 3010),
	&"call_for_help": func(simulation: Simulation) -> void:
		_build(simulation, &"advanced_generator", Vector2i(65, 65)).input.add(&"coal", 50)
		_build(simulation, &"beacon", Vector2i(61, 63))
		_run_ticks(simulation, 6010),
}


func _initialize() -> void:
	# Needs are tested elsewhere and would only get in the way here.
	var survival: SurvivalSettings = load("res://data/survival.tres")
	survival.food_seconds = 1e12
	survival.water_seconds = 1e12
	survival.warmth_seconds = 1e12
	_test_each_alone()
	_test_any_order()
	_test_limits()
	_test_ingots_per_minute()
	_test_saves()
	_test_old_saves()
	await _test_interface()
	print("%d failures" % _failures)
	quit(_failures)


func _test_each_alone() -> void:
	var all: Array[ObjectiveDefinition] = ObjectiveCatalog.get_all()
	_expect(all.size() == 43 and _actions.size() == 43, "43 objectives, all tested")
	for index: int in all.size():
		var simulation := _create()
		_actions[all[index].id].call(simulation)
		_expect(simulation.progress.is_done(all[index]), "%s: can be done first" % all[index].id)
		var expected: ObjectiveDefinition = all[0] if index > 0 else all[1]
		_expect(simulation.progress.get_current() == expected, "%s: the panel shows the first one left" % all[index].id)
		_remove_all(simulation)
		_expect(simulation.progress.is_done(all[index]), "%s: stays done without its buildings" % all[index].id)


func _test_any_order() -> void:
	seed(2)
	for round_number: int in 12:
		var order: Array[ObjectiveDefinition] = ObjectiveCatalog.get_all().duplicate()
		if round_number == 0:
			order.reverse()
		else:
			order.shuffle()
		var simulation := _create()
		var announced: Array[ObjectiveDefinition] = []
		simulation.progress.completed.connect(announced.append)
		var is_right: bool = true
		for objective: ObjectiveDefinition in order:
			# What an earlier one already completed must not be asked again.
			if not simulation.progress.is_done(objective):
				_actions[objective.id].call(simulation)
				_remove_all(simulation)
			is_right = is_right and simulation.progress.is_done(objective)
		is_right = is_right and simulation.progress.get_current() == null and announced.size() == 43
		_expect(is_right, "%s order: all done, each announced once" % ("reverse" if round_number == 0 else "random"))


## A Workbench that makes Fuel, a conveyor and a generator that nothing needs.
func _deliver_fuel(simulation: Simulation, generator_id: StringName) -> void:
	var workbench: MachineState = _build(simulation, &"workbench", Vector2i(63, 59))
	simulation.upgrade_building(workbench.building.id)
	simulation.set_recipe(workbench, workbench.definition.other_recipes[0])
	workbench.input.add(&"wood", 2)
	_build(simulation, &"conveyor", Vector2i(64, 59))
	_build(simulation, generator_id, Vector2i(65, 59))
	_run_ticks(simulation, 130)


func _test_limits() -> void:
	var simulation := _create()
	_gather(simulation, &"wood", 19)
	_expect(not _is_done(simulation, &"gather_wood"), "19 wood isn't enough")
	for id: StringName in [&"generator", &"advanced_generator"]:
		var other := _create()
		_deliver_fuel(other, id)
		var generator: MachineState = other.machines.values().back()
		_expect(generator.input.get_count(&"fuel") == 1 and generator.status == MachineState.Status.IDLE, "%s: has Fuel but isn't needed" % id)
		_expect(_is_done(other, &"convey_fuel"), "%s: Fuel by conveyor counts all the same" % id)
	var by_hand := _create()
	by_hand.player_inventory.add(&"fuel", 5)
	by_hand.insert_items(_build(by_hand, &"generator", Vector2i(63, 59)), &"fuel", 5)
	_build(by_hand, &"smelter", Vector2i(61, 63)).input.add(&"iron_ore", 10)
	_run_ticks(by_hand, 700)
	_expect(not _is_done(by_hand, &"convey_fuel"), "Fuel by hand doesn't count, burned or not")
	# A save in which it was delivered but never burned.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_create().to_dictionary()))
	saved["progress"]["counts"]["conveyed_fuel_to_generator"] = 3.0
	var loaded := _create()
	_expect(loaded.load_dictionary(saved) and _is_done(loaded, &"convey_fuel"), "older saves: Fuel delivered before counts")
	simulation.free_building = false
	simulation.player_inventory.add(&"wood", 20)
	var workbench: MachineState = _build(simulation, &"workbench", Vector2i(65, 65))
	simulation.remove_building(workbench.building.id)
	_expect(not _is_done(simulation, &"gather_wood"), "refunds don't count as gathered")
	_gather(simulation, &"wood", 1)
	_expect(_is_done(simulation, &"gather_wood"), "20 gathered in total is, even after spending some")

	simulation = _create()
	_gather(simulation, &"stone", 30)
	_gather(simulation, &"scrap", 14)
	_expect(not _is_done(simulation, &"gather_stone_and_scrap"), "both stone and scrap are needed")

	simulation = _create()
	_build(simulation, &"drill", Vector2i(67, 56))
	_expect(not _is_done(simulation, &"build_iron_drill"), "a drill on coal isn't one on iron")

	simulation = _create()
	var generator: MachineState = _build(simulation, &"generator", Vector2i(65, 65))
	generator.add_from_belt(&"coal")
	_gather(simulation, &"coal", 2)
	_expect(not _is_done(simulation, &"fuel_generator"), "coal by conveyor isn't fueling by hand")
	simulation.insert_items(generator, &"coal", 2)
	_expect(_is_done(simulation, &"fuel_generator"), "coal by hand is")
	_expect(not _is_done(simulation, &"convey_coal"), "coal by hand isn't by conveyor")

	simulation = _create()
	_power(simulation)
	var smelter: MachineState = _build(simulation, &"smelter", Vector2i(61, 63))
	simulation.player_inventory.add(&"iron_ore", 10)
	simulation.insert_items(smelter, &"iron_ore", 10)
	_run_ticks(simulation, 1010)
	_expect(_is_done(simulation, &"smelt_ingots"), "ore by hand counts for smelting")
	_expect(not _is_done(simulation, &"convey_ore"), "but not for delivering")
	_expect(not _is_done(simulation, &"ingots_per_minute"), "nor for ingots from conveyor ore")


func _test_ingots_per_minute() -> void:
	var objective: ObjectiveDefinition = ObjectiveCatalog.get_all()[19]
	var key: StringName = ObjectiveProgress.get_conveyor_fed_key(&"iron_ingot")
	for gap: int in [100, 119, 120, 121]:
		var progress := ObjectiveProgress.new()
		for index: int in 6:
			progress.add(key)
			for tick: int in gap:
				progress.tick()
		# Six ingots span five gaps, which must be less than 600 ticks.
		_expect(progress.is_done(objective) == (gap * 5 < 600), "6 ingots, one every %.1f s" % (gap / 10.0))
	var simulation := _create()
	_power(simulation)
	var smelter: MachineState = _build(simulation, &"smelter", Vector2i(61, 63))
	for index: int in 5:
		smelter.add_from_belt(&"iron_ore")
	smelter.input.add(&"iron_ore", 5)
	_run_ticks(simulation, 1010)
	_expect(simulation.progress.get_reached(objective.goals[0]) <= 5, "5 from conveyor and 5 by hand don't count as 6")
	_expect(not simulation.progress.is_done(objective), "so that doesn't complete it")

	# Three real drills on belts, with the gaps they really have.
	simulation = _create()
	for tile: Vector2i in [Vector2i(63, 63), Vector2i(63, 65)]:
		_build(simulation, &"generator", tile).input.add(&"coal", 20)
	for tile: Vector2i in [Vector2i(58, 61), Vector2i(58, 63), Vector2i(56, 64)]:
		_build(simulation, &"drill", tile)
		_run_ticks(simulation, 37)
	_build(simulation, &"conveyor", Vector2i(60, 61), 0)
	_build(simulation, &"conveyor", Vector2i(60, 63), 0)
	_build(simulation, &"conveyor", Vector2i(57, 66), 1)
	for x: int in range(57, 61):
		_build(simulation, &"conveyor", Vector2i(x, 67), 0)
	for y: int in range(61, 68):
		_build(simulation, &"conveyor", Vector2i(61, y), 3)
	_build(simulation, &"smelter", Vector2i(61, 59))
	var ticks: int = 0
	while not simulation.progress.is_done(objective) and ticks < 6000:
		simulation.tick()
		ticks += 1
	_expect(simulation.progress.is_done(objective), "three drills are enough (after %d s)" % (ticks / 10))


func _test_saves() -> void:
	var simulation := _create()
	_gather(simulation, &"wood", 12)
	_actions[&"build_iron_drill"].call(simulation)
	_remove_all(simulation)
	_power(simulation)
	var smelter: MachineState = _build(simulation, &"smelter", Vector2i(61, 63))
	for index: int in 6:
		smelter.add_from_belt(&"iron_ore")
	_run_ticks(simulation, 350)
	SaveManager.save_game(simulation, SAVE_PATH)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK, "loads")
	_expect(_to_text(loaded) == _to_text(simulation), "same contents")
	_expect(loaded.progress.get_reached(ObjectiveCatalog.get_all()[0].goals[0]) == 12, "12 of 20 wood kept")
	_expect(_is_done(loaded, &"build_iron_drill"), "completed objective kept")
	_expect(loaded.progress.seen_items.has(&"wood") and not loaded.progress.seen_items.has(&"stone"), "seen items kept")
	_run_ticks(simulation, 260)
	_run_ticks(loaded, 260)
	_expect(_to_text(loaded) == _to_text(simulation), "continues exactly like the original")
	_expect(_is_done(loaded, &"ingots_per_minute"), "ingots from before and after loading add up")

	var damages: Dictionary[String, Callable] = {
		"no progress": func(contents: Dictionary) -> void: contents.erase("progress"),
		"progress of wrong type": func(contents: Dictionary) -> void: contents["progress"] = "all",
		"no counts": func(contents: Dictionary) -> void: contents["progress"].erase("counts"),
		"negative count": func(contents: Dictionary) -> void: contents["progress"]["counts"]["gathered_wood"] = -1.0,
		"count of wrong type": func(contents: Dictionary) -> void: contents["progress"]["counts"]["gathered_wood"] = "x",
		"no recent times": func(contents: Dictionary) -> void: contents["progress"].erase("recent_ages"),
		"time in the future": func(contents: Dictionary) -> void:
			contents["progress"]["recent_ages"]["conveyor_fed_iron_ingot"] = [-1.0],
		"done of wrong type": func(contents: Dictionary) -> void: contents["progress"]["done"] = 3.0,
		"seen item of wrong type": func(contents: Dictionary) -> void: contents["progress"]["seen_items"] = [3.0],
		"conveyed input of wrong type": func(contents: Dictionary) -> void:
			contents["machines"][1]["conveyed_input"] = {"iron_ore": "many"},
	}
	var before: String = _to_text(loaded)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_write(contents)
		var is_rejected: bool = SaveManager.load_game(loaded, SAVE_PATH) == ERR_FILE_CORRUPT
		_expect(is_rejected and _to_text(loaded) == before, "rejects %s and changes nothing" % damage)


func _test_old_saves() -> void:
	# Files written by the versions before objectives existed.
	var version_5: Array[StringName] = [
		&"gather_wood", &"build_workbench", &"gather_stone_and_scrap", &"build_generator_and_smelter",
		&"fuel_generator", &"smelt_ingots", &"craft_components", &"build_iron_drill", &"convey_ore",
	]
	_check_old_save("res://tests/data/save_v5.json", version_5)
	var version_4: Array[StringName] = version_5.slice(2)
	_check_old_save("res://tests/data/save_v4.json", version_4)

	# From version 6 on, saves say themselves what is done, whatever the order.
	var version_6: Array[StringName] = version_5.duplicate()
	version_6.append(&"convey_ingots")
	_check_old_save("res://tests/data/save_v6.json", version_6)

	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/save_v4.json"))
	for version: int in [3, 2, 1]:
		var contents: Dictionary = original.duplicate(true)
		contents["version"] = float(version)
		contents.erase("second_ticks")
		for machine: Dictionary in contents["machines"]:
			machine.erase("history")
		if version < 3:
			contents.erase("belts")
		if version < 2:
			contents.erase("machines")
			contents.erase("player_inventory")
		_write(contents)
		_check_old_save(SAVE_PATH, version_4)

	# Each objective needs its own buildings and no less.
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		if objective.old_save_buildings.is_empty():
			continue
		for left_out: int in range(-1, objective.old_save_buildings.size()):
			var simulation := _create()
			for index: int in objective.old_save_buildings.size():
				if index == left_out:
					continue
				match objective.old_save_buildings[index]:
					&"built_drill_on_iron", &"built_drill":
						_build(simulation, &"drill", Vector2i(57, 61))
					&"built_drill_on_coal":
						_build(simulation, &"drill", Vector2i(67, 56))
					var counter:
						_build(simulation, StringName(String(counter).trim_prefix("built_")), Vector2i(61 + index * 2, 64))
			var contents: Dictionary = JSON.parse_string(_to_text(simulation))
			contents.erase("progress")
			contents["version"] = 5.0
			_write(contents)
			var loaded := _create()
			SaveManager.load_game(loaded, SAVE_PATH)
			var missing: String = "all" if left_out < 0 else "all but %s" % objective.old_save_buildings[left_out]
			_expect(_is_done(loaded, objective.id) == (left_out < 0), "old save, %s: with %s" % [objective.id, missing])


func _check_old_save(path: String, expected: Array[StringName]) -> void:
	var simulation := _create()
	var version: int = JSON.parse_string(FileAccess.get_file_as_string(path))["version"]
	_expect(SaveManager.load_game(simulation, path) == OK, "version %d loads" % version)
	var done: Array[StringName] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		if simulation.progress.is_done(objective):
			done.append(objective.id)
	_expect(done == expected, "version %d: done %s" % [version, done])


func _get_amounts(panel: ObjectivePanel) -> Array[String]:
	var texts: Array[String] = []
	for row: GoalRow in panel._goal_rows:
		texts.append(row.get_text())
	return texts


func _test_interface() -> void:
	(load("res://scenes/ui/theme.tres") as Theme).default_font_size = 9
	root.size = Vector2i(1152, 648)
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var simulation: Simulation = (main.get_node("SimulationRunner") as SimulationRunner).simulation
	var hud: Hud = main.get_node("Interface/Hud")
	var panel: ObjectivePanel = hud.get_node("%ObjectivePanel")
	var overview: Control = main.get_node("Interface/FactoryOverview")
	var controls: Control = main.get_node("Interface/ControlsPanel")
	await _wait(3)
	_expect(not hud._items.visible, "no items in the top bar at first")
	_expect(panel._title.text == "Gather 20 wood" and _get_amounts(panel) == ["0 / 20"], "panel shows the first objective")
	for index: int in 12:
		simulation.player_inventory.add(&"wood", 1)
		simulation.progress.add(ObjectiveProgress.get_gathered_key(&"wood"))
	await _wait(2)
	_expect(_get_amounts(panel) == ["12 / 20"] and panel._hint.text == "Hold E next to a tree.", "12/20 and the hint")
	_expect(hud._slots[&"wood"].visible and not hud._slots[&"stone"].visible, "only wood in the top bar")
	simulation.player_inventory.remove(&"wood", 12)
	await _wait(2)
	_expect(hud._slots[&"wood"].visible and hud._slots[&"wood"].get_count_text() == "0", "wood stays there at 0")
	simulation.progress.add(ObjectiveProgress.get_gathered_key(&"wood"), 8)
	await _wait(2)
	_expect(panel._title.text == "Done: Gather 20 wood" and not panel._hint.visible, "message when done")
	await _wait(170)
	_expect(panel._title.text.begins_with("Done"), "still there after 2.8 s")
	await _wait(20)
	_expect(panel._title.text == "Build a Workbench" and panel._number.text == "OBJECTIVE 2 / 33", "then the next one")
	simulation.progress.add(&"gathered_stone", 12)
	simulation.progress.add(&"gathered_scrap", 4)
	simulation.progress.add(&"built_workbench")
	simulation.progress.add(&"built_campfire")
	simulation.progress.add(&"built_water_collector")
	await _wait(3 * 185)
	_expect(_get_amounts(panel) == ["12 / 30", "4 / 15"], "both amounts, counted before it was shown")

	await _press(KEY_O)
	_expect(not panel.visible, "O hides the panel")
	await _press(KEY_O)
	_expect(panel.visible, "O shows it again")
	await _press(KEY_TAB)
	_expect(overview.visible and not panel.visible, "it makes room for the overview")
	await _press(KEY_TAB)
	_expect(not overview.visible and panel.visible, "and comes back")
	await _press(KEY_F1)
	_expect(controls.visible, "F1 shows the controls")
	await _press(KEY_ESCAPE)
	_expect(not controls.visible, "Esc closes them")
	await _press(KEY_F1)
	await _press(KEY_F1)
	_expect(not controls.visible, "F1 closes them too")

	var bar: BuildBar = main.get_node("Interface/BuildBar")
	var drill: BuildingDefinition = BuildingCatalog.find(&"drill")
	await _move_mouse(bar._slots[drill].get_global_rect().get_center())
	_expect(root.gui_get_hovered_control() == bar._slots[drill], "the mouse finds a building")
	await _click()
	var placer: BuildingPlacer = main.get_node("BuildingPlacer")
	_expect(placer._definition == drill, "clicking it selects the building")
	await _press(KEY_ESCAPE)
	await _move_mouse(hud._slots[&"wood"].get_global_rect().get_center())
	_expect(root.gui_get_hovered_control() == hud._slots[&"wood"], "the mouse finds a slot in the top bar")
	_expect(hud._slots[&"wood"].get_tooltip() == "Wood", "which shows the item's name")

	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		for goal: ObjectiveGoal in objective.goals:
			simulation.progress.add(goal.counter, goal.amount)
	await _wait(35 * 185)
	_expect(panel._title.text == "Continue.", "after the last one")
	_write(JSON.parse_string(_to_text(_create())).merged({"version": 9.0}))
	(main.get_node("BuildingManager") as BuildingManager).load_game(SAVE_PATH)
	await _wait(2)
	_expect(panel._title.text == "Gather 20 wood", "loading a new game starts over")
	_expect(not hud._items.visible, "with an empty top bar")
	DirAccess.remove_absolute(SAVE_PATH)


func _create() -> Simulation:
	var simulation := Simulation.new(_world_data)
	simulation.free_building = true
	return simulation


## Until this many workers are here.
func _welcome(simulation: Simulation, count: int) -> void:
	if not simulation.workers.is_on:
		simulation.workers.turn_on()
	var shelter: MachineState = _build(simulation, &"shelter", Vector2i(61, 72))
	while simulation.workers.get_all().size() < count:
		shelter.input.add(&"food", 10)
		shelter.input.add(&"clean_water", 10)
		simulation.workers._next_arrival = 0
		while simulation.clock.is_night():
			simulation.clock.ticks += 1
		simulation.workers.tick()


func _is_done(simulation: Simulation, id: StringName) -> bool:
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		if objective.id == id:
			return simulation.progress.is_done(objective)
	return false


## Null for conveyors.
func _build(simulation: Simulation, id: StringName, tile: Vector2i, rotation: int = 0) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, rotation)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
		return null
	return simulation.machines.get(building.id)


## A fueled generator that reaches both deposits.
func _power(simulation: Simulation) -> void:
	_build(simulation, &"generator", Vector2i(63, 59)).input.add(&"coal", 20)


func _remove_all(simulation: Simulation) -> void:
	for building: PlacedBuilding in simulation.buildings.get_all():
		simulation.remove_building(building.id)


## Really gathers, standing next to one source after another.
func _gather(simulation: Simulation, item_id: StringName, amount: int) -> void:
	var goal: int = simulation.player_inventory.get_count(item_id) + amount
	simulation.is_gathering = true
	for patch: Rect2i in WorldData.PATCHES:
		if DepositCatalog.get_all()[WorldData.PATCHES[patch]].item_id == item_id:
			simulation.player_position = Vector2(patch.get_center())
			while simulation.player_inventory.get_count(item_id) < goal:
				simulation.tick()
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		if gatherable.definition.item_id != item_id:
			continue
		simulation.player_position = Vector2(gatherable.tile) + Vector2(0.5, 1.2)
		while not gatherable.is_empty() and simulation.player_inventory.get_count(item_id) < goal:
			simulation.tick()
	simulation.is_gathering = false


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _write(contents: Dictionary) -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(contents))
	file.close()


func _press(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await _wait(2)


func _move_mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * point
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(3)


func _click() -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = is_pressed
		event.position = root.get_final_transform() * root.get_mouse_position()
		event.global_position = event.position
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
