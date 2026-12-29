extends SceneTree
## Checks day and night, needs, warmth, sleep, death, the new buildings and saves
## in the simulation, and how long a careless player has.

const SAVE_PATH := "user://test_survival.json"
const NIGHTFALL := 4200
const MORNING := 6000

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_clock()
	_test_need_rates()
	_test_warmth()
	_test_health()
	_test_eating_and_drinking()
	_test_new_buildings()
	_test_sleep()
	_test_death()
	_test_surviving_nights()
	_test_careless_player()
	_test_saves()
	print("%d failures" % _failures)
	quit(_failures)


func _test_clock() -> void:
	var simulation := _create()
	var clock: DayClock = simulation.clock
	_expect(clock.get_day() == 1 and clock.get_time_text() == "06:00" and not clock.is_night(), "starts on day 1 at 06:00")
	_expect(clock.get_darkness() == 0.0, "in full light")
	var notices: Array[int] = []
	simulation.night_noticed.connect(func() -> void: notices.append(clock.ticks))
	var largest_step: float = 0.0
	var before: float = 0.0
	var night_ticks: int = 0
	for index: int in MORNING * 3:
		simulation.survival.set_all(100)
		simulation.tick()
		night_ticks += int(clock.is_night())
		largest_step = maxf(largest_step, absf(clock.get_darkness() - before))
		before = clock.get_darkness()
		if clock.ticks == NIGHTFALL - 1:
			_expect(not clock.is_night(), "still day after 6:59.9")
		if clock.ticks == NIGHTFALL:
			_expect(clock.is_night() and clock.get_darkness() == 1.0 and clock.get_time_text() == "22:48", "night after 7 minutes")
		if clock.ticks == MORNING:
			_expect(clock.get_day() == 2 and clock.get_time_text() == "06:00" and clock.get_darkness() == 0.0, "day 2 after 10")
	_expect(night_ticks == 3 * 1800, "3 minutes of night each day")
	_expect(largest_step < 0.01, "light changes smoothly (%.4f per tick)" % largest_step)
	_expect(notices == [NIGHTFALL - 600], "one notice, a minute before the first night: %s" % [notices])


func _test_need_rates() -> void:
	var simulation := _create()
	_run_ticks(simulation, 3000)
	_expect(is_equal_approx(_value(simulation, Survival.Need.FOOD), 100.0 - 100.0 / 3.0), "food: a third in 5 minutes")
	_expect(is_equal_approx(_value(simulation, Survival.Need.WATER), 50.0), "water: half in 5 minutes")
	_expect(_value(simulation, Survival.Need.WARMTH) == 100.0, "warmth: nothing by day")
	_run_ticks(simulation, 2999)
	_expect(_value(simulation, Survival.Need.WATER) > 0.0, "water: some left just before 10 minutes")
	_run_ticks(simulation, 1)
	_expect(_value(simulation, Survival.Need.WATER) == 0.0, "water: none after 10")


func _test_warmth() -> void:
	var simulation := _create()
	simulation.clock.ticks = NIGHTFALL
	_run_ticks(simulation, 600)
	_expect(is_equal_approx(_value(simulation, Survival.Need.WARMTH), 50.0), "warmth: half in a minute of night")
	_run_ticks(simulation, 600)
	_expect(_value(simulation, Survival.Need.WARMTH) == 0.0, "warmth: none after 2 minutes")
	for id: StringName in [&"campfire", &"shelter"]:
		for distance: float in [5.0, 5.1]:
			simulation = _create()
			simulation.clock.ticks = NIGHTFALL
			var building: PlacedBuilding = _place(simulation, id, Vector2i(64, 64))
			simulation.player_position = Vector2(building.get_footprint().end.x + distance, 64.5)
			if id == &"campfire":
				_run_ticks(simulation, 10)
				_expect(_value(simulation, Survival.Need.WARMTH) < 100.0, "campfire: no warmth without wood")
				simulation.machines[building.id].input.add(&"wood", 5)
			simulation.survival.set_all(50)
			_run_ticks(simulation, 300)
			var is_warm: bool = _value(simulation, Survival.Need.WARMTH) > 50.0
			_expect(is_warm == (distance <= 5.0), "%s: %s at %.1f tiles" % [id, "warm" if is_warm else "cold", distance])
	simulation = _create()
	simulation.survival.set_all(40)
	_run_ticks(simulation, 100)
	_expect(_value(simulation, Survival.Need.WARMTH) > 40.0, "warmth recovers by day")


