extends PlayerBot
## Plays from an empty inventory through every objective in order, with only
## simulated keys and mouse. Run with --fixed-fps 60.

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
const FARM := Vector2i(66, 67)
## Beside six trees.
const WOODCUTTER := Vector2i(55, 72)
const FUEL_WORKBENCH := Vector2i(58, 72)
const FUEL_GENERATOR := Vector2i(60, 72)
const COAL_DRILL := Vector2i(66, 57)
const IRON_DRILLS: Array[Vector2i] = [Vector2i(58, 61), Vector2i(58, 63), Vector2i(56, 64)]

## The first night comes when it comes, and ore that piled up during it can be
## enough for six ingots per minute. Water is also purified before a crop is ripe.
## So these may be done early.
const MAYBE_EARLY: Array[StringName] = [&"survive_night", &"ingots_per_minute", &"convey_clean_water"]

## IDs in the order they were completed.
var _completed: Array[StringName] = []
var _deaths: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 4000
	await _start_game()
	_simulation.progress.completed.connect(
		func(objective: ObjectiveDefinition) -> void:
			_completed.append(objective.id)
			_report("done: %s" % objective.title)
	)
	_simulation.player_died.connect(func(_lost: Dictionary, _is_at_shelter: bool) -> void: _deaths += 1)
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
	await _gather(&"stone", 80)
	await _gather(&"scrap", 64)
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
	await _build(&"drill", COAL_DRILL)
	await _drag_conveyors([Vector2i(66, 59), Vector2i(66, 62), GENERATOR])
	await _wait_until_done(15)
	_check(15)
	await _go_home()
	await _build(&"generator", SECOND_GENERATOR)
	await _use(SECOND_GENERATOR, 0, "_insert_buttons")
	await _build(&"drill", IRON_DRILLS[1])
	await _build(&"drill", IRON_DRILLS[2])
	await _drag_conveyors([Vector2i(57, 66), Vector2i(57, 67), Vector2i(61, 67), Vector2i(61, 61)])
	await _drag_conveyors([Vector2i(60, 63), Vector2i(61, 63)])
	await _wait_until_done(16)
	_check(16)
	await _gather(&"wood", 65)
	await _gather(&"stone", 40)
	await _gather(&"scrap", 40)
	# From here the build bar doesn't cover the farm.
	await _walk_to(Vector2i(65, 69))
	await _build(&"farm", FARM)
	_check(17)
	await _build(&"water_purifier", PURIFIER)
	_check(18)
	await _build(&"water_collector", SUPPLY_COLLECTOR)
	await _drag_conveyors([SUPPLY_COLLECTOR + Vector2i.LEFT, PURIFIER])
	await _drag_conveyors([PURIFIER + Vector2i.DOWN, SHELTER + Vector2i.RIGHT])
	await _drag_conveyors([SUPPLY_COLLECTOR + Vector2i.DOWN, Vector2i(70, 67), Vector2i(67, 67)])
	await _drag_conveyors([Vector2i(67, 66), Vector2i(67, 65)])
	await _walk_to(BESIDE_SHELTER)
	_eats_by_hand = false
	await _press(KEY_T)
	await _wait_until_done(19)
	await _wait_until_done(20)
	await _press(KEY_T)
	_check(20)
	_eats_by_hand = true
	await _gather(&"wood", 20)
	await _gather(&"stone", 20)
	await _gather(&"scrap", 40)
	if _simulation.player_inventory.get_count(&"coal") < 3:
		await _mine(&"coal", 3)
	await _walk_to(FUEL_WORKBENCH + Vector2i(0, 2))
	await _build(&"woodcutter", WOODCUTTER)
	_check(21)
	# It shares the base's power, which is short, and would be served last.
	await _change_setting(WOODCUTTER, "High")
	await _build(&"workbench", FUEL_WORKBENCH)
	await _change_setting(FUEL_WORKBENCH, "Upgrade")
	_check(22)
	await _change_setting(FUEL_WORKBENCH, "Fuel")
	await _build(&"generator", FUEL_GENERATOR)
	await _drag_conveyors([Vector2i(57, 72), FUEL_WORKBENCH])
	await _drag_conveyors([Vector2i(59, 72), FUEL_GENERATOR])
	# To get it going. The coal is burned first.
	for index: int in 3:
		await _use(FUEL_GENERATOR, 0, "_insert_buttons", 0)
	await _wait_until_done(23)
	_check(23)
	await _walk_to(BESIDE_SHELTER)
	_eats_by_hand = false
	await _press(KEY_T)
	await _wait_until_done(24)
	await _press(KEY_T)
	_check(24)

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


## Also fetches water from the collector.
func _go_home() -> void:
	await _walk_to(HOME)
	if _simulation.player_inventory.get_count(&"water") < 3 and _machine(COLLECTOR).output.get_total() > 0:
		await _use(COLLECTOR, 0, "_take_buttons")
	await _look_after_player()


## Waits for all of the first `count` objectives.
func _wait_until_done(count: int) -> void:
	var expected: Array[StringName] = _get_first_ids(count)
	await _wait_until(func() -> bool: return expected.all(_completed.has))


func _check(count: int) -> void:
	var expected: Array[StringName] = _get_first_ids(count)
	for id: StringName in MAYBE_EARLY:
		if _completed.has(id) and not expected.has(id):
			expected.append(id)
	var is_same: bool = _completed.size() == expected.size() and expected.all(_completed.has)
	_expect(is_same, "first %d done, and no others: %s" % [count, _completed.size()])


func _get_first_ids(count: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all().slice(0, count):
		ids.append(objective.id)
	return ids
