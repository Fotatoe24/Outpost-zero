extends "res://tests/test_workers.gd"
## Checks the Kitchen, meals, the Chemistry Lab, medkits, their technologies and
## saves, and what the screen shows. In a window, a folder after `--` gets pictures.

const SAVE := "user://test_kitchen.json"
const MINUTE := 600


func _run() -> void:
	_test_new_data()
	_test_kitchen()
	_test_lab()
	_test_lab_chain()
	_test_eating_meals()
	_test_well_fed()
	_test_meals_in_shelter()
	_test_workers_eat_meals()
	_test_medkits()
	_test_new_saves()
	_test_version_28()
	await _test_screen()
	print("%d failures" % _failures)
	quit(_failures)


func _test_new_data() -> void:
	var kitchen: BuildingDefinition = BuildingCatalog.find(&"kitchen")
	var lab: BuildingDefinition = BuildingCatalog.find(&"chemistry_lab")
	_expect(kitchen.footprint == Vector2i(2, 2) and kitchen.power_use_kw == 15 and kitchen.cost == ({&"stone": 30, &"iron_ingot": 10, &"mechanical_component": 4} as Dictionary[StringName, int]), "the Kitchen")
	_expect(lab.footprint == Vector2i(2, 2) and lab.power_use_kw == 25 and lab.cost == ({&"steel": 20, &"circuit": 6} as Dictionary[StringName, int]), "the Chemistry Lab")
	var simulation := _create()
	simulation.free_building = false
	_expect(simulation.get_building_lock(kitchen).id == &"cooking" and simulation.get_building_lock(lab).id == &"chemistry", "both need research")
	_expect(TechnologyCatalog.find(&"cooking").cost == ({&"iron_ingot": 20, &"food": 20} as Dictionary[StringName, int]), "Cooking")
	_expect(TechnologyCatalog.find(&"chemistry").cost == ({&"steel": 30, &"circuit": 10} as Dictionary[StringName, int]), "Chemistry")


func _test_kitchen() -> void:
	var simulation := _create()
	_add_power(simulation)
	var kitchen: MachineState = _place(simulation, &"kitchen", Vector2i(70, 60))
	kitchen.input.add(&"food", 5)
	kitchen.input.add(&"clean_water", 2)
	_tick(simulation, 199)
	_expect(kitchen.output.get_total() == 0 and kitchen.input.get_total() == 7, "nothing before 20 seconds")
	_tick(simulation, 1)
	_expect(kitchen.output.get_count(&"meal") == 1 and kitchen.input.get_count(&"food") == 3 and kitchen.input.get_count(&"clean_water") == 1, "then 1 meal from 2 food and 1 clean water")
	_tick(simulation, 400)
	_expect(kitchen.output.get_count(&"meal") == 2 and kitchen.status == MachineState.Status.NO_INPUT, "until something is missing")
	_expect(not kitchen.accepts(&"water") and simulation.progress.get_count(&"made_meal") == 2, "no untreated water, and meals count")


func _test_lab() -> void:
	var recipes: Array[Array] = [
		[&"make_chemicals", {&"water": 2, &"coal": 1}, &"chemicals", 150],
		[&"make_medkit", {&"chemicals": 2, &"cloth": 2}, &"medkit", 100],
		[&"make_rad_pills", {&"chemicals": 2, &"food": 1}, &"rad_pills", 100],
		[&"make_cloth", {&"chemicals": 1, &"wood": 2}, &"cloth", 100],
	]
	for entry: Array in recipes:
		var simulation := _create()
		_add_power(simulation)
		var lab: MachineState = _place(simulation, &"chemistry_lab", Vector2i(70, 60))
		_expect(lab.recipe.id == &"make_chemicals", "it makes chemicals at first")
		for recipe: RecipeDefinition in lab.definition.get_recipes():
			if recipe.id == entry[0]:
				simulation.set_recipe(lab, recipe)
		for item_id: StringName in entry[1]:
			lab.input.add(item_id, entry[1][item_id])
		_tick(simulation, entry[3] - 1)
		_expect(lab.output.get_total() == 0, "%s: not too early" % entry[0])
		_tick(simulation, 1)
		_expect(lab.output.get_count(entry[2]) == 1 and lab.output.get_total() == 1 and lab.input.get_total() == 0, "%s: 1 %s" % [entry[0], entry[2]])


