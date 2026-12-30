extends SceneTree
## Checks research in the simulation: costs, locks, the Research Station, every
## effect and upgrade, and saves. Then the build bar, the panel and the screen.

const SAVE_PATH := "user://test_research.json"
const STATION := Vector2i(65, 65)
const GENERATOR := Vector2i(63, 65)
## Technology -> cost, seconds and what it needs first.
const EXPECTED: Dictionary[StringName, Array] = {
	&"agriculture": [{&"iron_ingot": 10, &"wood": 10}, 60, []],
	&"water_treatment": [{&"iron_ingot": 10, &"mechanical_component": 2}, 60, []],
	&"forestry": [{&"iron_ingot": 10, &"mechanical_component": 4}, 60, []],
	&"hand_tools": [{&"iron_ingot": 5, &"mechanical_component": 2}, 45, []],
	&"workshop_automation": [{&"iron_ingot": 15, &"mechanical_component": 5}, 90, []],
	&"improved_drills": [{&"iron_ingot": 30, &"mechanical_component": 10}, 120, [&"workshop_automation"]],
	&"improved_smelting": [{&"iron_ingot": 30, &"mechanical_component": 10}, 120, [&"workshop_automation"]],
	&"efficient_generators": [{&"iron_ingot": 30, &"mechanical_component": 10, &"fuel": 20}, 120, [&"forestry"]],
	&"better_farming": [{&"iron_ingot": 20, &"food": 20, &"clean_water": 20}, 120, [&"agriculture", &"water_treatment"]],
	&"field_gear": [{&"iron_ingot": 20, &"mechanical_component": 8}, 90, [&"hand_tools"]],
	&"power_poles": [{&"iron_ingot": 40, &"mechanical_component": 10}, 120, [&"efficient_generators"]],
	&"solar": [{&"iron_ingot": 60, &"mechanical_component": 25}, 150, [&"power_poles"]],
	&"batteries": [{&"iron_ingot": 60, &"mechanical_component": 25}, 150, [&"solar"]],
	&"splitters": [{&"iron_ingot": 40, &"mechanical_component": 15}, 120, [&"workshop_automation"]],
	&"warehousing": [{&"iron_ingot": 60, &"mechanical_component": 20}, 150, [&"splitters"]],
	&"electronics": [{&"iron_ingot": 40, &"mechanical_component": 20}, 120, [&"workshop_automation"]],
	&"metallurgy": [{&"iron_ingot": 40, &"coal": 20}, 120, [&"improved_smelting"]],
	&"autonomous_industry": [{&"iron_ingot": 100, &"mechanical_component": 25, &"fuel": 20, &"food": 50, &"clean_water": 50}, 300, [
		&"water_treatment", &"agriculture", &"forestry", &"hand_tools", &"workshop_automation", &"better_farming",
		&"efficient_generators", &"field_gear", &"improved_drills", &"improved_smelting", &"power_poles", &"solar",
		&"batteries", &"splitters", &"warehousing",
	]],
	&"fast_logistics": [{&"mechanical_component": 20, &"steel": 20}, 150, [&"splitters", &"metallurgy"]],
	&"advanced_power": [{&"steel": 20, &"circuit": 20}, 150, [&"electronics", &"metallurgy"]],
	&"signaling": [{&"mechanical_component": 50, &"steel": 30, &"circuit": 15}, 300, [&"autonomous_industry", &"advanced_power"]],
	&"defense": [{&"iron_ingot": 20, &"mechanical_component": 5}, 60, []],
	&"lighting": [{&"iron_ingot": 20, &"mechanical_component": 8}, 90, [&"defense"]],
	&"repair": [{&"iron_ingot": 30, &"mechanical_component": 15}, 120, [&"defense"]],
	&"shock_defense": [{&"wire": 20, &"circuit": 10}, 180, [&"lighting"]],
	&"mechanics": [{&"steel": 40, &"mechanical_component": 15}, 180, [&"metallurgy"]],
	&"autonomous_transport": [{&"steel": 60, &"circuit": 40}, 300, [&"autonomous_industry"]],
	&"cooking": [{&"iron_ingot": 20, &"food": 20}, 90, [&"agriculture"]],
	&"chemistry": [{&"steel": 30, &"circuit": 10}, 180, [&"electronics", &"metallurgy"]],
	&"smart_logistics": [{&"steel": 30, &"circuit": 20}, 180, [&"splitters", &"electronics"]],
}

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_data()
	_test_objectives()
	_test_locks()
	_test_station()
	_test_switching()
	_test_conveyors()
	_test_free_building()
	_test_upgrades()
	_test_farming()
	_test_player_effects()
	_test_saves()
	_test_old_saves()
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_data() -> void:
	var all: Array[TechnologyDefinition] = TechnologyCatalog.get_all()
	_expect(all.size() == EXPECTED.size(), "%d technologies" % all.size())
	var places: Dictionary[Vector2i, bool] = {}
	for technology: TechnologyDefinition in all:
		var expected: Array = EXPECTED[technology.id]
		var is_same: bool = technology.cost.recursive_equal(expected[0], 1) and technology.seconds == expected[1]
		_expect(is_same and technology.requires == Array(expected[2], TYPE_STRING_NAME, &"", null), "%s: cost, time and what it needs" % technology.id)
		places[technology.place] = true
		var is_known: bool = technology.cost.keys().all(func(id: StringName) -> bool: return ItemCatalog.find(id) != null)
		for id: StringName in technology.requires:
			var required: TechnologyDefinition = TechnologyCatalog.find(id)
			is_known = is_known and required != null and (required.place.x <= technology.place.x or technology.columns > 1)
		for id: StringName in technology.buildings + technology.output_factors.keys():
			is_known = is_known and BuildingCatalog.find(id) != null
		for id: StringName in technology.recipes:
			is_known = is_known and BuildingCatalog.get_all().any(func(building: BuildingDefinition) -> bool:
				return building.get_recipes().any(func(recipe: RecipeDefinition) -> bool: return recipe.id == id))
		for id: StringName in technology.upgrades:
			is_known = is_known and BuildingCatalog.get_all().any(func(building: BuildingDefinition) -> bool:
				return building.upgrades.any(func(upgrade: UpgradeDefinition) -> bool: return upgrade.id == id))
		_expect(is_known, "%s: everything it refers to exists" % technology.id)
	_expect(places.size() == all.size(), "each has its own place in the tree")
	for expected: Array in [[&"drill", 3], [&"generator", 3], [&"smelter", 4]]:
		var upgrade: UpgradeDefinition = BuildingCatalog.find(expected[0]).upgrades[0]
		_expect(upgrade.cost.recursive_equal({&"iron_ingot": 10, &"mechanical_component": expected[1]}, 1), "%s: upgrade cost" % expected[0])


