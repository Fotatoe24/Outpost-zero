extends SceneTree
## Checks Woodcutters, Fuel, recipe choice, upgrades, machine settings and saves
## in the simulation, and runs Woodcutter > Workbench > generator for an hour.

const SAVE_PATH := "user://test_woodcutter_and_settings.json"
## Beside six trees.
const WOODCUTTER := Vector2i(55, 72)
const ITEM_TICKS := 150
const HOUR_TICKS := 36000

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_cutting()
	_test_shared_trees()
	_test_gather_rates()
	_test_fuel()
	_test_recipe_choice()
	_test_upgrade()
	_test_switch()
	_test_priority()
	_test_output_limit()
	_test_chain("many trees", WOODCUTTER, 230)
	_test_chain("two trees", _find_spot(2), 90)
	_test_saves()
	_test_version_8()
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_cutting() -> void:
	var simulation := _create()
	var woodcutter: MachineState = _place(simulation, &"woodcutter", WOODCUTTER)
	var area: GatherArea = woodcutter.gather_area
	_expect(area.get_count() == 6 and area.get_empty_count() == 0, "woodcutter: 6 trees in range")
	var is_near: bool = true
	for source: GatherableData.Gatherable in area._sources:
		var distance: Vector2i = source.tile - WOODCUTTER
		is_near = is_near and source.definition.id == &"tree"
		is_near = is_near and distance.x >= -6 and distance.y >= -6 and distance.x <= 7 and distance.y <= 7
	_expect(is_near, "woodcutter: only trees, within 6 tiles")
	_run_ticks(simulation, 20)
	_expect(woodcutter.status == MachineState.Status.NO_POWER, "woodcutter: needs power")
	_add_power(simulation, Vector2i(60, 72))
	_run_ticks(simulation, ITEM_TICKS - 1)
	_expect(woodcutter.output.get_total() == 0 and _count_wood(area) == 30, "woodcutter: nothing after 14.9 s")
	_run_ticks(simulation, 1)
	_expect(woodcutter.output.get_count(&"wood") == 1 and _count_wood(area) == 29, "woodcutter: 1 wood from a tree after 15 s")
	_expect(simulation.get_power_networks()[0].used_kw == 15, "woodcutter: uses 15 kW")
	_run_ticks(simulation, ITEM_TICKS * 4)
	_expect(area.get_empty_count() == 1 and _count_wood(area) == 25, "woodcutter: finishes one tree before the next")
	var stump: GatherableData.Gatherable = area._sources.filter(func(tree: GatherableData.Gatherable) -> bool: return tree.is_empty())[0]
	_expect(not simulation.is_solid(stump.tile), "woodcutter: leaves a stump that doesn't block")
	# The tick in which it was cut counts too.
	_run_ticks(simulation, 2998)
	_expect(stump.is_empty(), "woodcutter: still a stump after 4:59.9")
	_run_ticks(simulation, 1)
	_expect(stump.remaining == 5, "woodcutter: a full tree again after 5 minutes")
	_expect(woodcutter.output.get_total() == 10 and woodcutter.status == MachineState.Status.OUTPUT_FULL, "woodcutter: holds 10")

	# All trees gone.
	for source: GatherableData.Gatherable in area._sources:
		while not source.is_empty():
			simulation.gatherables.take(source)
	woodcutter.output.move_all_to(Inventory.new())
	_run_ticks(simulation, 601)
	_expect(woodcutter.status == MachineState.Status.NOTHING_TO_GATHER, "woodcutter: stops without trees")
	var text: String = Diagnostics.explain(simulation, woodcutter)
	_expect(text.begins_with("No trees in range: the next one returns in "), "woodcutter: %s" % text)
	_expect(Diagnostics.is_stopped(woodcutter) and StatusIconView.ICONS.has(woodcutter.status), "woodcutter: with an icon")
	_expect(simulation.get_power_networks()[0].used_kw == 0, "woodcutter: and uses no power")
	_run_ticks(simulation, 2600)
	_expect(woodcutter.output.get_total() > 0, "woodcutter: goes on when they return")

	# Built on a stump, which then never returns.
	simulation = _create()
	woodcutter = _place(simulation, &"woodcutter", WOODCUTTER)
	var tree: GatherableData.Gatherable = woodcutter.gather_area._sources[0]
	simulation.gatherables.clear(tree.tile)
	_place(simulation, &"storage", tree.tile)
	_expect(woodcutter.gather_area.get_count() == 5, "woodcutter: stumps under buildings don't count")