## Two labs and conveyors between them, until the medkits are full.
func _test_lab_chain() -> void:
	var simulation := _create()
	_add_power(simulation)
	var first: MachineState = simulation.machines[simulation.place_building(BuildingCatalog.find(&"chemistry_lab"), Vector2i(66, 60), 0).id]
	simulation.place_building(BuildingCatalog.find(&"conveyor"), Vector2i(68, 60), 0)
	var second: MachineState = simulation.machines[simulation.place_building(BuildingCatalog.find(&"chemistry_lab"), Vector2i(69, 60), 0).id]
	simulation.set_recipe(second, second.definition.other_recipes[0])
	second.input.add(&"cloth", 6)
	first.input.add(&"water", 10)
	first.input.add(&"coal", 5)
	_tick(simulation, 1000)
	_expect(second.output.get_count(&"medkit") == 2 and second.input.get_count(&"cloth") == 2, "5 chemicals make 2 medkits: %s" % second.output.to_dictionary())
	_expect(_count(simulation, &"chemicals") + _count_on_belts(simulation) == 1, "and one is left over")


func _test_eating_meals() -> void:
	var simulation := _create()
	simulation.survival.set_all(20)
	simulation.player_inventory.add(&"food", 1)
	simulation.player_inventory.add(&"meal", 1)
	_expect(simulation.consume(Survival.Need.FOOD).id == &"meal", "meals come first")
	_expect(is_equal_approx(simulation.survival.get_value(Survival.Need.FOOD), 80.0), "60 food")
	_expect(simulation.consume(Survival.Need.FOOD).id == &"food" and simulation.survival.get_well_fed_seconds() == 300.0, "then food, which doesn't change being well fed")
	_expect(simulation.consume(Survival.Need.FOOD) == null, "then nothing")


func _test_well_fed() -> void:
	var simulation := _create()
	var walk: float = simulation.get_walk_speed()
	simulation.player_inventory.add(&"meal", 3)
	simulation.survival.set_all(20)
	simulation.consume(Survival.Need.FOOD)
	_expect(is_equal_approx(simulation.get_walk_speed(), walk * 1.1), "well fed people walk 10% faster")
	_tick(simulation, 5 * MINUTE - 1)
	_expect(is_equal_approx(simulation.get_walk_speed(), walk * 1.1), "for 5 minutes")
	_tick(simulation, 1)
	_expect(is_equal_approx(simulation.get_walk_speed(), walk), "and no longer")
	simulation.survival.set_all(20)
	simulation.consume(Survival.Need.FOOD)
	_tick(simulation, MINUTE)
	simulation.survival.set_all(20)
	simulation.consume(Survival.Need.FOOD)
	_expect(simulation.survival.get_well_fed_seconds() == 300.0, "a second meal starts the 5 minutes again")
	var gathered: Array[int] = []
	for is_fed: bool in [false, true]:
		simulation = _create()
		if is_fed:
			simulation.survival.feed_well(300.0)
		# By hand from a deposit, which never runs out.
		var place: Vector2i = simulation.world_data.start_tile
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(simulation.world_data.start_tile, Vector2i.ONE).grow(12)):
			if simulation.world_data.get_deposit_index(tile) >= 0:
				place = tile
				break
		simulation.player_position = Vector2(place) + Vector2(0.5, 0.5)
		simulation.is_gathering = true
		_tick(simulation, 4 * MINUTE)
		gathered.append(simulation.player_inventory.get_total())
	_expect(gathered[0] > 20 and absf(float(gathered[1]) / gathered[0] - 1.1) < 0.03, "and gather 10%% faster: %s" % [gathered])
	# Without food, health doesn't recover in between.
	simulation.survival.set_all(0)
	simulation.tick()
	_expect(simulation.survival.get_well_fed_seconds() == 0.0 and simulation.survival.get_speed() == 1.0, "dying ends it")


func _test_meals_in_shelter() -> void:
	var simulation := _create()
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(60, 60))
	_expect(shelter.accepts(&"meal") and shelter.input.add(&"meal", 15) == 10, "a shelter holds 10 meals")
	shelter.input.add(&"food", 5)
	simulation.player_position = Vector2(63.5, 61.5)
	simulation.survival.set_all(49)
	simulation.tick()
	_expect(shelter.input.get_count(&"meal") == 9 and shelter.input.get_count(&"food") == 5, "the player uses those first")
	_expect(simulation.survival.get_value(Survival.Need.FOOD) > 108.0 or simulation.survival.get_value(Survival.Need.FOOD) == 100.0, "up to 100 food")
	_expect(simulation.survival.get_well_fed_seconds() > 299.0, "and is well fed")