## Research comes before what it unlocks, which names it in its hint.
func _test_objectives() -> void:
	var is_researched: bool = false
	var previous: StringName
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		if objective.id == &"build_research_station":
			_expect(previous == &"convey_ingots", "the station comes after delivering ingots")
		is_researched = is_researched or previous == &"research_technology"
		previous = objective.id
		for goal: ObjectiveGoal in objective.goals:
			var needed: TechnologyDefinition = null
			var counter: String = String(goal.counter)
			if counter.begins_with("built_"):
				needed = TechnologyCatalog.find_for_building(counter.trim_prefix("built_"))
			elif counter.begins_with("upgraded_"):
				needed = TechnologyCatalog.find_for_upgrade(BuildingCatalog.find(counter.trim_prefix("upgraded_")).upgrades[0].id)
			elif counter == "conveyed_fuel_to_generator":
				needed = TechnologyCatalog.find_for_recipe(&"make_fuel")
			if needed != null:
				_expect(is_researched and objective.hint.contains(needed.display_name), "%s: after research, and names %s" % [objective.id, needed.display_name])


func _test_locks() -> void:
	var simulation: Simulation
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		# A new one each time, because a technology can unlock several.
		simulation = _create()
		_give_all(simulation)
		var tile := Vector2i(57, 61) if definition.is_drill() else STATION
		var technology: TechnologyDefinition = TechnologyCatalog.find_for_building(definition.id)
		if technology == null:
			_expect(_try_place(simulation, definition, tile), "%s: needs no research" % definition.id)
			continue
		var before: String = _to_text(simulation)
		_expect(not _try_place(simulation, definition, tile) and _to_text(simulation) == before, "%s: refused, taking nothing" % definition.id)
		simulation.free_building = true
		_expect(_try_place(simulation, definition, tile), "%s: F2 ignores the lock" % definition.id)
		simulation.free_building = false
		simulation.research.mark_researched(technology)
		_expect(_try_place(simulation, definition, tile), "%s: allowed after %s" % [definition.id, technology.id])
	_expect(["farm", "water_purifier", "woodcutter"].all(func(id: String) -> bool: return TechnologyCatalog.find_for_building(id) != null), "farm, purifier and woodcutter need research")

	simulation = _create()
	_give_all(simulation)
	var workbench: MachineState = _place(simulation, &"workbench", STATION)
	var fuel: RecipeDefinition = workbench.definition.other_recipes[0]
	simulation.set_recipe(workbench, fuel)
	_expect(workbench.recipe != fuel, "Fuel: refused")
	simulation.research.mark_researched(TechnologyCatalog.find(&"forestry"))
	simulation.set_recipe(workbench, fuel)
	_expect(workbench.recipe == fuel, "Fuel: allowed after Forestry")
	for expected: Array in [[&"workbench", &"workshop_automation"], [&"drill", &"improved_drills"], [&"smelter", &"improved_smelting"], [&"generator", &"efficient_generators"]]:
		simulation = _create()
		_give_all(simulation)
		var id: int = _place(simulation, expected[0], Vector2i(57, 61)).building.id
		_expect(not simulation.upgrade_building(id), "%s upgrade: refused" % expected[0])
		simulation.research.mark_researched(TechnologyCatalog.find(expected[1]))
		_expect(simulation.upgrade_building(id), "%s upgrade: allowed after %s" % expected)