func _test_shared_trees() -> void:
	var simulation := _create()
	var first: MachineState = _place(simulation, &"woodcutter", WOODCUTTER)
	var second: MachineState = _place(simulation, &"woodcutter", WOODCUTTER + Vector2i(0, 2))
	_add_power(simulation, Vector2i(60, 72))
	var trees: Dictionary[GatherableData.Gatherable, bool] = {}
	for machine: MachineState in [first, second]:
		for source: GatherableData.Gatherable in machine.gather_area._sources:
			trees[source] = true
	# One wood left in all of them together: both finish in the same tick.
	var last: GatherableData.Gatherable = first.gather_area._sources.filter(second.gather_area._sources.has)[0]
	for tree: GatherableData.Gatherable in trees:
		while tree.remaining > int(tree == last):
			simulation.gatherables.take(tree)
	_run_ticks(simulation, ITEM_TICKS)
	_expect(first.output.get_total() + second.output.get_total() == 1, "two woodcutters: the last wood is taken only once")
	_expect(last.is_empty() and last.remaining == 0, "two woodcutters: the tree is empty, not below")
	_run_ticks(simulation, 3200)
	_expect(second.output.get_total() > 0, "two woodcutters: the second goes on later")


func _test_gather_rates() -> void:
	var woodcutter: BuildingDefinition = BuildingCatalog.find(&"woodcutter")
	var tree: GatherableDefinition = GatherableCatalog.get_all()[0]
	for expected: Array in [[0, 0.0], [1, 0.8], [3, 2.4], [5, 4.0], [9, 4.0]]:
		var rate: float = Diagnostics.get_gather_rate(woodcutter, tree, expected[0])
		_expect(is_equal_approx(rate, expected[1]), "%d trees: %.1f wood per minute expected" % [expected[0], rate])
	# The estimate against what really happens in an hour.
	for count: int in [1, 3, 5]:
		var simulation := _create()
		var tile: Vector2i = _find_spot(count)
		var machine: MachineState = _place(simulation, &"woodcutter", tile)
		_add_power(simulation, tile + Vector2i(5, 0))
		var made: int = 0
		for index: int in HOUR_TICKS:
			simulation.tick()
			made += machine.output.remove(&"wood", 1)
			simulation.machines.values()[1].input.add(&"coal", 1)
		var estimate: float = Diagnostics.get_gather_rate(woodcutter, tree, count)
		_expect(absf(made / 60.0 - estimate) < 0.25, "%d trees at %s: %.2f per minute in an hour" % [count, tile, made / 60.0])