func _test_health() -> void:
	var simulation := _create()
	simulation.survival.change(Survival.Need.WATER, -100.0)
	_run_ticks(simulation, 600)
	_expect(is_equal_approx(_value(simulation, Survival.Need.HEALTH), 50.0), "health: half in a minute at 0 water")
	simulation.survival.change(Survival.Need.FOOD, -100.0)
	_run_ticks(simulation, 300)
	_expect(is_equal_approx(_value(simulation, Survival.Need.HEALTH), 25.0), "health: no faster with two needs at 0")
	simulation.survival.set_all(50)
	_run_ticks(simulation, 300)
	_expect(is_equal_approx(_value(simulation, Survival.Need.HEALTH), 60.0), "health: recovers 10 in 30 s")
	simulation.survival.set_all(30)
	_run_ticks(simulation, 100)
	_expect(_value(simulation, Survival.Need.HEALTH) == 30.0, "health: not with needs at 30 or less")


func _test_eating_and_drinking() -> void:
	var simulation := _create()
	simulation.player_inventory.add(&"food", 2)
	simulation.player_inventory.add(&"water", 3)
	_expect(not simulation.can_consume(Survival.Need.FOOD), "refused when full")
	simulation.survival.set_all(50)
	simulation.consume(Survival.Need.FOOD)
	_expect(_value(simulation, Survival.Need.FOOD) == 75.0 and _value(simulation, Survival.Need.HEALTH) == 50.0, "food gives 25")
	simulation.consume(Survival.Need.WATER)
	_expect(_value(simulation, Survival.Need.WATER) == 75.0 and _value(simulation, Survival.Need.HEALTH) == 45.0, "water gives 25, costs 5 health")
	simulation.survival.change(Survival.Need.HEALTH, -42.0)
	simulation.consume(Survival.Need.WATER)
	_expect(_value(simulation, Survival.Need.HEALTH) == 1.0, "but never the last point")
	_expect(simulation.player_inventory.get_count(&"food") == 1 and simulation.player_inventory.get_count(&"water") == 1, "one item each time")
	simulation.player_inventory.remove(&"water", 1)
	_expect(simulation.consume(Survival.Need.WATER) == null, "nothing to drink")


func _test_new_buildings() -> void:
	var simulation := _create()
	var campfire: MachineState = simulation.machines[_place(simulation, &"campfire", Vector2i(66, 66)).id]
	_run_ticks(simulation, 100)
	_expect(campfire.status == MachineState.Status.IDLE, "campfire: off without wood")
	campfire.input.add(&"wood", 2)
	_run_ticks(simulation, 600)
	_expect(campfire.input.get_total() == 1, "campfire: 1 wood per minute")
	_run_ticks(simulation, 600)
	_run_ticks(simulation, 1)
	_expect(campfire.input.get_total() == 0 and campfire.status == MachineState.Status.IDLE, "campfire: off after 2")
	_expect(not campfire.accepts(&"wood"), "campfire: belts don't load it")

	simulation = _create()
	var collector: MachineState = simulation.machines[_place(simulation, &"water_collector", Vector2i(63, 66)).id]
	_run_ticks(simulation, 199)
	_expect(collector.output.get_total() == 0, "water collector: nothing after 19.9 s")
	_run_ticks(simulation, 1)
	_expect(collector.output.get_count(&"water") == 1, "water collector: 1 after 20 s, without power")
	_run_ticks(simulation, 3000)
	_expect(collector.output.get_total() == 10, "water collector: holds 10")
	_expect(Diagnostics.get_stopped_machines(simulation).is_empty(), "water collector: full isn't a problem")
	_place(simulation, &"conveyor", Vector2i(64, 66))
	var storage: MachineState = simulation.machines[_place(simulation, &"storage", Vector2i(65, 66)).id]
	_run_ticks(simulation, 300)
	_expect(storage.input.get_count(&"water") >= 10, "water collector: conveyors take it away")


