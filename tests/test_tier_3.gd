extends SceneTree
## Checks what tier 3 unlocks: splitters, which must never lose or duplicate an
## item, power poles, solar panels, batteries, the Warehouse, faster machines, and
## saves.

const SAVE_PATH := "user://test_tier_3.json"
const RIGHT := 0
const DOWN := 1
const LEFT := 2
const UP := 3
## A splitter here has room on all sides.
const CENTER := Vector2i(65, 65)

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_even_sharing()
	_test_blocked_exits()
	_test_inputs_take_turns()
	_test_no_exit()
	_test_random_networks()
	_test_poles()
	_test_solar()
	_test_batteries()
	_test_warehouse()
	_test_speed()
	_test_last_technology()
	_test_saves()
	_test_old_save()
	print("%d failures" % _failures)
	quit(_failures)


func _test_even_sharing() -> void:
	for exits: int in [1, 2, 3]:
		var simulation := _create()
		var ends: Array[MachineState] = _build_star(simulation, exits)
		var feed: BeltState = _get_belt(simulation, CENTER + Vector2i.LEFT * 2)
		var sent: Dictionary[StringName, int] = {}
		for index: int in 1200:
			_feed(feed, [&"iron_ore", &"coal", &"wood"][index % 3], sent)
			simulation.tick()
			if _count_all(simulation) != sent:
				_expect(false, "%d exits: items are wrong at tick %d" % [exits, index])
				break
		var counts: Array[int] = []
		for end: MachineState in ends:
			counts.append(end.input.get_total())
		_expect(counts.max() - counts.min() <= 1 and counts.min() > 30, "%d exits: shared evenly %s" % [exits, counts])
		# One belt carries 2 items per second.
		var total: int = counts.reduce(func(sum: int, count: int) -> int: return sum + count)
		_expect(total >= 210, "%d exits: as fast as the belt, %d items in 2 minutes" % [exits, total])


func _test_blocked_exits() -> void:
	var simulation := _create()
	var ends: Array[MachineState] = _build_star(simulation, 3)
	ends[0].input.add(&"stone", ends[0].definition.storage_capacity)
	var feed: BeltState = _get_belt(simulation, CENTER + Vector2i.LEFT * 2)
	var sent: Dictionary[StringName, int] = {&"stone": ends[0].input.get_total()}
	for index: int in 900:
		_feed(feed, &"iron_ore", sent)
		simulation.tick()
	var counts: Array[int] = [ends[1].input.get_total(), ends[2].input.get_total()]
	_expect(absi(counts[0] - counts[1]) <= 1 and counts[0] + counts[1] >= 150, "a full exit is skipped, the others go on: %s" % [counts])
	ends[0].input.clear()
	sent[&"stone"] = 0
	sent.erase(&"stone")
	var before: Array[int] = [ends[1].input.get_total(), ends[2].input.get_total()]
	for index: int in 600:
		_feed(feed, &"iron_ore", sent)
		simulation.tick()
	var after: Array[int] = [ends[0].input.get_total(), ends[1].input.get_total() - before[0], ends[2].input.get_total() - before[1]]
	_expect(after[0] >= 35 and after.max() - after.min() <= 4, "and used again once it is free: %s" % [after])
	_expect(_count_all(simulation) == sent, "nothing lost")

	# An exit that only takes some of the items blocks with one it doesn't take.
	simulation = _create()
	_place(simulation, &"splitter", CENTER)
	_place_belt(simulation, CENTER + Vector2i.LEFT, RIGHT)
	_place_belt(simulation, CENTER + Vector2i.RIGHT, RIGHT)
	_place_belt(simulation, CENTER + Vector2i.DOWN, DOWN)
	var smelter: MachineState = _place(simulation, &"smelter", CENTER + Vector2i(2, 0))
	var storage: MachineState = _place(simulation, &"storage", CENTER + Vector2i(0, 2))
	sent = {}
	feed = _get_belt(simulation, CENTER + Vector2i.LEFT)
	for index: int in 600:
		_feed(feed, &"wood", sent)
		simulation.tick()
	_expect(smelter.input.get_total() == 0 and storage.input.get_total() >= 80 and _count_all(simulation) == sent, "a machine that refuses the item doesn't stop the rest: %d" % storage.input.get_total())