func _test_fuel() -> void:
	var simulation := _create()
	var generator: MachineState = _place(simulation, &"generator", Vector2i(63, 59))
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(61, 63))
	_run_ticks(simulation, 20)
	_expect(Diagnostics.explain(simulation, generator) == "Waiting for coal or fuel: needs 2/min", Diagnostics.explain(simulation, generator))
	_expect(generator.accepts(&"coal") and generator.accepts(&"fuel") and not generator.accepts(&"wood"), "generator: takes coal and fuel")
	generator.input.add(&"fuel", 2)
	generator.input.add(&"coal", 2)
	smelter.input.add(&"iron_ore", 10)
	for expected: Array in [[1, 2], [0, 2], [0, 1]]:
		_run_ticks(simulation, 300)
		var left: Array = [generator.input.get_count(&"coal"), generator.input.get_count(&"fuel")]
		_expect(left == expected, "generator: coal first, 1 every 30 s: %s left" % [left])
	_expect(Diagnostics.get_total_used(simulation, &"coal") == 1.0 and Diagnostics.get_total_used(simulation, &"fuel") == 1.0, "overview: coal and fuel counted separately")
	smelter.input.add(&"iron_ore", 10)
	smelter.output.move_all_to(Inventory.new())
	_run_ticks(simulation, 310)
	_expect(smelter.status == MachineState.Status.NO_POWER, "generator: stops without either")
	_expect(not simulation.progress._counts.has(&"burned_conveyed_fuel"), "objective: fuel by hand doesn't count")
	generator.add_from_belt(&"fuel")
	generator.input.add(&"coal", 1)
	_run_ticks(simulation, 300)
	_expect(not simulation.progress._counts.has(&"burned_conveyed_fuel"), "objective: nor coal burned before it")
	_run_ticks(simulation, 300)
	_expect(simulation.progress._counts.get(&"burned_conveyed_fuel") == 1, "objective: fuel by conveyor does")


func _test_recipe_choice() -> void:
	var simulation := _create()
	var workbench: MachineState = _place(simulation, &"workbench", Vector2i(65, 65))
	var fuel: RecipeDefinition = workbench.definition.other_recipes[0]
	workbench.input.add(&"iron_ingot", 5)
	_run_ticks(simulation, 150)
	_expect(workbench.output.get_count(&"mechanical_component") == 1 and workbench.progress == 50, "workbench: makes components first")
	_expect(not workbench.can_use(&"wood"), "workbench: takes no wood")
	simulation.set_recipe(workbench, workbench.recipe)
	_expect(workbench.progress == 50, "workbench: the same recipe again changes nothing")
	simulation.set_recipe(workbench, fuel)
	_expect(simulation.player_inventory.get_count(&"iron_ingot") == 3 and workbench.input.get_total() == 0, "workbench: ingots go back to the player")
	_expect(workbench.output.get_count(&"mechanical_component") == 1 and workbench.progress == 0, "workbench: the component stays inside")
	simulation.player_inventory.add(&"wood", 6)
	simulation.insert_items(workbench, &"wood", 6)
	_run_ticks(simulation, 99)
	_expect(workbench.output.get_count(&"fuel") == 0, "workbench: no fuel after 9.9 s")
	_run_ticks(simulation, 201)
	_expect(workbench.output.get_count(&"fuel") == 3 and workbench.input.get_total() == 0, "workbench: 6 wood into 3 fuel in 30 s")
	_expect(Diagnostics.get_total_made(simulation, &"fuel") == 3.0 and Diagnostics.get_total_used(simulation, &"wood") == 6.0, "overview: counts fuel and wood")
	_expect(Diagnostics.get_total_made(simulation, &"mechanical_component") == 1.0 and Diagnostics.get_total_used(simulation, &"iron_ingot") == 2.0, "overview: and still the earlier component")


