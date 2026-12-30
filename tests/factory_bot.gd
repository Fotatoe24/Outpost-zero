class_name FactoryBot
extends PlayerBot
## Base for tests that build a whole factory in the same place. Plays from an
## empty inventory to ingots in storage, and knows how to get and research things.
## The places are only variables because SettlerBot picks its own.

var HOME := Vector2i(64, 63)
var GENERATOR := Vector2i(63, 62)
var SECOND_GENERATOR := Vector2i(63, 64)
var SMELTER := Vector2i(61, 59)
var WORKBENCH := Vector2i(65, 65)
var STORAGE := Vector2i(64, 60)
var CAMPFIRE := Vector2i(62, 62)
var COLLECTOR := Vector2i(65, 60)
var SHELTER := Vector2i(67, 64)
var BESIDE_SHELTER := Vector2i(66, 64)
## Supplies the farm and the purifier, which supply the shelter.
var SUPPLY_COLLECTOR := Vector2i(70, 62)
var PURIFIER := Vector2i(68, 62)
var BESIDE_PURIFIER := Vector2i(67, 62)
var FARM := Vector2i(66, 67)
## Beside six trees.
var WOODCUTTER := Vector2i(55, 72)
var FUEL_WORKBENCH := Vector2i(58, 72)
var FUEL_GENERATOR := Vector2i(60, 72)
var STATION := Vector2i(68, 59)
## Within reach of the station.
var BESIDE_STATION := Vector2i(67, 62)
var ASSEMBLER := Vector2i(63, 66)
var COAL_DRILL := Vector2i(66, 57)
var IRON_DRILLS: Array[Vector2i] = [Vector2i(58, 61), Vector2i(58, 63), Vector2i(56, 64)]

## IDs of objectives in the order they were completed.
var _completed: Array[StringName] = []
var _deaths: int = 0


func _start_counting() -> void:
	_simulation.progress.completed.connect(
		func(objective: ObjectiveDefinition) -> void:
			_completed.append(objective.id)
			_report("done: %s" % objective.title)
	)
	_simulation.research.finished.connect(
		func(technology: TechnologyDefinition) -> void: _report("researched: %s" % technology.display_name)
	)
	_simulation.player_died.connect(func(_lost: Dictionary, _is_at_shelter: bool) -> void:
		_deaths += 1
		_report("died")
	)


## Called when the first `count` objectives should be done.
func _check(_count: int) -> void:
	pass


## The first 15 objectives.
func _play_opening() -> void:
	# The panel would cover some of the tiles to click.
	await _press(KEY_O)
	await _gather(&"wood", 45)
	_check(1)
	await _build(&"workbench", WORKBENCH)
	_check(2)
	await _gather(&"stone", 5)
	await _walk_to(HOME)
	await _build(&"campfire", CAMPFIRE)
	_check(3)
	await _gather(&"scrap", 5)
	await _walk_to(HOME)
	await _build(&"water_collector", COLLECTOR)
	_check(4)
	await _gather(&"stone", 110)
	await _gather(&"scrap", 79)
	_check(5)
	await _gather(&"wood", 67)
	await _gather(&"food", 6)
	await _go_home()
	await _make_axe()
	_check(6)
	await _build(&"generator", GENERATOR)
	await _build(&"smelter", SMELTER)
	_check(7)
	await _mine(&"coal", 24)
	await _go_home()
	await _insert(GENERATOR, &"coal")
	_check(8)
	# Ten wood keep the campfire going until after the night.
	await _insert(CAMPFIRE, &"wood")
	# 18 components, so 36 ingots, in batches that fit the smelter.
	for batch: int in [10, 10, 10, 6]:
		await _mine(&"iron_ore", batch)
		await _go_home()
		await _insert(SMELTER, &"iron_ore")
		await _wait_until(func() -> bool: return _machine(SMELTER).output.get_total() == batch)
		await _take(SMELTER, &"iron_ingot")
		if not _completed.has(&"craft_components"):
			_check(9)
		await _insert(WORKBENCH, &"iron_ingot")
		await _wait_until(func() -> bool: return _machine(WORKBENCH).input.get_total() == 0)
		await _take(WORKBENCH, &"mechanical_component")
		_check(10)

	await _build(&"drill", IRON_DRILLS[0])
	_check(11)
	await _build(&"shelter", SHELTER)
	_check(12)
	await _walk_to(BESIDE_SHELTER)
	await _press(KEY_T)
	await _wait_until(_simulation.clock.is_night)
	await _press(KEY_T)
	var started: int = _ticks
	var day: int = _simulation.clock.get_day()
	_set_key(KEY_E, true)
	await _wait_until(func() -> bool: return not _simulation.clock.is_night())
	_set_key(KEY_E, false)
	var slept_seconds: float = (_ticks - started) / 60.0
	_expect(_simulation.clock.get_day() == day + 1 and slept_seconds < 25.0, "slept until morning in %.0f s" % slept_seconds)
	_check(13)
	# The generator burned most of its coal in the meantime.
	await _mine(&"coal", 20)
	await _go_home()
	await _insert(GENERATOR, &"coal")
	await _drag_conveyors([Vector2i(60, 61), Vector2i(61, 61), Vector2i(61, 60)])
	await _wait_until_done(14)
	_check(14)
	await _build(&"storage", STORAGE)
	await _drag_conveyors([Vector2i(63, 60), STORAGE])
	await _wait_until_done(15)
	_check(15)