func _test_station() -> void:
	var simulation := _create()
	var agriculture: TechnologyDefinition = TechnologyCatalog.find(&"agriculture")
	_expect(not simulation.choose_technology(agriculture), "nothing can be chosen without a station")
	_give_all(simulation)
	var station: MachineState = _place(simulation, &"research_station", STATION)
	_expect(simulation.place_building(station.definition, Vector2i(70, 65), 0) == null, "only one station")
	simulation.free_building = true
	_expect(simulation.place_building(station.definition, Vector2i(70, 65), 0) == null, "not even with free building")
	simulation.free_building = false
	_run_ticks(simulation, 20)
	_expect(station.status == MachineState.Status.IDLE and not Diagnostics.is_stopped(station), "nothing chosen: idle without a warning")
	simulation.insert_items(station, &"wood", 5)
	_expect(not station.accepts(&"wood") and simulation.player_inventory.get_count(&"wood") == 999, "nothing chosen: takes nothing")
	_expect(not simulation.choose_technology(TechnologyCatalog.find(&"better_farming")), "locked technologies can't be chosen")
	_expect(simulation.choose_technology(agriculture), "available ones can")
	_run_ticks(simulation, 20)
	_expect(station.status == MachineState.Status.NO_INPUT and Diagnostics.is_stopped(station), "waits for items, with a warning")
	_expect(Diagnostics.explain(simulation, station) == "Waiting for iron ingot x10, wood x10", Diagnostics.explain(simulation, station))
	simulation.insert_items(station, &"coal", 5)
	simulation.insert_items(station, &"iron_ingot", 999)
	_expect(simulation.player_inventory.get_count(&"coal") == 999 and simulation.player_inventory.get_count(&"iron_ingot") == 989, "takes only what is needed")
	_expect(not station.accepts(&"iron_ingot") and station.accepts(&"wood"), "and no more of what is complete")
	simulation.insert_items(station, &"wood", 9)
	_run_ticks(simulation, 100)
	_expect(station.progress == 0, "doesn't start with 1 missing")
	simulation.insert_items(station, &"wood", 1)
	_run_ticks(simulation, 20)
	_expect(station.status == MachineState.Status.NO_POWER and station.progress == 0, "needs power")
	var generator: MachineState = _place(simulation, &"generator", GENERATOR)
	generator.input.add(&"coal", 20)
	_run_ticks(simulation, 599)
	_expect(simulation.get_power_networks()[0].used_kw == 40, "uses 40 kW")
	_expect(not simulation.research.is_done(agriculture) and station.progress == 599, "not done after 59.9 s")
	generator.is_on = false
	_run_ticks(simulation, 50)
	_expect(station.progress == 599, "no progress without power")
	generator.is_on = true
	var finished: Array[TechnologyDefinition] = []
	simulation.research.finished.connect(finished.append)
	_run_ticks(simulation, 1)
	_expect(simulation.research.is_done(agriculture) and finished == [agriculture], "done after 60 s with power, announced once")
	_run_ticks(simulation, 30)
	_expect(station.status == MachineState.Status.IDLE and simulation.research.current == null, "then idle, with nothing chosen")
	_expect(not simulation.choose_technology(agriculture), "and can't be done twice")
	_expect(simulation.progress.is_done(ObjectiveCatalog.get_all()[16]), "completes the objective")