func _test_inputs_take_turns() -> void:
	var simulation := _create()
	_place(simulation, &"splitter", CENTER)
	var items: Array[StringName] = [&"iron_ore", &"coal", &"wood"]
	var feeds: Array[BeltState] = []
	for direction: int in [RIGHT, DOWN, UP]:
		var tile: Vector2i = CENTER - Grid.DIRECTIONS[direction]
		_place_belt(simulation, tile, direction)
		feeds.append(_get_belt(simulation, tile))
	_place_belt(simulation, CENTER + Vector2i.RIGHT, RIGHT)
	var storage: MachineState = _place(simulation, &"storage", CENTER + Vector2i(2, 0))
	var sent: Dictionary[StringName, int] = {}
	for index: int in 700:
		for number: int in 3:
			_feed(feeds[number], items[number], sent)
		simulation.tick()
	var counts: Array[int] = []
	for item_id: StringName in items:
		counts.append(storage.input.get_count(item_id))
	_expect(counts.max() - counts.min() <= 1 and counts.min() >= 30, "three belts in, one out: taken in turns %s" % [counts])
	_expect(_count_all(simulation) == sent, "three belts in: nothing lost")


func _test_no_exit() -> void:
	var simulation := _create()
	_place(simulation, &"splitter", CENTER)
	_place_belt(simulation, CENTER + Vector2i.LEFT, RIGHT)
	var sent: Dictionary[StringName, int] = {}
	for index: int in 300:
		_feed(_get_belt(simulation, CENTER + Vector2i.LEFT), &"iron_ore", sent)
		simulation.tick()
	var splitter: SplitterState = simulation.belts.splitters.values()[0]
	_expect(splitter.items.size() == splitter.building.definition.splitter_capacity and sent[&"iron_ore"] == 6, "without an exit it fills up and the belt waits")
	simulation.remove_building(splitter.building.id)
	_expect(simulation.player_inventory.get_count(&"iron_ore") == 4 and simulation.belts.splitters.is_empty(), "removing it gives its items back")
	_expect(not simulation.is_solid(CENTER), "it can be walked over")


## Random belts, splitters and storages, also changed while items move. Whatever
## happens, every item sent must be somewhere, in every single tick.
func _test_random_networks() -> void:
	seed(3)
	var rounds_wrong: int = 0
	var passed: int = 0
	var splits: int = 0
	for round_number: int in 60:
		var simulation := _create()
		var sent: Dictionary[StringName, int] = {}
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(62, 62, 7, 7)):
			_place_random(simulation, tile)
		var is_right: bool = true
		for index: int in 600:
			var belts: Array = simulation.belts.belts.values()
			_feed(belts.pick_random(), [&"iron_ore", &"coal", &"wood", &"food"].pick_random(), sent)
			if index % 40 == 39:
				var tile := Vector2i(randi_range(62, 68), randi_range(62, 68))
				if index % 80 == 39:
					simulation.remove_building(simulation.buildings.get_at(tile).id)
					_place_random(simulation, tile)
				elif simulation.buildings.get_at(tile).definition.is_belt():
					simulation.buildings.rotate(simulation.buildings.get_at(tile).id, randi_range(0, 3))
			simulation.tick()
			for splitter: SplitterState in simulation.belts.splitters.values():
				is_right = is_right and splitter.items.size() <= splitter.building.definition.splitter_capacity
				splits += int(splitter.busy_ticks == SplitterState.BUSY_TICKS)
			is_right = is_right and _count_all(simulation) == sent
			if index == 300:
				var loaded := _create()
				is_right = is_right and loaded.load_dictionary(JSON.parse_string(_to_text(simulation)))
				is_right = is_right and _to_text(loaded) == _to_text(simulation)
				for step: int in 60:
					loaded.tick()
				is_right = is_right and _count_all(loaded) == sent
		passed += simulation.player_inventory.get_total()
		rounds_wrong += int(not is_right)
	_expect(rounds_wrong == 0, "60 random networks, changed and saved while running: no item lost or duplicated (%d wrong)" % rounds_wrong)
	_expect(splits > 1500, "which passed through splitters %d times" % splits)


func _place_random(simulation: Simulation, tile: Vector2i) -> void:
	var chance: float = randf()
	if chance < 0.2:
		_place(simulation, &"splitter", tile)
	elif chance < 0.25:
		_place(simulation, &"storage", tile)
	else:
		_place_belt(simulation, tile, randi_range(0, 3))