## Needs a second generator, because the drill and the smelter leave only 10 kW.
func _build_station() -> void:
	await _mine(&"coal", 20)
	await _go_home()
	await _build(&"generator", SECOND_GENERATOR)
	await _insert(SECOND_GENERATOR, &"coal")
	await _walk_to(BESIDE_STATION)
	await _build(&"research_station", STATION)


## A coal drill for the first generator, and two more iron drills.
func _build_more_drills() -> void:
	await _go_home()
	await _build(&"drill", COAL_DRILL)
	await _drag_conveyors([Vector2i(66, 59), Vector2i(66, 62), GENERATOR])
	await _build(&"drill", IRON_DRILLS[1])
	await _build(&"drill", IRON_DRILLS[2])
	await _drag_conveyors([Vector2i(57, 66), Vector2i(57, 67), Vector2i(61, 67), Vector2i(61, 61)])
	await _drag_conveyors([Vector2i(60, 63), Vector2i(61, 63)])


## Gets everything for a technology, waits until the station is free, and starts
## it. What it needs is gathered while the one before is being researched.
func _research(id: StringName) -> void:
	var technology: TechnologyDefinition = TechnologyCatalog.find(id)
	await _get_items(technology.cost)
	await _walk_to(BESIDE_STATION)
	await _wait_fast(func() -> bool: return _simulation.research.current == null)
	await _walk_to(BESIDE_STATION)
	await _press(KEY_Y)
	var screen: ResearchScreen = _main.get_node("Interface/ResearchScreen")
	(screen.get_node("%Scroll") as ScrollContainer).ensure_control_visible(screen._tree._cards[id])
	await _wait(3)
	await _click(screen._tree._cards[id].get_global_rect().get_center())
	_expect(_simulation.research.current == technology, "%s chosen" % id)
	await _press(KEY_Y)
	while not _simulation.research.is_ready() and _is_in_time():
		# Some may have been eaten while waiting.
		var missing: Dictionary[StringName, int] = _simulation.research.get_missing_items(technology)
		await _get_items(missing)
		await _walk_to(BESIDE_STATION)
		for item_id: StringName in missing:
			await _insert(STATION, item_id)
	_expect(_simulation.research.is_ready(), "%s: everything delivered" % id)


func _is_built(tile: Vector2i) -> bool:
	return _simulation.buildings.get_at(tile) != null


## Until the inventory has all of them at once.
func _get_items(cost: Dictionary[StringName, int]) -> void:
	# Parts first, because they use up ingots and wood.
	var order: Array[StringName] = [&"circuit", &"steel", &"mechanical_component", &"fuel", &"clean_water", &"food", &"wood", &"stone", &"iron_ingot", &"coal"]
	var is_missing := func(item_id: StringName) -> bool:
		return _simulation.player_inventory.get_count(item_id) < cost.get(item_id, 0)
	while order.any(is_missing) and _is_in_time():
		for item_id: StringName in order.filter(is_missing):
			match item_id:
				&"circuit":
					await _make_circuits(cost[item_id])
				&"steel":
					await _make_steel(cost[item_id])
				&"mechanical_component":
					await _craft(item_id, &"iron_ingot", cost[item_id])
				&"fuel":
					await _craft(item_id, &"wood", cost[item_id])
				&"clean_water":
					await _purify(cost[item_id])
				&"iron_ingot":
					await _collect_ingots(cost[item_id])
				&"coal":
					await _mine(item_id, cost[item_id])
				_:
					await _gather(item_id, cost[item_id])


## From the storage. Mines ore by hand while the drills don't fill the smelter.
func _collect_ingots(amount: int) -> void:
	var inventory: Inventory = _simulation.player_inventory
	while inventory.get_count(&"iron_ingot") < amount and _is_in_time():
		await _look_after_player()
		await _go_home()
		if _machine(STORAGE).input.get_count(&"iron_ingot") > 0:
			await _take(STORAGE, &"iron_ingot")
		var missing: int = amount - inventory.get_count(&"iron_ingot")
		if missing > 0 and _machine(SMELTER).input.get_total() <= 5:
			await _mine(&"iron_ore", mini(missing, 10 - _machine(SMELTER).input.get_total()))
			await _go_home()
			await _insert(SMELTER, &"iron_ore")
		if missing > 0:
			var wanted: int = mini(missing, 20)
			await _wait_fast(func() -> bool: return _machine(STORAGE).input.get_count(&"iron_ingot") >= wanted)


