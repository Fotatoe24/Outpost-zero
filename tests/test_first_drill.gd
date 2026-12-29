extends PlayerBot
## Plays a new game from an empty inventory to a working first drill, using only
## simulated keys and mouse. Run with --fixed-fps 60 to go faster than real time.

const GENERATOR := Vector2i(62, 66)
const SMELTER := Vector2i(64, 66)
const WORKBENCH := Vector2i(67, 66)
const DRILL := Vector2i(57, 62)


func _initialize() -> void:
	_run()


func _run() -> void:
	await _start_game()
	_expect(_simulation.player_inventory.get_total() == 0, "starts with nothing")
	await _build(&"workbench", WORKBENCH)
	_expect(_simulation.buildings.get_all().is_empty(), "can't build without items")

	await _gather(&"wood", 20)
	await _gather(&"stone", 35)
	await _gather(&"scrap", 15)
	_report("gathered 20 wood, 35 stone and 15 scrap")
	await _mine(&"coal", 3)
	await _mine(&"iron_ore", 6)
	_report("mined 3 coal and 6 iron ore")

	await _walk_to(Vector2i(65, 65))
	var paid: Dictionary = {&"wood": 20, &"stone": 30, &"scrap": 15}
	var before: Dictionary = {}
	for item_id: StringName in paid:
		before[item_id] = _simulation.player_inventory.get_count(item_id)
	await _build(&"generator", GENERATOR)
	await _build(&"smelter", SMELTER)
	await _build(&"workbench", WORKBENCH)
	_expect(_simulation.buildings.get_all().size() == 3, "generator, smelter and workbench built")
	var left: Inventory = _simulation.player_inventory
	for item_id: StringName in paid:
		_expect(left.get_count(item_id) == before[item_id] - paid[item_id], "%d %s paid" % [paid[item_id], item_id])
	await _use(GENERATOR, 0, "_insert_buttons")
	await _use(SMELTER, 0, "_insert_buttons")
	await _wait_until(func() -> bool: return _machine(SMELTER).output.get_total() == 6)
	_report("smelted 6 ingots")
	await _use(SMELTER, 1, "_take_buttons")
	await _use(WORKBENCH, 0, "_insert_buttons")
	await _wait_until(func() -> bool: return _machine(WORKBENCH).output.get_total() == 3)
	await _use(WORKBENCH, 1, "_take_buttons")
	_report("made 3 mechanical components")
	var stone: int = left.get_count(&"stone")
	await _build(&"drill", DRILL)
	_expect(_simulation.buildings.get_at(DRILL) != null, "drill built")
	_expect(left.get_count(&"mechanical_component") == 0 and left.get_count(&"stone") == stone - 5, "drill paid")
	await _wait_until(func() -> bool: return _machine(DRILL).output.get_count(&"iron_ore") == 1)
	_expect(_machine(DRILL).output.get_count(&"iron_ore") == 1, "drill mined iron ore")
	_report("first ore from the drill")
	print("%d failures" % _failures)
	quit(_failures)
