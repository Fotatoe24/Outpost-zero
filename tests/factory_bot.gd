class_name FactoryBot
extends PlayerBot
## Base for tests that build a whole factory in the same place. Plays from an
## empty inventory to ingots in storage, and knows how to get and research things.

const HOME := Vector2i(64, 63)
const GENERATOR := Vector2i(63, 62)
const SECOND_GENERATOR := Vector2i(63, 64)
const SMELTER := Vector2i(61, 59)
const WORKBENCH := Vector2i(65, 65)
const STORAGE := Vector2i(64, 60)
const CAMPFIRE := Vector2i(62, 62)
const COLLECTOR := Vector2i(65, 60)
const SHELTER := Vector2i(67, 64)
const BESIDE_SHELTER := Vector2i(66, 64)
## Supplies the farm and the purifier, which supply the shelter.
const SUPPLY_COLLECTOR := Vector2i(70, 62)
const PURIFIER := Vector2i(68, 62)
const BESIDE_PURIFIER := Vector2i(67, 62)
const FARM := Vector2i(66, 67)
## Beside six trees.
const WOODCUTTER := Vector2i(55, 72)
const FUEL_WORKBENCH := Vector2i(58, 72)
const FUEL_GENERATOR := Vector2i(60, 72)
const STATION := Vector2i(68, 59)
## Within reach of the station.
const BESIDE_STATION := Vector2i(67, 62)
const COAL_DRILL := Vector2i(66, 57)
const IRON_DRILLS: Array[Vector2i] = [Vector2i(58, 61), Vector2i(58, 63), Vector2i(56, 64)]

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
	_simulation.player_died.connect(func(_lost: Dictionary, _is_at_shelter: bool) -> void: _deaths += 1)


## Called when the first `count` objectives should be done.
func _check(_count: int) -> void:
	pass


## The first 14 objectives.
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
	await _gather(&"scrap", 74)
	_check(5)
	await _gather(&"wood", 65)
	await _gather(&"food", 6)
	await _go_home()
	await _build(&"generator", GENERATOR)
	await _build(&"smelter", SMELTER)
	_check(6)
	await _mine(&"coal", 24)
	await _go_home()
	await _use(GENERATOR, 0, "_insert_buttons")
	_check(7)
	# Ten wood keep the campfire going until after the night.
	await _use(CAMPFIRE, 0, "_insert_buttons")
	# 18 components, so 36 ingots, in batches that fit the smelter.
	for batch: int in [10, 10, 10, 6]:
		await _mine(&"iron_ore", batch)
		await _go_home()
		await _use(SMELTER, 0, "_insert_buttons")
		await _wait_until(func() -> bool: return _machine(SMELTER).output.get_total() == batch)
		await _use(SMELTER, 1, "_take_buttons")
		if not _completed.has(&"craft_components"):
			_check(8)
		await _use(WORKBENCH, 0, "_insert_buttons")
		await _wait_until(func() -> bool: return _machine(WORKBENCH).input.get_total() == 0)
		await _use(WORKBENCH, 1, "_take_buttons")
		_check(9)

	await _build(&"drill", IRON_DRILLS[0])
	_check(10)
	await _build(&"shelter", SHELTER)
	_check(11)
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
	_check(12)
	# The generator burned most of its coal in the meantime.
	await _mine(&"coal", 20)
	await _go_home()
	await _use(GENERATOR, 0, "_insert_buttons")
	await _drag_conveyors([Vector2i(60, 61), Vector2i(61, 61), Vector2i(61, 60)])
	await _wait_until_done(13)
	_check(13)
	await _build(&"storage", STORAGE)
	await _drag_conveyors([Vector2i(63, 60), STORAGE])
	await _wait_until_done(14)
	_check(14)