func _test_poles() -> void:
	# Tiles between generator and pole count, not the ones they stand on.
	for expected: Array in [[8, true], [9, false]]:
		var simulation := _create()
		_place(simulation, &"generator", Vector2i(60, 70)).input.add(&"coal", 20)
		_place(simulation, &"power_pole", Vector2i(60 + expected[0], 70))
		var smelter: MachineState = _place_smelter(simulation, Vector2i(61 + expected[0], 70))
		_run_ticks(simulation, 5)
		_expect((smelter.status == MachineState.Status.WORKING) == expected[1], "pole %d tiles from the generator: linked %s" % expected)
	for expected: Array in [[3, true], [4, false]]:
		var simulation := _create()
		_place(simulation, &"generator", Vector2i(60, 70)).input.add(&"coal", 20)
		_place(simulation, &"power_pole", Vector2i(68, 70))
		var smelter: MachineState = _place_smelter(simulation, Vector2i(68 + expected[0], 70))
		_run_ticks(simulation, 5)
		_expect((smelter.status == MachineState.Status.WORKING) == expected[1], "machine %d tiles from the pole: powered %s" % expected)

	var simulation := _create()
	var generators: Array[MachineState] = [_place(simulation, &"generator", Vector2i(50, 75)), _place(simulation, &"generator", Vector2i(82, 75))]
	var poles: Array[int] = []
	for x: int in [58, 66, 74]:
		poles.append(simulation.place_building(BuildingCatalog.find(&"power_pole"), Vector2i(x, 75), 0).id)
	var smelters: Array[MachineState] = []
	for index: int in 3:
		smelters.append(_place_smelter(simulation, Vector2i(64 + 2 * index, 76)))
	_run_ticks(simulation, 5)
	_expect(simulation.get_power_networks().is_empty() and Diagnostics.explain(simulation, smelters[0]) == "No power: nothing supplies the pole in range", "poles alone: %s" % Diagnostics.explain(simulation, smelters[0]))
	for generator: MachineState in generators:
		generator.input.add(&"coal", 20)
	_run_ticks(simulation, 5)
	var networks: Array[PowerSolver.Network] = simulation.get_power_networks()
	_expect(networks.size() == 1 and networks[0].capacity_kw == 120 and networks[0].used_kw == 90, "a chain of poles joins two far generators")
	simulation.remove_building(poles[1])
	_run_ticks(simulation, 5)
	_expect(simulation.get_power_networks().size() == 2, "and splits them when one is removed")


func _test_solar() -> void:
	var simulation := _create()
	var panel: MachineState = _place(simulation, &"solar_panel", Vector2i(60, 70))
	var second: MachineState = _place(simulation, &"solar_panel", Vector2i(60, 73))
	var smelter: MachineState = _place_smelter(simulation, Vector2i(64, 72))
	_run_ticks(simulation, 5)
	_expect(smelter.status == MachineState.Status.NO_POWER and Diagnostics.explain(simulation, panel).begins_with("Not connected"), "solar alone reaches nothing, and says so")
	_place(simulation, &"power_pole", Vector2i(63, 72))
	_run_ticks(simulation, 5)
	var network: PowerSolver.Network = simulation.get_power_networks()[0]
	_expect(network.capacity_kw == 50 and smelter.status == MachineState.Status.WORKING, "two panels with a pole: 50 kW by day")
	var generator: MachineState = _place(simulation, &"generator", Vector2i(63, 75))
	generator.input.add(&"coal", 20)
	_run_ticks(simulation, 100)
	_expect(generator.status == MachineState.Status.IDLE and generator.progress == 0, "the sun goes first, coal is saved")
	generator.is_on = false
	while not simulation.clock.is_night():
		simulation.tick()
	_refill(smelter)
	_run_ticks(simulation, 2)
	_expect(panel.status == MachineState.Status.IDLE and second.status == MachineState.Status.IDLE and smelter.status == MachineState.Status.NO_POWER, "nothing at night")
	while simulation.clock.is_night():
		simulation.tick()
	_run_ticks(simulation, 2)
	_expect(smelter.status == MachineState.Status.WORKING, "and back in the morning")


