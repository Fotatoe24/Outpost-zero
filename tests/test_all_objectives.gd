extends FactoryBot
## Plays from an empty inventory through every objective in order, with only
## simulated keys and mouse. Run with --fixed-fps 60.

## The first night comes when it comes, and ore that piled up during it can be
## enough for six ingots per minute. Water is also purified before a crop is ripe.
## So these may be done early.
const MAYBE_EARLY: Array[StringName] = [&"survive_night", &"ingots_per_minute", &"convey_clean_water"]

const ASSEMBLER := Vector2i(63, 66)


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 8000
	await _start_game()
	_start_counting()
	await _play_opening()
	await _build_station()
	_check(15)
	await _research(&"agriculture")
	await _wait_until_done(16)
	_check(16)
	await _build_more_drills()
	await _wait_until_done(17)
	_check(17)
	await _wait_until_done(18)
	_check(18)
	for id: StringName in [&"water_treatment", &"forestry", &"workshop_automation"]:
		await _research(id)
	await _get_items({&"mechanical_component": 6})
	await _gather(&"wood", 65)
	await _gather(&"stone", 40)
	await _gather(&"scrap", 40)
	# From here the build bar doesn't cover the farm.
	await _walk_to(Vector2i(65, 69))
	await _build(&"farm", FARM)
	_check(19)
	await _build(&"water_purifier", PURIFIER)
	_check(20)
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
	await _wait_until_done(21)
	await _wait_until_done(22)
	await _press(KEY_T)
	_check(22)
	await _gather(&"wood", 20)
	await _gather(&"stone", 20)
	await _gather(&"scrap", 40)
	if _simulation.player_inventory.get_count(&"coal") < 3:
		await _mine(&"coal", 3)
	await _walk_to(FUEL_WORKBENCH + Vector2i(0, 2))
	await _build(&"woodcutter", WOODCUTTER)
	_check(23)
	# It shares the base's power, which is short, and would be served last.
	await _change_setting(WOODCUTTER, "High")
	await _build(&"workbench", FUEL_WORKBENCH)
	await _wait_until(func() -> bool: return _simulation.research.is_done(TechnologyCatalog.find(&"workshop_automation")))
	await _change_setting(FUEL_WORKBENCH, "Upgrade")
	_check(24)
	await _change_setting(FUEL_WORKBENCH, "Fuel")
	await _build(&"generator", FUEL_GENERATOR)
	await _drag_conveyors([Vector2i(57, 72), FUEL_WORKBENCH])
	await _drag_conveyors([Vector2i(59, 72), FUEL_GENERATOR])
	# To get it going. The coal is burned first.
	for index: int in 3:
		await _insert(FUEL_GENERATOR, &"coal", false)
	await _wait_until_done(25)
	_check(25)
	await _walk_to(BESIDE_SHELTER)
	_eats_by_hand = false
	await _press(KEY_T)
	await _wait_until_done(26)
	await _press(KEY_T)
	_check(26)
	_eats_by_hand = true
	await _get_items({&"mechanical_component": 3})
	await _gather(&"stone", 5)
	await _gather(&"food", 6)
	await _search_ruin(Vector2i(84, 74))
	_check(27)
	await _build_rich_drill()
	_check(28)
	await _go_home()
	_get_technologies()
	await _make_steel()
	_check(29)
	await _make_circuits()
	_check(30)
	await _research_the_last()
	_check(31)

	var expected: Array[StringName] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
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
	_expect(panel.visible and panel._title.text == "Your factory runs itself", "the panel says the factory runs itself")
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


## test_full_research plays all the research, so here all but the last are given.
func _get_technologies() -> void:
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if technology.id != &"autonomous_industry" and technology != _simulation.research.current:
			_simulation.research.mark_researched(technology)


func _make_steel() -> void:
	await _get_items({&"mechanical_component": 5})
	await _get_items({&"iron_ingot": 55})
	await _mine(&"coal", 40)
	await _go_home()
	await _insert(SECOND_GENERATOR, &"coal")
	await _change_setting(SMELTER, "Steel")
	await _make(SMELTER, [&"iron_ingot", &"coal"], &"steel", 10, STORAGE)


## Copper is mined by hand on the nearest patch, and all the rest is made at home.
func _make_circuits() -> void:
	await _gather(&"food", 6)
	await _gather(&"stone", 20)
	await _mine(&"copper_ore", 15)
	await _go_home()
	await _change_setting(SMELTER, "Copper ingot")
	await _make(SMELTER, [&"copper_ore"], &"copper_ingot", 15, STORAGE)
	await _build(&"assembler", ASSEMBLER)
	await _make(ASSEMBLER, [&"copper_ingot"], &"wire", 30, ASSEMBLER)
	await _change_setting(ASSEMBLER, "Circuit")
	await _make(ASSEMBLER, [&"wire", &"iron_ingot"], &"circuit", 10, ASSEMBLER)


## Fills a machine by hand until the player has enough of what it makes. That is
## taken from the machine, or from where a conveyor brings it.
func _make(tile: Vector2i, inputs: Array[StringName], item_id: StringName, amount: int, from: Vector2i) -> void:
	var inventory: Inventory = _simulation.player_inventory
	while inventory.get_count(item_id) < amount and _is_in_time():
		await _go_home()
		for input_id: StringName in inputs:
			if inventory.get_count(input_id) > 0 and _machine(tile).input.has_space_for_item(input_id):
				await _insert(tile, input_id)
		await _wait(10)
		await _wait_fast(func() -> bool: return _machine(tile).status != MachineState.Status.WORKING)
		await _go_home()
		if _machine(from).output.get_count(item_id) > 0:
			await _take(from, item_id)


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
	await _wait_until_done(31)
	await _press(KEY_T)


func _check(count: int) -> void:
	var expected: Array[StringName] = _get_first_ids(count)
	for id: StringName in MAYBE_EARLY:
		if _completed.has(id) and not expected.has(id):
			expected.append(id)
	var is_same: bool = _completed.size() == expected.size() and expected.all(_completed.has)
	_expect(is_same, "first %d done, and no others: %s" % [count, _completed.size()])