func _test_workers_eat_meals() -> void:
	var simulation := _create()
	var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
	var shelter: MachineState = simulation.machines[worker.home]
	simulation.player_position = Vector2(100.0, 100.0)
	shelter.input.clear()
	shelter.input.add(&"meal", 3)
	shelter.input.add(&"food", 2)
	shelter.input.add(&"clean_water", 10)
	var seen: Array[String] = []
	for index: int in 9:
		worker.meal_ticks = 1
		_tick(simulation, 1)
		seen.append("%d+%d" % [shelter.input.get_count(&"meal"), shelter.input.get_count(&"food")])
	_expect(seen.slice(0, 8) == ["2+2", "2+2", "1+2", "1+2", "0+2", "0+2", "0+1", "0+0"], "a meal lasts twice as long as food: %s" % [seen])
	_expect(shelter.input.get_count(&"clean_water") == 2 and worker.hungry_ticks == 1, "with 1 clean water each time, and then they are hungry")
	shelter.input.add(&"meal", 1)
	_tick(simulation, 1)
	_expect(worker.hungry_ticks == 0 and worker.portions == 1, "until there is a meal again")
	shelter.input.clear()
	worker.meal_ticks = 1
	_tick(simulation, 1)
	_expect(worker.hungry_ticks == 1 and worker.portions == 1, "without water, nothing is used")
	simulation = _create()
	shelter = _place(simulation, &"shelter", Vector2i(60, 60))
	shelter.input.add(&"clean_water", 10)
	shelter.input.add(&"meal", 2)
	simulation.clock.ticks = 2 * DAY
	simulation.workers._next_arrival = 0
	simulation.workers._welcome_next()
	_expect(simulation.workers.get_all().is_empty(), "nobody comes for 2 meals")
	shelter.input.add(&"meal", 1)
	simulation.workers._welcome_next()
	_expect(simulation.workers.get_all().size() == 1, "but for 3")


func _test_medkits() -> void:
	var simulation := _create()
	var inventory: Inventory = simulation.player_inventory
	inventory.add(&"medkit", 3)
	inventory.add(&"bandage", 1)
	_expect(simulation.use_medkit() == null and simulation.use_medicine() == null and inventory.get_count(&"medkit") == 3, "none is wasted on someone who is well")
	simulation.survival.change(Survival.Need.HEALTH, -80.0)
	_expect(simulation.use_medicine() == null, "H doesn't use one for health")
	_expect(simulation.use_medkit().id == &"medkit" and is_equal_approx(simulation.survival.get_value(Survival.Need.HEALTH), 80.0), "a medkit restores 60 health")
	simulation.ailments.is_injured = true
	_expect(simulation.use_medkit() != null and not simulation.ailments.is_injured and simulation.survival.get_value(Survival.Need.HEALTH) == 100.0, "and cures an injury")
	simulation.ailments.is_injured = true
	_expect(simulation.use_medicine().id == &"bandage", "with H, bandages come first")
	simulation.ailments.is_injured = true
	_expect(simulation.use_medicine().id == &"medkit" and inventory.get_total() == 0, "and then medkits")
	simulation.ailments.is_injured = true
	_expect(simulation.use_medkit() == null, "without any, nothing happens")


func _test_new_saves() -> void:
	var simulation := _create()
	_add_power(simulation)
	var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
	simulation.machines[worker.home].input.add(&"meal", 3)
	worker.meal_ticks = 1
	var lab: MachineState = _place(simulation, &"chemistry_lab", Vector2i(70, 60))
	simulation.set_recipe(lab, lab.definition.other_recipes[2])
	lab.input.add(&"wood", 5)
	lab.input.add(&"chemicals", 5)
	_place(simulation, &"kitchen", Vector2i(73, 60)).input.add(&"food", 3)
	simulation.survival.feed_well(123.4)
	_tick(simulation, 50)
	_expect(worker.portions == 1 and simulation.survival.get_well_fed_seconds() > 100.0, "something to save")
	var text: String = _to_text(simulation)
	var loaded := Simulation.new(WorldData.new())
	_expect(SaveManager.save_game(simulation, SAVE) == OK and SaveManager.load_game(loaded, SAVE) == OK and _to_text(loaded) == text, "saving keeps all of it")
	loaded.free_building = true
	_tick(simulation, 500)
	_tick(loaded, 500)
	_expect(_to_text(loaded) == _to_text(simulation), "and it goes on the same")
	text = _to_text(loaded)
	for damage: Array in [["survival", "well_fed", -1.0], ["survival", "well_fed", "long"], ["workers", "portions", -1.0]]:
		var contents: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if damage[0] == "workers":
			contents["workers"]["workers"][0][damage[1]] = damage[2]
		else:
			contents[damage[0]][damage[1]] = damage[2]
		_expect(not loaded.load_dictionary(contents) and _to_text(loaded) == text, "rejects %s and changes nothing" % [damage])
	DirAccess.remove_absolute(SAVE)