## At the Workbench by hand, in batches that fit. Two of the ingredient make one.
func _craft(item_id: StringName, ingredient: StringName, amount: int) -> void:
	var inventory: Inventory = _simulation.player_inventory
	while inventory.get_count(item_id) < amount and _is_in_time():
		var batch: int = mini(amount - inventory.get_count(item_id), 10)
		if ingredient == &"wood":
			await _gather(ingredient, 2 * batch)
		else:
			await _collect_ingots(2 * batch)
		await _go_home()
		var is_fuel: bool = _machine(WORKBENCH).recipe.outputs.has(&"fuel")
		if is_fuel != (item_id == &"fuel"):
			await _change_setting(WORKBENCH, "Fuel" if item_id == &"fuel" else "Mechanical component")
		await _insert(WORKBENCH, ingredient)
		await _wait_fast(func() -> bool: return _machine(WORKBENCH).input.get_total() < 2)
		await _go_home()
		await _take(WORKBENCH, item_id)


## At the Workbench, which makes components again afterwards, and puts it on.
func _make_axe() -> void:
	await _change_setting(WORKBENCH, "Scrap axe")
	await _insert(WORKBENCH, &"scrap")
	await _insert(WORKBENCH, &"wood")
	await _wait_until(func() -> bool: return _machine(WORKBENCH).output.get_total() > 0)
	await _take(WORKBENCH, &"axe_scrap")
	# Takes back what is left over.
	await _change_setting(WORKBENCH, "Mechanical component")
	_simulation.gear.wear(&"axe_scrap")


## In the smelter, which makes iron again afterwards.
func _make_steel(amount: int) -> void:
	var missing: int = amount - _simulation.player_inventory.get_count(&"steel")
	await _get_items({&"iron_ingot": 2 * missing, &"coal": missing})
	await _go_home()
	await _change_setting(SMELTER, "Steel")
	await _make(SMELTER, [&"iron_ingot", &"coal"], &"steel", amount, STORAGE)
	await _change_setting(SMELTER, "Iron ingot")


## Copper is mined by hand on the nearest patch, and all the rest is made at home.
func _make_circuits(amount: int) -> void:
	var missing: int = amount - _simulation.player_inventory.get_count(&"circuit")
	if not _is_built(ASSEMBLER):
		await _get_items(BuildingCatalog.find(&"assembler").cost)
		await _go_home()
		await _build(&"assembler", ASSEMBLER)
	var copper: int = ceili(missing * 1.5)
	await _get_items({&"iron_ingot": missing})
	await _mine(&"copper_ore", copper)
	await _go_home()
	await _change_setting(SMELTER, "Copper ingot")
	await _make(SMELTER, [&"copper_ore"], &"copper_ingot", copper, STORAGE)
	await _change_setting(SMELTER, "Iron ingot")
	await _change_setting(ASSEMBLER, "Wire")
	await _make(ASSEMBLER, [&"copper_ingot"], &"wire", missing * 3, ASSEMBLER)
	await _change_setting(ASSEMBLER, "Circuit")
	await _make(ASSEMBLER, [&"wire", &"iron_ingot"], &"circuit", amount, ASSEMBLER)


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


## In the Water Purifier, which gets its water by conveyor.
func _purify(amount: int) -> void:
	while _simulation.player_inventory.get_count(&"clean_water") < amount and _is_in_time():
		await _walk_to(BESIDE_PURIFIER)
		await _wait_fast(func() -> bool: return _machine(PURIFIER).output.get_total() >= 5)
		await _walk_to(BESIDE_PURIFIER)
		await _take(PURIFIER, &"clean_water")


## Waits at 10x speed.
func _wait_fast(condition: Callable) -> void:
	if condition.call():
		return
	await _press(KEY_T)
	await _wait_until(condition)
	await _press(KEY_T)


func _sleep_until_morning() -> void:
	await _walk_to(BESIDE_SHELTER)
	_set_key(KEY_E, true)
	await _wait_until(func() -> bool: return not _simulation.clock.is_night())
	_set_key(KEY_E, false)
	await _wait(2)


## Also fetches water from the collector.
func _go_home() -> void:
	await _walk_to(HOME)
	if _is_built(COLLECTOR) and _simulation.player_inventory.get_count(&"water") < 3 and _machine(COLLECTOR).output.get_total() > 0:
		await _take(COLLECTOR, &"water")
	await _look_after_player()


## Waits for all of the first `count` objectives.
func _wait_until_done(count: int) -> void:
	var expected: Array[StringName] = _get_first_ids(count)
	await _wait_until(func() -> bool: return expected.all(_completed.has))


func _get_first_ids(count: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for objective: ObjectiveDefinition in _simulation.progress.get_objectives().slice(0, count):
		ids.append(objective.id)
	return ids
