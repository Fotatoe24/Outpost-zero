extends FactoryBot
## Plays from an empty inventory until every technology is researched, with only
## simulated keys and mouse, and reports how much game time that takes. Buys one
## of each upgrade on the way. Run with --fixed-fps 60.

const THIRD_GENERATOR := Vector2i(62, 64)
var GENERATORS: Array[Vector2i] = [GENERATOR, SECOND_GENERATOR, THIRD_GENERATOR]

var _is_busy_surviving: bool = false


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 20000
	await _start_game()
	_start_counting()
	await _play_opening()
	await _build_station()
	await _research(&"hand_tools")
	await _build_more_drills()
	await _gather(&"stone", 10)
	await _gather(&"scrap", 10)
	await _go_home()
	await _build(&"generator", THIRD_GENERATOR)
	await _research(&"water_treatment")
	await _research(&"agriculture")
	await _research(&"workshop_automation")
	await _research(&"improved_smelting")
	await _build_water_supply()
	await _research(&"improved_drills")
	await _buy_upgrade(SMELTER, HOME)
	await _research(&"forestry")
	await _buy_upgrade(IRON_DRILLS[0], Vector2i(60, 65))
	await _research(&"field_gear")
	await _research(&"efficient_generators")
	await _research(&"better_farming")
	for id: StringName in [&"power_poles", &"splitters", &"warehousing", &"solar", &"batteries", &"electronics"]:
		await _research(id)
	await _research(&"metallurgy")
	await _research(&"autonomous_industry")
	for id: StringName in [&"fast_logistics", &"advanced_power", &"defense", &"lighting", &"repair", &"shock_defense", &"signaling"]:
		await _research(id)
	await _wait_fast(func() -> bool: return _simulation.research.current == null)
	await _buy_upgrade(GENERATOR, HOME)
	var left: Array[StringName] = []
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if not _simulation.research.is_done(technology):
			left.append(technology.id)
	_expect(left.is_empty(), "every technology researched %s" % [left if not left.is_empty() else ""])
	_expect(_completed.has(&"research_everything"), "Autonomous Industry completes its objective")
	_expect(_deaths == 0, "without dying")
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		_expect(_simulation.get_building_lock(definition) == null, "%s: unlocked" % definition.id)
	_report("full tree finished")
	print("%d failures" % _failures)
	quit(_failures)


func _build_water_supply() -> void:
	await _get_items({&"mechanical_component": 1})
	await _gather(&"wood", 10)
	await _gather(&"stone", 10)
	await _gather(&"scrap", 15)
	await _walk_to(BESIDE_PURIFIER)
	await _build(&"water_purifier", PURIFIER)
	await _build(&"water_collector", SUPPLY_COLLECTOR)
	await _drag_conveyors([SUPPLY_COLLECTOR + Vector2i.LEFT, PURIFIER])


func _buy_upgrade(tile: Vector2i, from: Vector2i) -> void:
	await _get_items(_machine(tile).building.get_next_upgrade().cost)
	await _walk_to(from)
	await _change_setting(tile, "Upgrade")
	_expect(_machine(tile).building.get_next_upgrade() == null, "%s upgraded" % _machine(tile).definition.id)


## Also gathers food, sleeps at night, and keeps the generators running that get no coal by
## conveyor.
func _look_after_player() -> void:
	await super()
	if _is_busy_surviving or not _is_built(SHELTER):
		return
	_is_busy_surviving = true
	var is_fast: bool = (_main.get_node("SimulationRunner") as SimulationRunner).speed != SimulationRunner.NORMAL_SPEED
	var is_low: bool = GENERATORS.any(func(tile: Vector2i) -> bool:
		return _is_built(tile) and _machine(tile).input.get_total() < 4)
	var is_hungry: bool = _simulation.survival.get_value(Survival.Need.FOOD) < 50.0
	is_hungry = is_hungry and _simulation.player_inventory.get_count(&"food") == 0
	if _simulation.clock.is_night() or is_low or is_hungry:
		var start: Vector2i = Grid.screen_to_tile(_player.global_position)
		if is_fast:
			await _press(KEY_T)
		if _simulation.clock.is_night():
			await _sleep_until_morning()
		if is_hungry:
			await _gather(&"food", 8)
			await super()
		if is_low:
			await _mine(&"coal", 40)
			await _go_home()
			for tile: Vector2i in GENERATORS:
				if _is_built(tile):
					await _insert(tile, &"coal")
		# Whoever called this may go on to use something here.
		await _walk_to(start)
		if is_fast:
			await _press(KEY_T)
	_is_busy_surviving = false