func _test_batteries() -> void:
	var simulation := _create()
	var generator: MachineState = _place(simulation, &"generator", Vector2i(62, 70))
	var battery: MachineState = _place(simulation, &"battery", Vector2i(64, 70))
	generator.input.add(&"coal", 20)
	_run_ticks(simulation, 100)
	_expect(battery.charge == 0 and generator.status == MachineState.Status.IDLE, "a battery never starts a generator")
	var smelter: MachineState = _place_smelter(simulation, Vector2i(62, 72))
	_run_ticks(simulation, 100)
	_expect(battery.charge == 20 * 100 and battery.flow_kw == -20, "charges with 20 kW from spare power")
	_expect(Building.get_charge_frame(battery) == 0, "first frame while nearly empty")
	for index: int in 1699:
		_refill(smelter)
		simulation.tick()
	_expect(battery.charge == 35980, "not quite full after 179.9 s")
	_run_ticks(simulation, 1)
	_expect(battery.charge == 36000 and Building.get_charge_frame(battery) == 4, "full after 3 minutes, last frame")
	_refill(smelter)
	_run_ticks(simulation, 10)
	_expect(battery.charge == 36000 and battery.status == MachineState.Status.IDLE, "and no more")
	var frames: Array[int] = []
	for charge: int in range(0, 36001, 100):
		battery.charge = charge
		var frame: int = Building.get_charge_frame(battery)
		if frames.is_empty() or frames[-1] != frame:
			frames.append(frame)
	_expect(frames == [0, 1, 2, 3, 4], "all five frames, in order: %s" % [frames])

	# A 20 kW drill on the battery alone.
	simulation.remove_building(smelter.building.id)
	generator.is_on = false
	simulation.remove_building(battery.building.id)
	battery = _place(simulation, &"battery", Vector2i(59, 63))
	_place(simulation, &"power_pole", Vector2i(59, 64))
	var drill: MachineState = _place(simulation, &"drill", Vector2i(57, 61))
	battery.charge = 36000
	battery.is_recovering = false
	var worked: int = 0
	for index: int in 2500:
		drill.output.clear()
		simulation.tick()
		worked += int(drill.status == MachineState.Status.WORKING)
	_expect(worked == 1800 and battery.charge == 0 and battery.is_recovering, "20 kW for %d ticks" % worked)
	battery.charge = 3500
	_run_ticks(simulation, 1)
	_expect(drill.status == MachineState.Status.NO_POWER, "empty ones wait until they have 10%")

	# 60 kW of generator for 3 smelters, whose last one needs the battery.
	simulation = _create()
	generator = _place(simulation, &"generator", Vector2i(62, 70))
	battery = _place(simulation, &"battery", Vector2i(64, 70))
	generator.input.add(&"coal", 20)
	battery.charge = 36000
	battery.is_recovering = false
	var smelters: Array[MachineState] = [_place_smelter(simulation, Vector2i(60, 72)), _place_smelter(simulation, Vector2i(62, 72))]
	drill = _place(simulation, &"water_purifier", Vector2i(64, 72))
	drill.input.add(&"water", 10)
	_run_ticks(simulation, 10)
	var needed: int = 60 + drill.building.get_power_use()
	_expect(battery.flow_kw == needed - 60 and simulation.get_power_networks()[0].used_kw == needed, "helps out with only what is missing: %d kW" % battery.flow_kw)
	_expect(smelters.all(func(machine: MachineState) -> bool: return machine.status == MachineState.Status.WORKING), "so everything works")

	# Charged by the sun, used at night.
	simulation = _create()
	for x: int in [60, 63]:
		_place(simulation, &"solar_panel", Vector2i(x, 70))
	_place(simulation, &"power_pole", Vector2i(59, 65))
	drill = _place(simulation, &"drill", Vector2i(57, 63))
	battery = _place(simulation, &"battery", Vector2i(62, 68))
	worked = 0
	while not simulation.clock.is_night():
		drill.output.clear()
		simulation.tick()
	# The first tick of the night has already used some.
	_expect(battery.charge == 35980, "full by night")
	while simulation.clock.is_night():
		drill.output.clear()
		simulation.tick()
		worked += int(drill.status == MachineState.Status.WORKING)
	_expect(worked >= 1799, "and carries a drill through the night: %d of 1800 ticks" % worked)


func _test_warehouse() -> void:
	var simulation := _create()
	var warehouse: MachineState = _place(simulation, &"warehouse", Vector2i(64, 64))
	_place_belt(simulation, Vector2i(63, 64), RIGHT)
	warehouse.input.add(&"iron_ore", 497)
	var sent: Dictionary[StringName, int] = {&"iron_ore": 497}
	for index: int in 200:
		_feed(_get_belt(simulation, Vector2i(63, 64)), &"iron_ore", sent)
		simulation.tick()
	_expect(warehouse.input.get_total() == 500 and _count_all(simulation) == sent, "Warehouse: takes 500 from a conveyor, the rest waits")