func _test_sleep() -> void:
	var simulation := _create()
	var shelter: PlacedBuilding = _place(simulation, &"shelter", Vector2i(66, 63))
	var generator: MachineState = simulation.machines[_place(simulation, &"generator", Vector2i(63, 59)).id]
	generator.input.add(&"coal", 20)
	var drill: MachineState = simulation.machines[_place(simulation, &"drill", Vector2i(57, 61)).id]
	simulation.player_position = Vector2(65.5, 64.0)
	simulation.is_gathering = true
	_run_ticks(simulation, 10)
	_expect(not simulation.is_sleeping, "no sleeping by day")
	simulation.is_gathering = false
	simulation.clock.ticks = NIGHTFALL
	_run_ticks(simulation, 1)
	_expect(not simulation.is_sleeping and simulation.can_sleep(), "at night only while E is held")
	simulation.is_gathering = true
	simulation.is_walking = true
	_run_ticks(simulation, 1)
	_expect(not simulation.is_sleeping, "nor while walking")
	simulation.is_walking = false
	simulation.player_position.x = 64.9
	_run_ticks(simulation, 1)
	_expect(not simulation.is_sleeping, "nor more than a tile away")
	simulation.player_position.x = 65.5
	simulation.survival.set_all(80)
	drill.output.move_all_to(Inventory.new())
	_run_ticks(simulation, 900)
	_expect(simulation.is_sleeping, "sleeps beside the shelter")
	_expect(is_equal_approx(_value(simulation, Survival.Need.WATER), 72.5), "needs drop at half rate")
	_expect(_value(simulation, Survival.Need.WARMTH) == 100.0, "and it is warm")
	_expect(drill.output.get_count(&"iron_ore") == 3, "the factory keeps working")
	_run_ticks(simulation, 900)
	_expect(not simulation.clock.is_night() and not simulation.is_sleeping, "wakes up in the morning")
	var runner := SimulationRunner.new()
	var speeds: Array[int] = [runner.get_current_speed()]
	runner.simulation.is_sleeping = true
	speeds.append(runner.get_current_speed())
	runner.speed = SimulationRunner.FAST_SPEED
	speeds.append(runner.get_current_speed())
	_expect(speeds == [1, 10, 10], "time runs at 10x, also with fast speed on")
	runner.free()

	simulation.clock.ticks = NIGHTFALL
	simulation.survival.change(Survival.Need.FOOD, -100.0)
	_run_ticks(simulation, 1)
	_expect(not simulation.is_sleeping, "no sleeping while losing health")
	simulation.remove_building(shelter.id)
	_expect(not simulation.can_sleep(), "nor without a shelter")

	# Still holding E in the morning must not start gathering.
	simulation = _create()
	var bush: GatherableData.Gatherable = null
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		if gatherable.definition.id == &"berry_bush" and simulation.can_place(BuildingCatalog.find(&"shelter"), gatherable.tile + Vector2i(2, 0)):
			bush = gatherable
			break
	_place(simulation, &"shelter", bush.tile + Vector2i(2, 0))
	simulation.player_position = Vector2(bush.tile) + Vector2(1.5, 0.5)
	simulation.clock.ticks = MORNING - 10
	simulation.is_gathering = true
	_run_ticks(simulation, 100)
	_expect(simulation.player_inventory.get_total() == 0, "E does nothing after waking up")
	simulation.is_gathering = false
	_run_ticks(simulation, 1)
	simulation.is_gathering = true
	_run_ticks(simulation, 20)
	_expect(simulation.player_inventory.get_count(&"food") == 3, "until it is pressed again")