func _test_switching() -> void:
	var simulation := _create()
	_give_all(simulation)
	var before: Dictionary[StringName, int] = simulation.player_inventory._counts.duplicate()
	var station: MachineState = _place(simulation, &"research_station", STATION)
	var tools: TechnologyDefinition = TechnologyCatalog.find(&"hand_tools")
	var forestry: TechnologyDefinition = TechnologyCatalog.find(&"forestry")
	simulation.choose_technology(forestry)
	simulation.insert_items(station, &"iron_ingot", 4)
	simulation.choose_technology(tools)
	_expect(station.input.get_total() == 0, "switching: the other one starts empty")
	simulation.insert_items(station, &"iron_ingot", 99)
	simulation.insert_items(station, &"mechanical_component", 99)
	_place(simulation, &"generator", GENERATOR).input.add(&"coal", 20)
	_run_ticks(simulation, 200)
	simulation.choose_technology(forestry)
	_run_ticks(simulation, 100)
	_expect(station.input.get_count(&"iron_ingot") == 4 and simulation.research.get_ticks(tools) == 200, "switching: both keep items and progress")
	var id: int = station.building.id
	simulation.remove_building(id)
	before[&"iron_ingot"] -= 9
	before[&"mechanical_component"] -= 2
	before[&"stone"] -= 10
	before[&"scrap"] -= 10
	_expect(simulation.player_inventory._counts.recursive_equal(before, 1), "removed: refunds the station, the items stay delivered")
	_expect(not simulation.choose_technology(tools), "removed: nothing can be chosen")
	station = _place(simulation, &"research_station", STATION)
	_expect(station.input.get_count(&"iron_ingot") == 4, "a new station goes on")
	simulation.choose_technology(tools)
	_run_ticks(simulation, 249)
	_expect(not simulation.research.is_done(tools), "with the rest of the time")
	_run_ticks(simulation, 1)
	_expect(simulation.research.is_done(tools), "and finishes")


func _test_conveyors() -> void:
	var simulation := _create()
	_give_all(simulation)
	var station: MachineState = _place(simulation, &"research_station", STATION)
	var storage: MachineState = _place(simulation, &"storage", Vector2i(61, 65))
	storage.input.add(&"iron_ingot", 30)
	for x: int in range(62, 65):
		_place(simulation, &"conveyor", Vector2i(x, 65))
	var belt: BeltState = simulation.belts.belts[simulation.buildings.get_at(Vector2i(62, 65)).id]
	var agriculture: TechnologyDefinition = TechnologyCatalog.find(&"agriculture")
	var sent: int = 0
	for index: int in 1500:
		if index == 100:
			_expect(station.input.get_total() == 0, "conveyor: waits while nothing is chosen")
			simulation.choose_technology(agriculture)
		if belt.items.is_empty():
			belt.items.append(BeltState.Item.new(&"iron_ingot", 0, 0))
			sent += 1
		simulation.tick()
	_expect(station.input.get_count(&"iron_ingot") == 10, "conveyor: brings exactly 10 ingots")
	var waiting: int = 0
	for other: BeltState in simulation.belts.belts.values():
		waiting += other.items.size()
	_expect(sent == 10 + waiting and waiting > 0, "conveyor: the rest waits, nothing lost")
	_expect(Diagnostics.explain(simulation, station) == "Waiting for wood x10", "conveyor: says what is missing")
	simulation.choose_technology(TechnologyCatalog.find(&"forestry"))
	_run_ticks(simulation, 40)
	_expect(station.input.get_count(&"iron_ingot") > 0 and not Diagnostics.is_stopped(station), "conveyor: goes on for the next one, without a warning while items come")


func _test_free_building() -> void:
	var simulation := _create()
	simulation.free_building = true
	var station: MachineState = _place(simulation, &"research_station", STATION)
	simulation.choose_technology(TechnologyCatalog.find(&"hand_tools"))
	_run_ticks(simulation, 460)
	_expect(station.status == MachineState.Status.NO_POWER, "F2: no items needed, but power")
	_place(simulation, &"generator", GENERATOR).input.add(&"coal", 20)
	_run_ticks(simulation, 450)
	_expect(simulation.research.is_done(TechnologyCatalog.find(&"hand_tools")), "F2: and time")