func _test_speed() -> void:
	var last: TechnologyDefinition = TechnologyCatalog.find(&"autonomous_industry")
	# Building, ticks per cycle before and after.
	for expected: Array in [
		[&"drill", 300, 240], [&"smelter", 100, 80], [&"workbench", 100, 80], [&"farm", 2400, 1920],
		[&"water_collector", 200, 160], [&"woodcutter", 150, 120], [&"generator", 300, 300], [&"campfire", 600, 600],
	]:
		var simulation := _create()
		var machine: MachineState = _place(simulation, expected[0], Vector2i(57, 61))
		var before: int = machine.duration
		machine.progress = before / 2
		simulation.research.mark_researched(last)
		_expect(before == expected[1] and machine.duration == expected[2], "%s: %d instead of %d ticks" % [expected[0], machine.duration, before])
		_expect(machine.progress == expected[2] / 2, "%s: half done stays half done" % expected[0])
		_expect(_place(simulation, expected[0], Vector2i(57, 65)) == null or simulation.machines.values()[1].duration == expected[2], "%s: new ones too" % expected[0])
	var simulation := _create()
	simulation.research.mark_researched(last)
	var smelter: MachineState = _place_smelter(simulation, Vector2i(62, 72))
	smelter.input.clear()
	_place(simulation, &"generator", Vector2i(62, 70)).input.add(&"coal", 20)
	var made: int = 0
	for index: int in 6000:
		smelter.input.add(&"iron_ore", 1)
		simulation.tick()
		made += smelter.output.get_total()
		smelter.output.clear()
	_expect(made == 75 and Diagnostics.get_max_cycles(smelter) == 7.5, "smelter: %d ingots in 10 minutes instead of 60" % made)


func _test_last_technology() -> void:
	var simulation := _create()
	_place(simulation, &"research_station", Vector2i(65, 65))
	var last: TechnologyDefinition = TechnologyCatalog.find(&"autonomous_industry")
	var others: Array[TechnologyDefinition] = TechnologyCatalog.get_all().filter(
		func(technology: TechnologyDefinition) -> bool: return last.requires.has(technology.id)
	)
	for technology: TechnologyDefinition in others:
		if simulation.choose_technology(last):
			_expect(false, "%s missing: the last one can't be chosen" % technology.id)
		simulation.research.mark_researched(technology)
	_expect(simulation.choose_technology(last), "the last one needs the other %d, but not Electronics and Metallurgy" % others.size())
	_expect(others.size() == 15 and TechnologyCatalog.get_all().size() == 18, "which are the only two it does without")
	_expect(ObjectiveCatalog.get_all()[-1].id == &"research_everything", "and is the final objective")