func _test_death() -> void:
	for has_shelter: bool in [false, true]:
		var simulation := _create()
		if has_shelter:
			_place(simulation, &"shelter", Vector2i(80, 80))
			_place(simulation, &"shelter", Vector2i(70, 66))
		else:
			# Something solid on the start tile.
			_place(simulation, &"storage", WorldData.START_TILE)
		_place(simulation, &"campfire", Vector2i(60, 66))
		simulation.player_position = Vector2(20.5, 20.5)
		for item: Array in [[&"wood", 24], [&"stone", 5], [&"scrap", 4], [&"mechanical_component", 1]]:
			simulation.player_inventory.add(item[0], item[1])
		var deaths: Array = []
		simulation.player_died.connect(func(lost: Dictionary, is_at_shelter: bool) -> void: deaths.append([lost, is_at_shelter]))
		var before: Dictionary = simulation.buildings.to_dictionary()
		simulation.survival.change(Survival.Need.WATER, -100.0)
		_run_ticks(simulation, 1199)
		_expect(deaths.is_empty(), "alive just before 2 minutes at 0")
		_run_ticks(simulation, 1)
		_expect(deaths.size() == 1 and deaths[0][1] == has_shelter, "dies after 2 minutes")
		var expected: Dictionary = {"wood": 20, "stone": 4, "scrap": 4, "mechanical_component": 1}
		_expect(simulation.player_inventory.to_dictionary().recursive_equal(expected, 1), "loses 20% of each item, rounded down")
		_expect(deaths[0][0] == {&"wood": 4, &"stone": 1}, "and is told so")
		var is_reset: bool = true
		for need: Survival.Need in Survival.NAMES:
			is_reset = is_reset and _value(simulation, need) == 50.0
		_expect(is_reset, "all needs at 50")
		_expect(simulation.buildings.to_dictionary() == before, "buildings are unharmed")
		var tile := Vector2i(simulation.player_position.floor())
		_expect(not simulation.is_solid(tile), "wakes up on a free tile")
		var place := Rect2i(70, 66, 2, 2) if has_shelter else Rect2i(WorldData.START_TILE, Vector2i.ONE)
		_expect(Grid.get_distance(simulation.player_position, place) <= 1.0, "beside the %s" % ("newest shelter" if has_shelter else "start"))
		_run_ticks(simulation, 100)
		_expect(deaths.size() == 1, "and goes on living")


func _test_surviving_nights() -> void:
	var simulation := _create()
	simulation.clock.ticks = NIGHTFALL - 5
	_run_ticks(simulation, 1000)
	simulation.survival.set_all(0)
	_run_ticks(simulation, 1)
	_run_ticks(simulation, 900)
	_expect(not _has_survived(simulation), "dying at night doesn't count as surviving it")
	simulation.clock.ticks = MORNING + NIGHTFALL - 5
	simulation.survival.set_all(100)
	_run_ticks(simulation, 1804)
	_expect(not _has_survived(simulation), "nor does a night that isn't over")
	_run_ticks(simulation, 1)
	_expect(_has_survived(simulation), "the next one does")