func _test_upgrades() -> void:
	# Building, items per minute before and after, kW before and after.
	for expected: Array in [[&"drill", 2, 4, 20, 30], [&"smelter", 6, 12, 30, 50]]:
		for is_upgraded: bool in [false, true]:
			var simulation := _create()
			simulation.free_building = true
			var machine: MachineState = _place(simulation, expected[0], Vector2i(57, 61))
			_place(simulation, &"generator", Vector2i(60, 61)).input.add(&"coal", 20)
			if is_upgraded:
				simulation.upgrade_building(machine.building.id)
			var made: int = 0
			for index: int in 6000:
				if expected[0] == &"smelter":
					machine.input.add(&"iron_ore", 1)
				simulation.machines.values()[1].input.add(&"coal", 1)
				simulation.tick()
				made += machine.output.get_total()
				machine.output.move_all_to(Inventory.new())
			_expect(made == 10 * expected[1 + int(is_upgraded)], "%s: %d in 10 minutes, upgraded %s" % [expected[0], made, is_upgraded])
			_expect(simulation.get_power_networks()[0].used_kw == expected[3 + int(is_upgraded)], "%s: uses %d kW" % [expected[0], expected[3 + int(is_upgraded)]])
			_expect(Diagnostics.get_max_cycles(machine) == expected[1 + int(is_upgraded)], "%s: shown rate" % expected[0])

	var simulation := _create()
	simulation.free_building = true
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(61, 63))
	var generator: MachineState = _place(simulation, &"generator", Vector2i(63, 65))
	generator.input.add(&"coal", 20)
	smelter.input.add(&"iron_ore", 10)
	_run_ticks(simulation, 50)
	simulation.upgrade_building(smelter.building.id)
	_expect(smelter.progress == 25 and smelter.duration == 50, "upgrade: half done stays half done")
	for id: StringName in [&"smelter", &"smelter"]:
		var other: MachineState = _place(simulation, id, Vector2i(61 + 3 * simulation.machines.size() - 6, 66))
		other.input.add(&"iron_ore", 10)
	_run_ticks(simulation, 5)
	var network: PowerSolver.Network = simulation.get_power_networks()[0]
	_expect(network.capacity_kw == 60 and network.needed_kw == 110 and network.used_kw == 50, "generator: 60 kW")
	var coal: int = generator.input.get_count(&"coal")
	simulation.upgrade_building(generator.building.id)
	_run_ticks(simulation, 5)
	network = simulation.get_power_networks()[0]
	_expect(network.capacity_kw == 100 and network.used_kw == 80, "generator: 100 kW at once")
	for machine: MachineState in simulation.machines.values():
		if machine != generator:
			machine.input.add(&"iron_ore", 10)
	_run_ticks(simulation, 300)
	_expect(coal - generator.input.get_count(&"coal") == 1, "generator: with the same coal")
	simulation.remove_building(generator.building.id)
	_expect(simulation.player_inventory.get_count(&"iron_ingot") == 0, "upgrade bought with F2: refunds nothing")

	simulation = _create()
	_give_all(simulation)
	_research_all(simulation)
	var before: Dictionary[StringName, int] = simulation.player_inventory._counts.duplicate()
	for id: StringName in [&"drill", &"smelter", &"generator"]:
		var machine: MachineState = _place(simulation, id, Vector2i(57, 61))
		simulation.upgrade_building(machine.building.id)
		_expect(simulation.player_inventory.get_count(&"iron_ingot") == 989, "%s: upgrade paid" % id)
		simulation.remove_building(machine.building.id)
		_expect(simulation.player_inventory._counts.recursive_equal(before, 1), "%s: refunded with its upgrade" % id)


func _test_farming() -> void:
	var simulation := _create()
	simulation.free_building = true
	var farm: MachineState = _place(simulation, &"farm", STATION)
	farm.input.add(&"water", 10)
	_run_ticks(simulation, 2400)
	_expect(farm.output.get_count(&"food") == 2, "farm: 2 food per crop")
	simulation.research.mark_researched(TechnologyCatalog.find(&"better_farming"))
	_run_ticks(simulation, 2400)
	_expect(farm.output.get_count(&"food") == 6, "farm: 4 after Better Farming")
	_expect(farm.input.get_count(&"water") == 6, "farm: from the same water")
	_expect(farm.recipe.outputs[&"food"] == 2, "farm: the recipe itself isn't changed")
	var second: MachineState = _place(simulation, &"farm", STATION + Vector2i(3, 0))
	_expect(second.produces[&"food"] == 4, "farm: new ones too")