func _test_saves() -> void:
	var simulation := _create()
	var ends: Array[MachineState] = _build_star(simulation, 3)
	var sent: Dictionary[StringName, int] = {}
	for index: int in 230:
		_feed(_get_belt(simulation, CENTER + Vector2i.LEFT * 2), [&"iron_ore", &"coal"][index % 2], sent)
		simulation.tick()
	simulation.research.mark_researched(TechnologyCatalog.find(&"autonomous_industry"))
	_place(simulation, &"generator", Vector2i(72, 72)).input.add(&"coal", 20)
	_place(simulation, &"solar_panel", Vector2i(74, 72))
	_place(simulation, &"power_pole", Vector2i(73, 74))
	var battery: MachineState = _place(simulation, &"battery", Vector2i(74, 75))
	_place_smelter(simulation, Vector2i(71, 75))
	_run_ticks(simulation, 77)
	_expect(battery.charge > 0 and ends[0].input.get_total() > 0, "something to save")
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "save: same after loading")
	_run_ticks(simulation, 700)
	_run_ticks(loaded, 700)
	_expect(_to_text(loaded) == _to_text(simulation), "save: continues exactly the same")

	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var index_of_battery: int = simulation.machines.keys().find(battery.building.id)
	var damages: Dictionary[String, Callable] = {
		"no splitters": func(contents: Dictionary) -> void: contents.erase("splitters"),
		"splitter with unknown item": func(contents: Dictionary) -> void: contents["splitters"][0]["items"] = ["magic"],
		"splitter without turns": func(contents: Dictionary) -> void: contents["splitters"][0].erase("last_output"),
		"splitter that isn't one": func(contents: Dictionary) -> void: contents["splitters"][0]["id"] = 9999.0,
		"negative charge": func(contents: Dictionary) -> void: contents["machines"][index_of_battery]["charge"] = -1.0,
		"no charge": func(contents: Dictionary) -> void: contents["machines"][index_of_battery].erase("charge"),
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


## Version 10 was written halfway through Forestry.
func _test_old_save() -> void:
	var simulation := _create()
	simulation.free_building = false
	var path := "res://tests/data/save_v10.json"
	_expect(SaveManager.load_game(simulation, path) == OK, "version 10 loads")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var forestry: TechnologyDefinition = TechnologyCatalog.find(&"forestry")
	var ticks: int = int(saved["research"]["started"]["forestry"]["ticks"])
	_expect(ticks > 0 and simulation.research.current == forestry and simulation.research.get_ticks(forestry) == ticks, "version 10: Forestry goes on at %d ticks" % ticks)
	_expect(simulation.research.is_done(TechnologyCatalog.find(&"hand_tools")) and not simulation.research.is_done(TechnologyCatalog.find(&"power_poles")), "version 10: only what was researched")
	for machine: Dictionary in saved["machines"]:
		_expect(simulation.machines[int(machine["id"])].progress == int(machine["progress"]), "version 10: machine %d as far as it was" % machine["id"])
	_run_ticks(simulation, Research.get_duration(forestry))
	_expect(simulation.research.is_done(forestry), "version 10: and finishes")


## A belt from the left into a splitter, and a belt and a storage at each exit.
func _build_star(simulation: Simulation, exits: int) -> Array[MachineState]:
	_place(simulation, &"splitter", CENTER)
	_place_belt(simulation, CENTER + Vector2i.LEFT * 2, RIGHT)
	_place_belt(simulation, CENTER + Vector2i.LEFT, RIGHT)
	var ends: Array[MachineState] = []
	for direction: int in [RIGHT, DOWN, UP].slice(0, exits):
		_place_belt(simulation, CENTER + Grid.DIRECTIONS[direction], direction)
		ends.append(_place(simulation, &"warehouse", CENTER + {RIGHT: Vector2i(2, 0), DOWN: Vector2i(0, 2), UP: Vector2i(0, -3)}[direction]))
	return ends


## Puts an item at the start of a belt if there is room.
func _feed(belt: BeltState, item_id: StringName, sent: Dictionary[StringName, int]) -> void:
	if belt.has_room_at(0):
		belt.items.append(BeltState.Item.new(item_id, 0, belt.building.rotation))
		sent[item_id] = sent.get(item_id, 0) + 1


## Item ID -> amount on belts, in splitters, in machines and with the player.
func _count_all(simulation: Simulation) -> Dictionary[StringName, int]:
	var all := Inventory.new()
	for belt: BeltState in simulation.belts.belts.values():
		for item: BeltState.Item in belt.items:
			all.add(item.id, 1)
	for splitter: SplitterState in simulation.belts.splitters.values():
		for item_id: StringName in splitter.items:
			all.add(item_id, 1)
	var inventories: Array[Inventory] = [simulation.player_inventory]
	for machine: MachineState in simulation.machines.values():
		inventories.append(machine.input)
		if not machine.is_storage():
			inventories.append(machine.output)
	for inventory: Inventory in inventories:
		for item_id: StringName in inventory.get_item_ids():
			all.add(item_id, inventory.get_count(item_id))
	var counts: Dictionary[StringName, int] = {}
	for item_id: StringName in all.get_item_ids():
		counts[item_id] = all.get_count(item_id)
	return counts


func _place_smelter(simulation: Simulation, tile: Vector2i) -> MachineState:
	var smelter: MachineState = _place(simulation, &"smelter", tile)
	_refill(smelter)
	return smelter


func _refill(smelter: MachineState) -> void:
	smelter.output.clear()
	smelter.input.add(&"iron_ore", 10)


func _place_belt(simulation: Simulation, tile: Vector2i, direction: int) -> void:
	simulation.place_building(BuildingCatalog.find(&"conveyor"), tile, direction)


func _get_belt(simulation: Simulation, tile: Vector2i) -> BeltState:
	return simulation.belts.belts[simulation.buildings.get_at(tile).id]


## Null if it doesn't fit or isn't a machine.
func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, 0)
	return simulation.machines.get(building.id) if building != null else null


## Free building, and no trees or rocks in the way.
func _create() -> Simulation:
	var simulation := Simulation.new(_world_data)
	simulation.free_building = true
	simulation.exploration.reveal(WorldData.START_TILE, 100)
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(48, 60, 40, 25)):
		simulation.gatherables.clear(tile)
	return simulation


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
