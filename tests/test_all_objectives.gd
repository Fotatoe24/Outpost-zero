extends FactoryBot
## Plays from an empty inventory through every objective in order, with only
## simulated keys and mouse. Run with --fixed-fps 60.

## The first night comes when it comes, and ore that piled up during it can be
## enough for six ingots per minute. Water is also purified before a crop is ripe.
## So these may be done early.
const MAYBE_EARLY: Array[StringName] = [&"survive_night", &"ingots_per_minute", &"convey_clean_water"]
const ADVANCED_GENERATOR := Vector2i(72, 58)
const BEACON := Vector2i(73, 62)
const BESIDE_BEACON := Vector2i(72, 61)


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 8000
	await _start_game()
	_start_counting()
	await _play_opening()
	await _build_station()
	_check(16)
	await _research(&"agriculture")
	await _wait_until_done(17)
	_check(17)
	await _build_more_drills()
	await _wait_until_done(18)
	_check(18)
	await _wait_until_done(19)
	_check(19)
	for id: StringName in [&"water_treatment", &"forestry", &"workshop_automation"]:
		await _research(id)
	await _get_items({&"mechanical_component": 6})
	await _gather(&"wood", 65)
	await _gather(&"stone", 40)
	await _gather(&"scrap", 40)
	# From here the build bar doesn't cover the farm.
	await _walk_to(Vector2i(65, 69))
	await _build(&"farm", FARM)
	_check(20)
	await _build(&"water_purifier", PURIFIER)
	_check(21)
	await _build(&"water_collector", SUPPLY_COLLECTOR)
	await _drag_conveyors([SUPPLY_COLLECTOR + Vector2i.LEFT, PURIFIER])
	await _drag_conveyors([PURIFIER + Vector2i.DOWN, SHELTER + Vector2i.RIGHT])
	await _drag_conveyors([SUPPLY_COLLECTOR + Vector2i.DOWN, Vector2i(70, 67), Vector2i(67, 67)])
	await _drag_conveyors([Vector2i(67, 66), Vector2i(67, 65)])
	# The first crop takes a while.
	await _gather(&"food", 6)
	await _go_home()
	await _walk_to(BESIDE_SHELTER)
	await _press(KEY_T)
	await _wait_until_done(22)
	await _wait_until_done(23)
	await _press(KEY_T)
	_check(23)
	await _gather(&"wood", 20)
	await _gather(&"stone", 20)
	await _gather(&"scrap", 40)
	if _simulation.player_inventory.get_count(&"coal") < 3:
		await _mine(&"coal", 3)
	await _walk_to(FUEL_WORKBENCH + Vector2i(0, 2))
	await _build(&"woodcutter", WOODCUTTER)
	_check(24)
	# It shares the base's power, which is short, and would be served last.
	await _change_setting(WOODCUTTER, "High")
	await _build(&"workbench", FUEL_WORKBENCH)
	await _wait_until(func() -> bool: return _simulation.research.is_done(TechnologyCatalog.find(&"workshop_automation")))
	await _change_setting(FUEL_WORKBENCH, "Upgrade")
	_check(25)
	await _change_setting(FUEL_WORKBENCH, "Fuel")
	await _build(&"generator", FUEL_GENERATOR)
	await _drag_conveyors([Vector2i(57, 72), FUEL_WORKBENCH])
	await _drag_conveyors([Vector2i(59, 72), FUEL_GENERATOR])
	# To get it going. The coal is burned first.
	for index: int in 3:
		await _insert(FUEL_GENERATOR, &"coal", false)
	await _wait_until_done(26)
	_check(26)
	await _walk_to(BESIDE_SHELTER)
	_eats_by_hand = false
	await _press(KEY_T)
	await _wait_until_done(27)
	await _press(KEY_T)
	_check(27)
	_eats_by_hand = true
	await _get_items({&"mechanical_component": 3})
	await _gather(&"stone", 5)
	await _gather(&"food", 6)
	await _search_ruin(Vector2i(84, 74))
	_check(28)
	await _build_rich_drill()
	_check(29)
	await _go_home()
	_get_technologies()
	await _get_items({&"mechanical_component": 5})
	await _mine(&"coal", 20)
	await _go_home()
	await _insert(SECOND_GENERATOR, &"coal")
	await _make_steel(10)
	_check(30)
	await _gather(&"food", 6)
	await _make_circuits(10)
	_check(31)
	await _cook()
	_check(32)
	await _use_sensor()
	_check(33)
	await _research_the_last()
	_check(34)
	await _run_beacon()
	_check(35)

	var expected: Array[StringName] = []
	for objective: ObjectiveDefinition in _simulation.progress.get_objectives():
		expected.append(objective.id)
	_expect(_completed.size() == expected.size(), "all objectives completed")
	for id: StringName in MAYBE_EARLY:
		expected.erase(id)
		_completed.erase(id)
	_expect(_completed == expected, "in order, apart from %s" % [MAYBE_EARLY])
	_expect(_deaths == 0, "without dying")
	await _press(KEY_O)
	await _wait(400)
	var panel: ObjectivePanel = _main.get_node("Interface/Hud/%ObjectivePanel")
	_expect(panel.visible and panel._title.text == "Continue.", "the panel says to continue")
	var before: Vector2 = _player.global_position
	_set_key(KEY_D, true)
	await _wait(20)
	_set_key(KEY_D, false)
	_expect(_player.global_position != before, "and the player can go on")
	print("%d failures" % _failures)
	quit(_failures)