## Walks around and works, but never eats, drinks or keeps warm.
func _test_careless_player() -> void:
	var simulation := _create()
	var deaths: Array[int] = []
	simulation.player_died.connect(func(_lost: Dictionary, _is_at_shelter: bool) -> void: deaths.append(simulation.clock.ticks))
	var first_warning: Dictionary[int, int] = {}
	var first_harm: int = -1
	while deaths.is_empty() and simulation.clock.ticks < 20000:
		simulation.tick()
		var warning: int = simulation.survival.get_warning()
		if warning >= 0 and not first_warning.has(warning):
			first_warning[warning] = simulation.clock.ticks
		if first_harm < 0 and _value(simulation, Survival.Need.HEALTH) < 100.0:
			first_harm = simulation.clock.ticks
	var first: int = first_warning.values().min()
	print("      first warnings %s, first harm %.0f s, death %.0f s" % [first_warning, first_harm / 10.0, deaths[0] / 10.0])
	_expect(first_harm - first >= 600, "a minute or more between the first warning and any harm")
	_expect(deaths[0] - first >= 1800, "3 minutes or more between the first warning and death")
	_expect(first_warning.has(Survival.Need.WATER) and first_warning.has(Survival.Need.WARMTH), "warned about water and cold")


func _test_saves() -> void:
	var simulation := _create()
	simulation.survival.set_all(90)
	simulation.clock.ticks = NIGHTFALL - 3
	_place(simulation, &"campfire", Vector2i(66, 66))
	simulation.machines[1].input.add(&"wood", 5)
	simulation.player_position = Vector2(20.5, 20.5)
	_run_ticks(simulation, 777)
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	loaded.player_position = simulation.player_position
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "same after loading")
	_run_ticks(simulation, 1500)
	_run_ticks(loaded, 1500)
	_expect(_to_text(loaded) == _to_text(simulation), "and continues exactly the same")
	_expect(_has_survived(loaded), "including the night that was going on")

	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"no clock": func(contents: Dictionary) -> void: contents.erase("clock"),
		"negative clock": func(contents: Dictionary) -> void: contents["clock"] = -1.0,
		"no needs": func(contents: Dictionary) -> void: contents.erase("survival"),
		"a missing need": func(contents: Dictionary) -> void: contents["survival"].erase("water"),
		"too much food": func(contents: Dictionary) -> void: contents["survival"]["food"] = 1e12,
		"text as warmth": func(contents: Dictionary) -> void: contents["survival"]["warmth"] = "warm",
		"a dead player": func(contents: Dictionary) -> void: contents["survival"]["health"] = 0.0,
		"night of wrong type": func(contents: Dictionary) -> void: contents["surviving_night"] = 1.0,
	}
	var before: String = _to_text(loaded)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(contents))
		file.close()
		var is_rejected: bool = SaveManager.load_game(loaded, SAVE_PATH) == ERR_FILE_CORRUPT
		_expect(is_rejected and _to_text(loaded) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(SAVE_PATH)
	for version: int in [4, 5, 6]:
		_run_ticks(loaded, 10)
		_expect(SaveManager.load_game(loaded, "res://tests/data/save_v%d.json" % version) == OK, "version %d loads" % version)
		_expect(loaded.clock.get_day() == 1 and loaded.clock.get_time_text() == "06:00", "version %d: day 1 in the morning" % version)
		var is_full: bool = true
		for need: Survival.Need in Survival.NAMES:
			is_full = is_full and _value(loaded, need) == 100.0
		_expect(is_full, "version %d: full needs" % version)
		var bushes: int = 0
		for gatherable: GatherableData.Gatherable in loaded.gatherables.get_all():
			bushes += int(gatherable.definition.id == &"berry_bush" and not gatherable.is_empty())
		_expect(bushes > 100, "version %d: has %d berry bushes" % [version, bushes])


func _create() -> Simulation:
	var simulation := Simulation.new(_world_data)
	simulation.free_building = true
	return simulation


func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> PlacedBuilding:
	var building: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(id), tile, 0, true)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
	return building


func _value(simulation: Simulation, need: Survival.Need) -> float:
	return simulation.survival.get_value(need)


func _has_survived(simulation: Simulation) -> bool:
	return simulation.progress._counts.has(ObjectiveProgress.SURVIVED_NIGHT)


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