func _test_upgrade() -> void:
	for is_belt_fed: bool in [false, true]:
		var simulation := _create()
		var workbench: MachineState = _place(simulation, &"workbench", Vector2i(65, 65))
		if is_belt_fed:
			simulation.upgrade_building(workbench.building.id)
		_place(simulation, &"conveyor", Vector2i(64, 65))
		_place(simulation, &"conveyor", Vector2i(66, 65))
		var storage: MachineState = _place(simulation, &"storage", Vector2i(67, 65))
		var belt: BeltState = simulation.belts.belts[simulation.buildings.get_at(Vector2i(64, 65)).id]
		for index: int in 2:
			belt.items.append(BeltState.Item.new(&"iron_ingot", BeltState.LENGTH / 2 * (1 - index), 0))
		_run_ticks(simulation, 200)
		_expect(storage.input.get_count(&"mechanical_component") == int(is_belt_fed), "upgrade: %s conveyors" % ("connects" if is_belt_fed else "without it, no"))
		_expect(Diagnostics.is_stopped(workbench) == false, "upgrade: no warning right after working")
		_run_ticks(simulation, 700)
		_expect(Diagnostics.is_stopped(workbench) == is_belt_fed, "upgrade: %s about missing input later" % ("warns" if is_belt_fed else "no warning"))

	var simulation := _create()
	_research_all(simulation)
	simulation.free_building = false
	simulation.player_inventory.add(&"wood", 20)
	simulation.player_inventory.add(&"mechanical_component", 3)
	simulation.player_inventory.add(&"scrap", 9)
	var id: int = _place(simulation, &"workbench", Vector2i(65, 65)).building.id
	_expect(not simulation.upgrade_building(id) and simulation.player_inventory.get_total() == 12, "upgrade: refused with 9 scrap, taking nothing")
	simulation.player_inventory.add(&"scrap", 1)
	_expect(simulation.upgrade_building(id) and simulation.player_inventory.get_total() == 0, "upgrade: costs 3 components and 10 scrap")
	_expect(not simulation.upgrade_building(id), "upgrade: only once")
	simulation.remove_building(id)
	var refund: Dictionary = {"wood": 20, "mechanical_component": 3, "scrap": 10}
	_expect(simulation.player_inventory.to_dictionary().recursive_equal(refund, 1), "upgrade: refunded with the building")
	# Every mix of paid and free.
	for is_building_free: bool in [false, true]:
		for is_upgrade_free: bool in [false, true]:
			simulation = _create()
			_research_all(simulation)
			for item_id: String in refund:
				simulation.player_inventory.add(StringName(item_id), refund[item_id])
			simulation.free_building = is_building_free
			id = _place(simulation, &"workbench", Vector2i(65, 65)).building.id
			simulation.free_building = is_upgrade_free
			simulation.upgrade_building(id)
			simulation.remove_building(id)
			_expect(simulation.player_inventory.to_dictionary().recursive_equal(refund, 1), "upgrade: nothing gained or lost with building free %s, upgrade free %s" % [is_building_free, is_upgrade_free])


func _test_switch() -> void:
	var simulation := _create()
	var generator: MachineState = _add_power(simulation, Vector2i(63, 59))
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(61, 63))
	smelter.input.add(&"iron_ore", 5)
	_run_ticks(simulation, 50)
	smelter.is_on = false
	_run_ticks(simulation, 1000)
	_expect(smelter.progress == 50 and smelter.input.get_total() == 5, "off: keeps items and progress")
	_expect(simulation.get_power_networks()[0].used_kw == 0 and generator.status == MachineState.Status.IDLE, "off: uses no power")
	_expect(not Diagnostics.is_stopped(smelter) and Diagnostics.explain(simulation, smelter) == "", "off: no warning")
	_expect(smelter.accepts(&"iron_ore"), "off: conveyors can still fill it")
	smelter.is_on = true
	_run_ticks(simulation, 50)
	_expect(smelter.output.get_total() == 1, "on again: goes on where it stopped")
	generator.is_on = false
	_run_ticks(simulation, 20)
	_expect(smelter.status == MachineState.Status.NO_POWER, "generator off: no power")
	_expect(Diagnostics.explain(simulation, smelter) == "No power: the generator in range is off", "generator off: says so")
	# Every kind of machine can be off, in every situation, without a warning.
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		if not definition.holds_items() or definition.is_storage():
			continue
		simulation = _create()
		var machine: MachineState = _place(simulation, definition.id, Vector2i(57, 61) if definition.is_drill() else Vector2i(65, 65))
		machine.is_on = false
		_run_ticks(simulation, 700)
		_expect(machine.status == MachineState.Status.SWITCHED_OFF and not Diagnostics.is_stopped(machine), "%s: can be off" % definition.id)
	simulation = _create()
	var campfire: MachineState = _place(simulation, &"campfire", Vector2i(65, 65))
	campfire.input.add(&"wood", 5)
	simulation.clock.ticks = 4300
	for is_on: bool in [true, false]:
		campfire.is_on = is_on
		simulation.survival.set_all(60)
		_run_ticks(simulation, 100)
		_expect((simulation.survival.get_value(Survival.Need.WARMTH) > 60.0) == is_on, "campfire: warm only while on (%s)" % is_on)


