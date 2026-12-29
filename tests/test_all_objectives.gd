extends PlayerBot
## Plays from an empty inventory through every objective in order, with only
## simulated keys and mouse. Run with --fixed-fps 60.

const HOME := Vector2i(64, 63)
const GENERATOR := Vector2i(63, 62)
const SECOND_GENERATOR := Vector2i(63, 64)
const SMELTER := Vector2i(61, 59)
const WORKBENCH := Vector2i(65, 65)
const STORAGE := Vector2i(64, 60)
const COAL_DRILL := Vector2i(66, 57)
const IRON_DRILLS: Array[Vector2i] = [Vector2i(58, 61), Vector2i(58, 63), Vector2i(56, 64)]

## IDs in the order they were completed.
var _completed: Array[StringName] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 2400
	await _start_game()
	_simulation.progress.completed.connect(
		func(objective: ObjectiveDefinition) -> void:
			_completed.append(objective.id)
			_report("done: %s" % objective.title)
	)
	# The panel would cover some of the tiles to click.
	await _press(KEY_O)
	await _gather(&"wood", 30)
	_check(1)
	await _build(&"workbench", WORKBENCH)
	_check(2)
	await _gather(&"stone", 60)
	await _gather(&"scrap", 52)
	_check(3)
	await _walk_to(HOME)
	await _build(&"generator", GENERATOR)
	await _build(&"smelter", SMELTER)
	_check(4)
	await _mine(&"coal", 24)
	await _walk_to(HOME)
	await _use(GENERATOR, 0, "_insert_buttons")
	_check(5)
	# 12 components, so 24 ingots, in batches that fit the smelter.
	for batch: int in [10, 10, 4]:
		await _mine(&"iron_ore", batch)
		await _walk_to(HOME)
		await _use(SMELTER, 0, "_insert_buttons")
		await _wait_until(func() -> bool: return _machine(SMELTER).output.get_total() == batch)
		await _use(SMELTER, 1, "_take_buttons")
		if _completed.size() < 7:
			_check(6)
		await _use(WORKBENCH, 0, "_insert_buttons")
		await _wait_until(func() -> bool: return _machine(WORKBENCH).input.get_total() == 0)
		await _use(WORKBENCH, 1, "_take_buttons")
		_check(7)

	await _build(&"drill", IRON_DRILLS[0])
	_check(8)
	await _drag_conveyors([Vector2i(60, 61), Vector2i(61, 61), Vector2i(61, 60)])
	await _wait_until_done(9)
	_check(9)
	await _build(&"storage", STORAGE)
	await _drag_conveyors([Vector2i(63, 60), STORAGE])
	await _wait_until_done(10)
	_check(10)
	await _build(&"drill", COAL_DRILL)
	await _drag_conveyors([Vector2i(66, 59), Vector2i(66, 62), GENERATOR])
	await _wait_until_done(11)
	_check(11)
	await _build(&"generator", SECOND_GENERATOR)
	await _use(SECOND_GENERATOR, 0, "_insert_buttons")
	await _build(&"drill", IRON_DRILLS[1])
	await _build(&"drill", IRON_DRILLS[2])
	await _drag_conveyors([Vector2i(57, 66), Vector2i(57, 67), Vector2i(61, 67), Vector2i(61, 61)])
	await _drag_conveyors([Vector2i(60, 63), Vector2i(61, 63)])
	await _wait_until_done(12)
	_check(12)

	var expected: Array[StringName] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		expected.append(objective.id)
	_expect(_completed == expected, "all objectives completed, in order")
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


func _wait_until_done(count: int) -> void:
	await _wait_until(func() -> bool: return _completed.size() >= count)


func _check(count: int) -> void:
	_expect(_completed.size() == count, "%d done, not more: %s" % [count, _completed.size()])