func _test_version_28() -> void:
	for save: String in ["save_v28", "save_v28_generated"]:
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/%s.json" % save))
		var simulation := Simulation.new(WorldData.new())
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads" % save)
		var worker: Worker = simulation.workers.get_all()[0]
		_expect(simulation.survival.get_well_fed_seconds() == 0.0 and worker.portions == 0, "%s: nobody has eaten meals" % save)
		_expect(simulation.workers.get_all().size() == saved["workers"]["workers"].size(), "%s: with the same workers" % save)
		var now: Dictionary = JSON.parse_string(_to_text(simulation))
		for entry: Dictionary in now["workers"]["workers"]:
			entry.erase("portions")
		now["survival"].erase("well_fed")
		saved.erase("version")
		var is_same: bool = now.keys().all(func(key: String) -> bool: return JSON.stringify(now[key], "", true) == JSON.stringify(saved.get(key), "", true))
		_expect(is_same, "%s: and nothing else is different" % save)


func _test_screen() -> void:
	GameSettings.path = "user://test_kitchen.cfg"
	SaveSlots.folder = "user://test_kitchen_saves"
	await _wait(1)
	root.size = Vector2i(1152, 648)
	_main = MainMenu.create_game(WorldData.new(), false, false)
	root.add_child(_main)
	await _wait(5)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	_simulation.exploration.reveal(Vector2i(64, 64), 30)
	_simulation.free_building = true
	var survival: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	var hud: Hud = _main.get_node("Interface/Hud")
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	var player: Player = _main.get_node("Entities/Player")
	_simulation.player_inventory.add(&"meal", 2)
	_simulation.player_inventory.add(&"medkit", 2)
	_simulation.survival.change(Survival.Need.FOOD, -50.0)
	_simulation.survival.change(Survival.Need.HEALTH, -80.0)
	await _wait(10)
	_expect(survival._message == "Health is low. Click the health bar to use a medkit.", survival._message)
	_expect(not hud._well_fed.visible, "not well fed yet")
	await _press(KEY_F)
	await _wait(3)
	_expect(hud._well_fed.visible and hud._well_fed_text.text.begins_with("Well fed, 10% faster: "), hud._well_fed_text.text)
	var bar: Control = survival._bars[Survival.Need.HEALTH]
	_expect((bar.get_parent() as Control).tooltip_text == "Health\nClick: use a medkit (2)", (bar.get_parent() as Control).tooltip_text)
	await _click(bar.get_global_rect().get_center())
	await _wait(3)
	_expect(_simulation.player_inventory.get_count(&"medkit") == 1 and _simulation.survival.get_value(Survival.Need.HEALTH) > 79.0, "a click on the health bar uses a medkit")
	await _save_picture("well_fed")
	var kitchen: MachineState = _place(_simulation, &"kitchen", Vector2i(68, 66))
	var lab: MachineState = _place(_simulation, &"chemistry_lab", Vector2i(72, 66))
	_place(_simulation, &"generator", Vector2i(70, 69)).input.add(&"coal", 20)
	kitchen.input.add(&"food", 10)
	kitchen.input.add(&"clean_water", 10)
	lab.input.add(&"water", 10)
	lab.input.add(&"coal", 10)
	player.move_to(Vector2(70.5, 68.5))
	await _wait(60)
	for machine: MachineState in [kitchen, lab]:
		panel._open(machine)
		await _wait(5)
		_expect(panel._status.text == "Working" and _is_low_enough(panel), "%s: %s" % [panel._title.title, panel._status.text])
		await _save_picture(String(machine.definition.id))
	panel._settings_button.button_pressed = true
	await _wait(3)
	_expect(_is_low_enough(panel), "the lab's settings fit")
	await _save_picture("lab_settings")
	panel.close()
	_simulation.player_inventory.add(&"iron_ingot", 5)
	await _press(KEY_Y)
	await _wait(5)
	await _save_picture("research")
	await _press(KEY_Y)
	await _press(KEY_TAB)
	await _wait(5)
	var overview: Control = _main.get_node("Interface/FactoryOverview")
	print("overview: %s" % (overview.get_child(0) as Control).get_global_rect())
	await _save_picture("overview")
	_main.free()
	DirAccess.remove_absolute(GameSettings.path)


func _is_low_enough(panel: MachinePanel) -> bool:
	return (panel.get_node("Panel") as Control).get_global_rect().end.y <= 648.0


func _add_power(simulation: Simulation) -> void:
	_place(simulation, &"generator", Vector2i(68, 63)).input.add(&"coal", 20)


func _count_on_belts(simulation: Simulation) -> int:
	return simulation.belts.belts.values().reduce(func(count: int, belt: BeltState) -> int: return count + belt.items.size(), 0)