func _test_priority() -> void:
	# 60 kW for two smelters of 30, a purifier of 10 and a drill of 20.
	var simulation := _create()
	_add_power(simulation, Vector2i(63, 59))
	var smelters: Array[MachineState] = []
	for tile: Vector2i in [Vector2i(61, 63), Vector2i(64, 63), Vector2i(66, 61)]:
		smelters.append(_place(simulation, &"smelter", tile))
		smelters[-1].input.add(&"iron_ore", 10)
	var purifier: MachineState = _place(simulation, &"water_purifier", Vector2i(64, 61))
	purifier.input.add(&"water", 10)
	_expect(purifier.priority == BuildingDefinition.Priority.HIGH, "priority: purifiers start on High")
	_expect(smelters[0].priority == BuildingDefinition.Priority.NORMAL, "priority: others on Normal")
	_run_ticks(simulation, 1)
	_expect(_get_working([purifier] + smelters) == [true, true, false, false], "priority: the purifier first, then the oldest that fits")
	purifier.is_on = false
	_run_ticks(simulation, 1)
	_expect(_get_working(smelters) == [true, true, false], "priority: the oldest two of three smelters")
	smelters[2].priority = BuildingDefinition.Priority.HIGH
	_run_ticks(simulation, 1)
	_expect(_get_working(smelters) == [true, false, true], "priority: High before older ones")
	smelters[0].priority = BuildingDefinition.Priority.LOW
	_run_ticks(simulation, 1)
	_expect(_get_working(smelters) == [false, true, true], "priority: Low last")
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		var is_high: bool = definition.default_priority == BuildingDefinition.Priority.HIGH
		_expect(is_high == (definition.id in [&"water_purifier", &"beacon"]), "%s: default priority" % definition.id)


func _test_output_limit() -> void:
	var simulation := _create()
	_add_power(simulation, Vector2i(63, 59))
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(61, 63))
	smelter.input.add(&"iron_ore", 10)
	smelter.output_limit = 3
	_run_ticks(simulation, 900)
	_expect(smelter.output.get_total() == 3 and smelter.status == MachineState.Status.LIMIT_REACHED, "limit: stops at 3")
	_expect(not Diagnostics.is_stopped(smelter), "limit: without a warning")
	_expect(simulation.get_power_networks()[0].used_kw == 0, "limit: and without using power")
	smelter.output.remove(&"iron_ingot", 1)
	_run_ticks(simulation, 100)
	_expect(smelter.output.get_total() == 3, "limit: refills to 3")
	smelter.output_limit = MachineState.NO_LIMIT
	smelter.input.add(&"iron_ore", 4)
	_run_ticks(simulation, 900)
	_expect(smelter.output.get_total() == 10, "limit: none again, so 10")
	simulation = _create()
	var farm: MachineState = _place(simulation, &"farm", Vector2i(65, 65))
	farm.input.add(&"water", 10)
	farm.output_limit = 3
	_run_ticks(simulation, 7300)
	_expect(farm.output.get_total() == 4 and farm.status == MachineState.Status.LIMIT_REACHED, "limit: a farm can go 1 over")