func _build_rich_drill() -> void:
	await _walk_to(Vector2i(101, 99))
	await _build(&"drill", Vector2i(101, 95))
	_expect(_machine(Vector2i(101, 95)).duration == 150, "mines twice as fast")


## test_full_research plays all the research, so here all but these are given.
func _get_technologies() -> void:
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if not technology.id in [&"autonomous_industry", &"signaling"] and technology != _simulation.research.current:
			_simulation.research.mark_researched(technology)


## Placed and filled without the mouse, wherever there is room in the range of the
## second generator.
func _cook() -> void:
	var kitchen: MachineState = _place_near_generator(&"kitchen")
	kitchen.input.add(&"food", 2)
	kitchen.input.add(&"clean_water", 1)
	_machine(SECOND_GENERATOR).input.add(&"coal", 5)
	await _wait_until_done(32)


## It switches the Kitchen, whose own meals it counts.
func _use_sensor() -> void:
	var sensor: MachineState = _place_near_generator(&"sensor")
	var kitchen: MachineState = _place_near_generator(&"kitchen")
	kitchen.is_on = false
	_simulation.sensors.watch(sensor, kitchen.building)
	sensor.sensor.item_id = &"meal"
	_simulation.sensors.toggle(sensor, kitchen.building)
	_machine(SECOND_GENERATOR).input.add(&"coal", 5)
	await _wait_until_done(33)


func _place_near_generator(id: StringName) -> MachineState:
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(SECOND_GENERATOR, Vector2i.ONE).grow(5)):
		if _simulation.can_place(BuildingCatalog.find(id), tile):
			return _simulation.machines[_simulation.buildings.place(BuildingCatalog.find(id), tile, 0, true).id]
	return null


func _research_the_last() -> void:
	_eats_by_hand = true
	var last: TechnologyDefinition = TechnologyCatalog.find(&"autonomous_industry")
	await _wait_fast(func() -> bool: return _simulation.research.current == null)
	_get_technologies()
	for item_id: StringName in last.cost:
		_simulation.player_inventory.add(item_id, last.cost[item_id] + 5)
	_machine(SECOND_GENERATOR).input.add(&"coal", 12)
	await _research(last.id)
	await _press(KEY_T)
	await _wait_until(func() -> bool: return _simulation.research.current == null)
	await _wait_until_done(34)
	await _press(KEY_T)


## What it costs is given, too. One generator full of coal is enough for the day.
func _run_beacon() -> void:
	_simulation.research.mark_researched(TechnologyCatalog.find(&"signaling"))
	var inventory: Inventory = _simulation.player_inventory
	for id: StringName in [&"advanced_generator", &"beacon"]:
		var definition: BuildingDefinition = BuildingCatalog.find(id)
		for item_id: StringName in definition.cost:
			inventory.add(item_id, definition.cost[item_id])
	inventory.add(&"coal", 50)
	await _gather(&"food", 6)
	await _walk_to(BESIDE_BEACON)
	await _build(&"advanced_generator", ADVANCED_GENERATOR)
	await _insert(ADVANCED_GENERATOR, &"coal")
	await _build(&"beacon", BEACON)
	await _walk_to(BESIDE_SHELTER)
	await _press(KEY_T)
	await _wait_until_done(35)
	_expect((_main.get_node("EndingScreen") as EndingScreen).visible, "the ending plays, also without the story")
	await _skip_ending()
	await _press(KEY_T)


func _check(count: int) -> void:
	var expected: Array[StringName] = _get_first_ids(count)
	for id: StringName in MAYBE_EARLY:
		if _completed.has(id) and not expected.has(id):
			expected.append(id)
	var is_same: bool = _completed.size() == expected.size() and expected.all(_completed.has)
	_expect(is_same, "first %d done, and no others: %s" % [count, _completed.size()])