## Needs a second generator, because the drill and the smelter leave only 10 kW.
func _build_station() -> void:
	await _mine(&"coal", 20)
	await _go_home()
	await _build(&"generator", SECOND_GENERATOR)
	await _use(SECOND_GENERATOR, 0, "_insert_buttons")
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
	await _click(screen._tree._cards[id].get_global_rect().get_center())
	_expect(_simulation.research.current == technology, "%s chosen" % id)
	await _press(KEY_Y)
	while not _simulation.research.is_ready() and _is_in_time():
		# Some may have been eaten while waiting.
		var missing: Dictionary[StringName, int] = _simulation.research.get_missing_items(technology)
		await _get_items(missing)
		await _walk_to(BESIDE_STATION)
		for item_id: StringName in missing:
			await _use_item(STATION, item_id, "_insert_buttons")
	_expect(_simulation.research.is_ready(), "%s: everything delivered" % id)


func _is_built(tile: Vector2i) -> bool:
	return _simulation.buildings.get_at(tile) != null


## Until the inventory has all of them at once.
func _get_items(cost: Dictionary[StringName, int]) -> void:
	# Parts first, because they use up ingots and wood.
	var order: Array[StringName] = [&"mechanical_component", &"fuel", &"clean_water", &"food", &"wood", &"iron_ingot"]
	var is_missing := func(item_id: StringName) -> bool:
		return _simulation.player_inventory.get_count(item_id) < cost.get(item_id, 0)
	while order.any(is_missing) and _is_in_time():
		for item_id: StringName in order.filter(is_missing):
			match item_id:
				&"mechanical_component":
					await _craft(item_id, &"iron_ingot", cost[item_id])
				&"fuel":
					await _craft(item_id, &"wood", cost[item_id])
				&"clean_water":
					await _purify(cost[item_id])
				&"iron_ingot":
					await _collect_ingots(cost[item_id])
				_:
					await _gather(item_id, cost[item_id])


## From the storage. Mines ore by hand while the drills don't fill the smelter.
func _collect_ingots(amount: int) -> void:
	var inventory: Inventory = _simulation.player_inventory
	while inventory.get_count(&"iron_ingot") < amount and _is_in_time():
		await _look_after_player()
		await _go_home()
		if _machine(STORAGE).input.get_count(&"iron_ingot") > 0:
			await _use_item(STORAGE, &"iron_ingot", "_take_buttons")
		var missing: int = amount - inventory.get_count(&"iron_ingot")
		if missing > 0 and _machine(SMELTER).input.get_total() <= 5:
			await _mine(&"iron_ore", mini(missing, 10 - _machine(SMELTER).input.get_total()))
			await _go_home()
			await _use_item(SMELTER, &"iron_ore", "_insert_buttons")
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
		await _use_item(WORKBENCH, ingredient, "_insert_buttons")
		await _wait_fast(func() -> bool: return _machine(WORKBENCH).input.get_total() < 2)
		await _go_home()
		await _use_item(WORKBENCH, item_id, "_take_buttons")


## In the Water Purifier, which gets its water by conveyor.
func _purify(amount: int) -> void:
	while _simulation.player_inventory.get_count(&"clean_water") < amount and _is_in_time():
		await _walk_to(BESIDE_PURIFIER)
		await _wait_fast(func() -> bool: return _machine(PURIFIER).output.get_total() >= 5)
		await _walk_to(BESIDE_PURIFIER)
		await _use_item(PURIFIER, &"clean_water", "_take_buttons")


## Like _use, but finds the row and scrolls to it.
func _use_item(tile: Vector2i, item_id: StringName, buttons: String) -> void:
	await _click_tile(tile)
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	_expect(panel.visible, "panel of %s opens for %s" % [_machine(tile).definition.id, item_id])
	await _wait(2)
	for row: ItemRow in panel._rows:
		if row._item.id == item_id and not row.get(buttons).is_empty():
			var button: Button = row.get(buttons)[1]
			panel._scroll.ensure_control_visible(button)
			await _wait(2)
			await _click(button.get_global_rect().get_center())
			break
	await _press(KEY_ESCAPE)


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
		await _use(COLLECTOR, 0, "_take_buttons")
	await _look_after_player()


## Waits for all of the first `count` objectives.
func _wait_until_done(count: int) -> void:
	var expected: Array[StringName] = _get_first_ids(count)
	await _wait_until(func() -> bool: return expected.all(_completed.has))


func _get_first_ids(count: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all().slice(0, count):
		ids.append(objective.id)
	return ids