## Woodcutter > Workbench > generator, which powers the Woodcutter.
func _test_chain(label: String, tile: Vector2i, expected_wood: int) -> void:
	var simulation := _create()
	var woodcutter: MachineState = _place(simulation, &"woodcutter", tile)
	_place(simulation, &"conveyor", tile + Vector2i(2, 0))
	var workbench: MachineState = _place(simulation, &"workbench", tile + Vector2i(3, 0))
	_place(simulation, &"conveyor", tile + Vector2i(4, 0))
	var generator: MachineState = _place(simulation, &"generator", tile + Vector2i(5, 0))
	simulation.upgrade_building(workbench.building.id)
	simulation.set_recipe(workbench, workbench.definition.other_recipes[0])
	generator.input.add(&"coal", 3)
	var before: Dictionary[GatherableData.Gatherable, int] = {}
	for source: GatherableData.Gatherable in woodcutter.gather_area._sources:
		before[source] = source.remaining
	var cut: int = 0
	var burned: int = 0
	var lost_ticks: int = 0
	var no_power_ticks: int = 0
	for tick: int in HOUR_TICKS:
		var progress_before: int = generator.progress
		simulation.tick()
		burned += int(generator.progress < progress_before)
		for source: GatherableData.Gatherable in before:
			cut += maxi(before[source] - source.remaining, 0)
			before[source] = source.remaining
		var made: int = simulation.progress._counts.get(&"made_fuel", 0)
		var coal: int = _count_everywhere(simulation, &"coal")
		var fuel_burned: int = burned - (3 - coal)
		var is_right: bool = _count_everywhere(simulation, &"wood") == cut - 2 * made
		is_right = is_right and _count_everywhere(simulation, &"fuel") == made - fuel_burned
		lost_ticks += int(not is_right)
		no_power_ticks += int(woodcutter.status == MachineState.Status.NO_POWER)
	print("      %s at %s: %d wood cut, %d fuel made, %d burned with coal, %d trees" % [
		label, tile, cut, simulation.progress._counts.get(&"made_fuel", 0), burned, woodcutter.gather_area.get_count()
	])
	_expect(lost_ticks == 0, "chain with %s: every item accounted for in every tick of an hour" % label)
	_expect(no_power_ticks == 0, "chain with %s: never without power" % label)
	_expect(cut >= expected_wood, "chain with %s: at least %d wood" % [label, expected_wood])
	_expect(generator.input.get_total() > 0, "chain with %s: with fuel left" % label)


func _test_saves() -> void:
	var simulation := _create()
	var woodcutter: MachineState = _place(simulation, &"woodcutter", WOODCUTTER)
	var workbench: MachineState = _place(simulation, &"workbench", WOODCUTTER + Vector2i(3, 0))
	_place(simulation, &"conveyor", WOODCUTTER + Vector2i(2, 0))
	_place(simulation, &"conveyor", WOODCUTTER + Vector2i(4, 0))
	var generator: MachineState = _place(simulation, &"generator", WOODCUTTER + Vector2i(5, 0))
	generator.input.add(&"fuel", 3)
	simulation.upgrade_building(workbench.building.id)
	simulation.set_recipe(workbench, workbench.definition.other_recipes[0])
	workbench.output_limit = 7
	workbench.priority = BuildingDefinition.Priority.LOW
	woodcutter.priority = BuildingDefinition.Priority.HIGH
	var purifier: MachineState = _place(simulation, &"water_purifier", Vector2i(65, 65))
	purifier.is_on = false
	_run_ticks(simulation, 1234)
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "save: same after loading")
	var loaded_bench: MachineState = loaded.machines[workbench.building.id]
	_expect(loaded_bench.recipe == workbench.recipe and loaded_bench.output_limit == 7 and loaded_bench.priority == BuildingDefinition.Priority.LOW, "save: recipe, limit and priority kept")
	_expect(not loaded.machines[purifier.building.id].is_on and not loaded_bench.building.is_hand_loaded(), "save: switch and upgrade kept")
	_run_ticks(simulation, 5000)
	_run_ticks(loaded, 5000)
	_expect(_to_text(loaded) == _to_text(simulation), "save: continues exactly the same")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"switch of wrong type": func(contents: Dictionary) -> void: contents["machines"][0]["is_on"] = 1.0,
		"unknown priority": func(contents: Dictionary) -> void: contents["machines"][0]["priority"] = "highest",
		"negative limit": func(contents: Dictionary) -> void: contents["machines"][0]["output_limit"] = -1.0,
		"unknown recipe": func(contents: Dictionary) -> void: contents["machines"][1]["recipe"] = "make_gold",
		"recipe of wrong type": func(contents: Dictionary) -> void: contents["machines"][1]["recipe"] = 3.0,
		"too many upgrades": func(contents: Dictionary) -> void: contents["buildings"][1]["upgrades"] = [true, true],
		"upgrades of a woodcutter": func(contents: Dictionary) -> void: contents["buildings"][0]["upgrades"] = [true],
		"upgrade of wrong type": func(contents: Dictionary) -> void: contents["buildings"][1]["upgrades"] = ["free"],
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