func _test_player_effects() -> void:
	var simulation := _create()
	var tree: GatherableData.Gatherable = simulation.gatherables.get_all().filter(
		func(gatherable: GatherableData.Gatherable) -> bool: return gatherable.definition.id == &"tree"
	)[0]
	var ticks: Array[int] = []
	for tile: Vector2i in [tree.tile, Vector2i(57, 61)]:
		for has_tools: bool in [false, true]:
			simulation = _create()
			if has_tools:
				simulation.research.mark_researched(TechnologyCatalog.find(&"hand_tools"))
			simulation.player_position = Vector2(tile) + Vector2(0.5, 0.5)
			simulation.is_gathering = true
			var count: int = 0
			while simulation.player_inventory.get_total() < 4:
				simulation.tick()
				count += 1
			ticks.append(count)
	_expect(ticks[0] == 2 * ticks[1] and ticks[2] == 2 * ticks[3], "Hand Tools: twice as fast, ticks for 4 items: %s" % [ticks])
	for expected: Array in [[false, 1200], [true, 2400]]:
		var settings: SurvivalSettings = load("res://data/survival.tres")
		var survival := Survival.new(settings)
		if expected[0]:
			survival.warmth_time = TechnologyCatalog.find(&"field_gear").warmth_time
		var count: int = 0
		while survival.get_value(Survival.Need.WARMTH) > 0.0:
			survival.tick(true, false, false)
			count += 1
		_expect(count == expected[1], "warmth: lasts %d ticks" % count)
	simulation = _create()
	simulation.research.mark_researched(TechnologyCatalog.find(&"field_gear"))
	_expect(simulation.survival.warmth_time == 2.0 and simulation.research.walk_speed == 1.3, "Field Gear: reaches the player")


func _test_saves() -> void:
	var simulation := _create()
	_give_all(simulation)
	for id: StringName in [&"agriculture", &"water_treatment", &"hand_tools", &"better_farming"]:
		simulation.research.mark_researched(TechnologyCatalog.find(id))
	var station: MachineState = _place(simulation, &"research_station", STATION)
	_place(simulation, &"farm", Vector2i(68, 65)).input.add(&"water", 10)
	_place(simulation, &"generator", GENERATOR).input.add(&"coal", 20)
	simulation.choose_technology(TechnologyCatalog.find(&"workshop_automation"))
	simulation.insert_items(station, &"iron_ingot", 3)
	simulation.choose_technology(TechnologyCatalog.find(&"forestry"))
	simulation.insert_items(station, &"iron_ingot", 10)
	simulation.insert_items(station, &"mechanical_component", 4)
	_run_ticks(simulation, 123)
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	# Loaded over another game with other research.
	loaded.free_building = true
	_place(loaded, &"research_station", Vector2i(70, 70))
	loaded.choose_technology(TechnologyCatalog.find(&"hand_tools"))
	loaded.research.mark_researched(TechnologyCatalog.find(&"field_gear"))
	loaded.free_building = false
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "save: same after loading")
	_expect(loaded.research.walk_speed == 1.0 and loaded.gathering.speed == 2.0 and loaded.survival.warmth_time == 1.0, "save: effects of the loaded game only")
	_expect(loaded.machines[station.building.id].progress == 123, "save: station goes on")
	_run_ticks(simulation, 3000)
	_run_ticks(loaded, 3000)
	_expect(_to_text(loaded) == _to_text(simulation) and loaded.research.is_done(TechnologyCatalog.find(&"forestry")), "save: continues exactly the same")
	_expect(loaded.machines.values()[1].output.get_count(&"food") == 4, "save: farms keep Better Farming")
	loaded.choose_technology(TechnologyCatalog.find(&"workshop_automation"))
	_expect(loaded.machines[station.building.id].input.get_count(&"iron_ingot") == 3, "save: items of paused ones kept")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"no research": func(contents: Dictionary) -> void: contents.erase("research"),
		"unknown technology": func(contents: Dictionary) -> void: contents["research"]["done"].append("magic"),
		"technology of wrong type": func(contents: Dictionary) -> void: contents["research"]["done"].append(3.0),
		"unknown current one": func(contents: Dictionary) -> void: contents["research"]["current"] = "magic",
		"locked current one": func(contents: Dictionary) -> void: contents["research"]["current"] = "improved_drills",
		"negative time": func(contents: Dictionary) -> void: contents["research"]["started"]["forestry"]["ticks"] = -1.0,
		"items it doesn't need": func(contents: Dictionary) -> void: contents["research"]["started"]["forestry"]["items"] = {"coal": 1.0},
		"done and started": func(contents: Dictionary) -> void: contents["research"]["done"].append("forestry"),
	}
	var before: String = _to_text(loaded)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(contents))
		file.close()
		var is_rejected: bool = SaveManager.load_game(loaded, SAVE_PATH) == ERR_FILE_CORRUPT
		_expect(is_rejected and _to_text(loaded) == before, "save: rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(SAVE_PATH)


## Version 9 was written with a farm, a Woodcutter and an upgraded Workbench that
## makes Fuel, all bought, and no Water Purifier.
func _test_old_saves() -> void:
	var simulation := _create()
	_expect(SaveManager.load_game(simulation, "res://tests/data/save_v9.json") == OK, "version 9 loads")
	_expect(_get_done(simulation) == [&"agriculture", &"forestry", &"workshop_automation"], "version 9: %s" % [_get_done(simulation)])
	_expect(not simulation.progress.is_done(ObjectiveCatalog.get_all()[15]) and not simulation.progress.is_done(ObjectiveCatalog.get_all()[16]), "version 9: the research objectives are open")
	_expect(simulation.progress.is_done(ObjectiveCatalog.get_all()[20]), "version 9: finished objectives stay finished")
	var before: int = simulation.progress._counts[&"made_fuel"]
	_run_ticks(simulation, 1200)
	_expect(simulation.progress._counts[&"made_fuel"] > before, "version 9: still makes Fuel")
	for version: int in range(4, 11):
		simulation = _create()
		_expect(SaveManager.load_game(simulation, "res://tests/data/save_v%d.json" % version) == OK, "version %d loads" % version)
		var is_unlocked: bool = true
		for building: PlacedBuilding in simulation.buildings.get_all():
			is_unlocked = is_unlocked and simulation.get_building_lock(building.definition) == null
			for index: int in building.upgrades.size():
				is_unlocked = is_unlocked and simulation.get_upgrade_lock(building.definition.upgrades[index]) == null
		_expect(is_unlocked, "version %d: everything in use is researched: %s" % [version, _get_done(simulation)])

	# Used once, but gone by the time of the save.
	simulation = _create()
	simulation.free_building = true
	simulation.remove_building(_place(simulation, &"water_purifier", STATION).building.id)
	simulation.progress.add(&"made_fuel")
	SaveManager.save_game(simulation, SAVE_PATH)
	var contents: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	contents["version"] = 9.0
	contents.erase("research")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(contents))
	file.close()
	var loaded := _create()
	SaveManager.load_game(loaded, SAVE_PATH)
	_expect(_get_done(loaded) == [&"water_treatment", &"forestry"], "old save: things used earlier count too")
	DirAccess.remove_absolute(SAVE_PATH)