## Written by version 8, with every objective done, a purifier, and a Workbench
## and a generator that had worked for 45 seconds.
func _test_version_8() -> void:
	var simulation := _create()
	_expect(SaveManager.load_game(simulation, "res://tests/data/save_v8.json") == OK, "version 8 loads")
	var left: Array[StringName] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		if not simulation.progress.is_done(objective):
			left.append(objective.id)
	_expect(left == [&"build_research_station", &"research_technology", &"build_woodcutter", &"upgrade_workbench", &"convey_fuel", &"find_ruin", &"build_rich_drill", &"make_steel", &"make_circuits", &"research_everything", &"call_for_help"], "version 8: only the new objectives left: %s" % [left])
	var purifier: MachineState = simulation.machines[4]
	_expect(purifier.priority == BuildingDefinition.Priority.HIGH and purifier.is_on, "version 8: purifiers get High")
	var workbench: MachineState = simulation.machines[2]
	_expect(workbench.recipe.id == &"make_component" and workbench.output_limit == 0 and workbench.building.upgrades.is_empty(), "version 8: the Workbench as before")
	_expect(Diagnostics.get_total_made(simulation, &"mechanical_component") == 4.0 and Diagnostics.get_total_used(simulation, &"coal") == 1.0, "version 8: rates of the last minute kept")
	_run_ticks(simulation, 100)
	_expect(workbench.output.get_count(&"mechanical_component") == 5, "version 8: and it goes on working")


## The panel, the placing preview and the sprites.
func _test_in_game() -> void:
	(load("res://scenes/ui/theme.tres") as Theme).default_font_size = 9
	root.size = Vector2i(1152, 648)
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var runner: SimulationRunner = main.get_node("SimulationRunner")
	runner.set_physics_process(false)
	var simulation: Simulation = runner.simulation
	simulation.free_building = true
	var workbench: MachineState = _place(simulation, &"workbench", Vector2i(65, 65))
	var view: Building = (main.get_node("BuildingManager") as BuildingManager)._views[workbench.building.id]
	workbench.input.add(&"iron_ingot", 4)
	_run_ticks(simulation, 110)
	var panel: MachinePanel = main.get_node("Interface/MachinePanel")
	panel._open(workbench)
	_expect(panel._status_tab.visible and not panel._settings_tab.visible and panel._input_slots.size() == 1 and panel._output_slots.size() == 1, "panel: opens on Status")
	panel._settings_button.button_pressed = true
	_expect(not panel._status_tab.visible and panel._settings_tab.visible, "panel: Settings shows the settings")
	var texts: Array[String] = _get_button_texts(panel)
	_expect(texts == ["On", "Off", "-", "+", "Mechanical component", "Fuel", "Upgrade"], "panel: workbench settings %s" % [texts])
	_press(panel, "Off")
	_expect(not workbench.is_on, "panel: Off")
	_press(panel, "On")
	_expect(workbench.is_on, "panel: On")
	for expected: int in [10, 9]:
		_press(panel, "-")
		_expect(workbench.output_limit == expected, "panel: limit %d" % expected)
	_press(panel, "+")
	_press(panel, "+")
	_expect(workbench.output_limit == 0 and panel._settings_tab._limit.text == "No limit", "panel: no limit after 10")
	_press(panel, "Fuel")
	await process_frame
	await process_frame
	_expect(workbench.recipe.id == &"make_fuel" and panel._input_slots.keys() == [&"wood"] and panel._output_slots.keys() == [&"fuel", &"mechanical_component"], "panel: fuel, with slots for wood, fuel and the old component")
	_expect(view._sprite.texture.resource_path.ends_with("workbench.png"), "sprite: normal")
	_press(panel, "Upgrade")
	_expect(view._sprite.texture.resource_path.ends_with("workbench_upgraded.png"), "sprite: upgraded")
	_expect(not _get_button_texts(panel).has("Upgrade"), "panel: nothing left to upgrade")
	for expected: Array in [
		[&"generator", ["On", "Off", "Upgrade"]], [&"campfire", ["On", "Off"]], [&"water_collector", ["On", "Off", "-", "+"]],
		[&"water_purifier", ["On", "Off", "High", "Normal", "Low", "-", "+"]],
	]:
		var machine: MachineState = _place(simulation, expected[0], Vector2i(62, 65))
		panel._open(machine)
		_expect(_get_button_texts(panel) == expected[1], "panel: %s settings" % expected[0])
		if expected[0] == &"water_purifier":
			_press(panel, "Low")
			_expect(machine.priority == BuildingDefinition.Priority.LOW, "panel: priority Low")
		simulation.remove_building(machine.building.id)
	panel._open(_place(simulation, &"shelter", Vector2i(61, 65)))
	_expect(not panel._settings_button.visible and panel._status_tab.visible, "panel: no settings for a shelter")
	panel.close()
	var placer: BuildingPlacer = main.get_node("BuildingPlacer")
	placer._select(BuildingCatalog.find(&"woodcutter"))
	var lines: Array[String] = placer._describe_gather_area(simulation.get_gather_area(placer._definition, Rect2i(WOODCUTTER, Vector2i(2, 2))))
	_expect(lines == ["6 trees in range", "about 4 wood/min"], "placing: %s" % [lines])
	_expect(placer._definition.get_range() == 6, "placing: range of 6 tiles")
	placer._select(null)


func _get_button_texts(panel: MachinePanel) -> Array[String]:
	var texts: Array[String] = []
	for button: Button in panel._settings_tab.find_children("*", "Button", true, false):
		texts.append(button.text)
	return texts


func _press(panel: MachinePanel, text: String) -> void:
	for button: Button in panel._settings_tab.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return
	_expect(false, "there is a button %s" % text)


## A place for the whole chain with exactly this many trees around the Woodcutter.
func _find_spot(count: int) -> Vector2i:
	var simulation := _create()
	var definition: BuildingDefinition = BuildingCatalog.find(&"woodcutter")
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(20, 20, 80, 80)):
		if not simulation.can_place(definition, tile):
			continue
		var is_free: bool = true
		for x: int in range(2, 6):
			is_free = is_free and simulation.can_place(BuildingCatalog.find(&"storage"), tile + Vector2i(x, 0))
		if is_free and simulation.get_gather_area(definition, Rect2i(tile, definition.footprint)).get_count() == count:
			return tile
	_expect(false, "a spot with %d trees exists" % count)
	return Vector2i.ZERO


func _create() -> Simulation:
	var simulation := Simulation.new(_world_data)
	simulation.free_building = true
	simulation.exploration.reveal(WorldData.START_TILE, 100)
	return simulation


func _research_all(simulation: Simulation) -> void:
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		simulation.research.mark_researched(technology)


## Null for conveyors.
func _place(simulation: Simulation, id: StringName, tile: Vector2i, rotation: int = 0) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, rotation)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
		return null
	return simulation.machines.get(building.id)


func _add_power(simulation: Simulation, tile: Vector2i) -> MachineState:
	var generator: MachineState = _place(simulation, &"generator", tile)
	generator.input.add(&"coal", 20)
	return generator


func _get_working(machines: Array) -> Array[bool]:
	var working: Array[bool] = []
	for machine: MachineState in machines:
		working.append(machine.status == MachineState.Status.WORKING)
	return working


func _count_wood(area: GatherArea) -> int:
	var total: int = 0
	for source: GatherableData.Gatherable in area._sources:
		total += source.remaining
	return total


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


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