func _test_in_game() -> void:
	(load("res://scenes/ui/theme.tres") as Theme).default_font_size = 9
	root.size = Vector2i(1152, 648)
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var runner: SimulationRunner = main.get_node("SimulationRunner")
	runner.set_physics_process(false)
	var simulation: Simulation = runner.simulation
	_give_all(simulation)
	var bar: BuildBar = main.get_node("Interface/BuildBar")
	var placer: BuildingPlacer = main.get_node("BuildingPlacer")
	var farm: BuildingDefinition = BuildingCatalog.find(&"farm")
	_expect(bar._slots.values().filter(func(slot: BuildSlot) -> bool: return slot.is_locked()).size() == 25 and bar._slots[farm].is_locked(), "bar: 25 locked buildings, one is the farm")
	placer._select(farm)
	_expect(not placer.is_active() and bar._status.text == "Needs Agriculture. Press Y for research.", "bar: %s" % bar._status.text)
	var screen: ResearchScreen = main.get_node("Interface/ResearchScreen")
	await _press_key(KEY_Y)
	_expect(screen.visible and screen._message.text == "Build a Research Station to start", "Y opens the screen")
	await _press_key(KEY_Y)
	_expect(not screen.visible, "Y closes it")
	await _press_key(KEY_Y)
	await _press_key(KEY_ESCAPE)
	_expect(not screen.visible, "so does Esc")
	await _press_key(KEY_Y)
	await _press_key(KEY_TAB)
	_expect(not screen.visible and (main.get_node("Interface/FactoryOverview") as Control).visible, "Tab shows the overview instead")
	await _press_key(KEY_TAB)
	var station: MachineState = _place(simulation, &"research_station", STATION)
	placer._select(station.definition)
	_expect(bar._status.text == "Only 1 Research Station allowed" and not placer.is_active(), "bar: %s" % bar._status.text)
	var panel: MachinePanel = main.get_node("Interface/MachinePanel")
	panel._open(station)
	_expect(panel._status.text == "Idle, choose a technology" and panel._input_slots.is_empty(), "panel: asks for a technology")
	panel._research_button.pressed.emit()
	_expect(screen.visible and not panel.visible, "panel: opens the screen")
	var cards: Dictionary[StringName, TechnologyCard] = screen._tree._cards
	_expect(cards[&"agriculture"]._state.text == "Available" and cards[&"field_gear"]._state.text == "Locked", "screen: available and locked")
	cards[&"field_gear"].pressed.emit()
	_expect(simulation.research.current == null, "screen: locked ones can't be clicked")
	cards[&"hand_tools"].pressed.emit()
	cards[&"agriculture"].pressed.emit()
	_expect(cards[&"agriculture"]._state.text == "In progress, 0%" and screen._message.text == "Bring iron ingot x10, wood x10", "screen: %s" % screen._message.text)
	screen.hide()
	panel._open(station)
	_expect(panel._input_slots.size() == 2, "panel: a slot for each item")
	panel._input_slots[&"wood"].clicked.emit(MOUSE_BUTTON_LEFT, true)
	panel._input_slots[&"wood"].clicked.emit(MOUSE_BUTTON_RIGHT, true)
	_expect(station.input.get_count(&"wood") == 10, "panel: nothing can be taken back out")
	panel._fill_button.pressed.emit()
	panel._refresh()
	_expect(panel._input_slots[&"wood"].get_count_text() == "10/10" and simulation.research.is_ready(), "panel: %s" % panel._input_slots[&"wood"].get_count_text())
	_place(simulation, &"generator", GENERATOR).input.add(&"coal", 20)
	var view: Building = (main.get_node("BuildingManager") as BuildingManager)._views[station.building.id]
	_run_ticks(simulation, 300)
	await process_frame
	_expect(view._sprite.texture.resource_path.ends_with("research_station_on.png") and view._sprite.hframes == 4, "sprite: on while working")
	screen.open()
	_expect(cards[&"agriculture"]._state.text == "In progress, 50%", "screen: %s" % cards[&"agriculture"]._state.text)
	_run_ticks(simulation, 301)
	screen._refresh()
	_expect(cards[&"agriculture"]._state.text == "Done" and bar._status.text == "Researched: Agriculture", "screen: done")
	_expect(not bar._slots[farm].is_locked(), "bar: farm unlocked")
	screen.hide()
	await process_frame
	await process_frame
	_expect(view._sprite.texture.resource_path.ends_with("research_station_off.png"), "sprite: off again")

	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(61, 63))
	panel._open(smelter)
	panel._settings_tab.refresh()
	_expect(panel._settings_tab._upgrade.disabled and panel._settings_tab._upgrade_cost.text == "Needs Improved Smelting", "settings: locked upgrade")
	_research_all(simulation)
	panel._settings_tab.refresh()
	_expect(not panel._settings_tab._upgrade.disabled, "settings: unlocked while open")
	panel._settings_tab._upgrade.pressed.emit()
	panel._refresh()
	_expect(panel._power.get_text() == "50 kW", "panel: %s" % panel._power.get_text())
	smelter.input.add(&"iron_ore", 5)
	view = (main.get_node("BuildingManager") as BuildingManager)._views[smelter.building.id]
	_expect(view._sprite.texture.resource_path.ends_with("smelter_2_off.png"), "sprite: upgraded smelter")
	_run_ticks(simulation, 5)
	await process_frame
	await process_frame
	_expect(view._sprite.texture.resource_path.ends_with("smelter_2_on.png") and view._sprite.hframes == 4, "sprite: working upgraded smelter")
	panel.close()

	# Both walks start and end the same way, so only the speed differs.
	var player: Player = main.get_node("Entities/Player")
	var distances: Array[float] = []
	for speed: float in [1.0, 1.3]:
		simulation.research.walk_speed = speed
		player.global_position = Grid.tile_to_screen(Vector2i(64, 72))
		Input.action_press("move_down")
		for index: int in 3:
			await physics_frame
		var before: Vector2 = player.global_position
		for index: int in 20:
			await physics_frame
		distances.append(player.global_position.distance_to(before))
		Input.action_release("move_down")
		await physics_frame
	_expect(absf(distances[1] / distances[0] - 1.3) < 0.01, "walking: 30%% faster, %s" % [distances])


func _press_key(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _get_done(simulation: Simulation) -> Array[StringName]:
	var done: Array[StringName] = []
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if simulation.research.is_done(technology):
			done.append(technology.id)
	return done


func _create() -> Simulation:
	return Simulation.new(_world_data)


func _give_all(simulation: Simulation) -> void:
	for item: ItemDefinition in ItemCatalog.get_all():
		simulation.player_inventory.add(item.id, 999)


func _research_all(simulation: Simulation) -> void:
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		simulation.research.mark_researched(technology)


## Places and removes it. Returns whether that was possible.
func _try_place(simulation: Simulation, definition: BuildingDefinition, tile: Vector2i) -> bool:
	var building: PlacedBuilding = simulation.place_building(definition, tile, 0)
	if building != null:
		simulation.remove_building(building.id)
	return building != null


## Null for conveyors.
func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, 0)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
		return null
	return simulation.machines.get(building.id)


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
