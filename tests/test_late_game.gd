extends SceneTree
## Checks fast conveyors and splitters (every item counted in every tick), the
## Advanced Generator, the Beacon and their saves.

const SAVE_PATH := "user://test_late_game.json"
const RIGHT := 0
const DOWN := 1
const UP := 3
const START := Vector2i(58, 65)
const BEACON := Vector2i(66, 65)
const DAY_TICKS := 6000

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_rates()
	_test_splitters()
	_test_mixed_networks()
	_test_generator()
	_test_beacon()
	_test_beacon_breaks()
	_test_old_save()
	print("%d failures" % _failures)
	quit(_failures)


## A full line of each kind, and of both, into a Warehouse. The slowest part
## decides, and the corner in it changes nothing.
func _test_rates() -> void:
	for expected: Array in [
		["conveyor", "conveyor", 120], ["fast_conveyor", "fast_conveyor", 240],
		["conveyor", "fast_conveyor", 120], ["fast_conveyor", "conveyor", 120],
	]:
		var simulation := _create()
		_place_line(simulation, expected[0], START, RIGHT, 5)
		_place_line(simulation, expected[1], START + Vector2i(5, 0), DOWN, 5)
		var storage: MachineState = _place(simulation, &"warehouse", START + Vector2i(5, 5))
		var rate: int = _measure(simulation, [START], [storage])[0]
		_expect(absi(rate - expected[2]) <= 1, "%s to %s: %d items per minute" % [expected[0], expected[1], rate])
	var simulation := _create()
	_place_line(simulation, &"fast_conveyor", START, RIGHT, 10)
	var first: BeltState = _get_belt(simulation, START)
	first.items.append(BeltState.Item.new(&"coal", 0, RIGHT))
	_run_ticks(simulation, 49)
	_expect(_get_belt(simulation, START + Vector2i(9, 0)).items.size() == 1, "10 tiles in 5 seconds")


## Splitter, conveyor in, conveyors out, and what each exit gets per minute.
func _test_splitters() -> void:
	for expected: Array in [
		["splitter", "conveyor", "conveyor", 1, 120], ["splitter", "conveyor", "conveyor", 2, 60],
		["splitter", "fast_conveyor", "fast_conveyor", 1, 120], ["splitter", "fast_conveyor", "fast_conveyor", 2, 60],
		["fast_splitter", "fast_conveyor", "fast_conveyor", 1, 240], ["fast_splitter", "fast_conveyor", "fast_conveyor", 2, 120],
		["fast_splitter", "fast_conveyor", "fast_conveyor", 3, 80], ["fast_splitter", "fast_conveyor", "conveyor", 2, 120],
	]:
		var simulation := _create()
		var center: Vector2i = START + Vector2i(4, 0)
		_place_line(simulation, expected[1], START, RIGHT, 4)
		_place(simulation, expected[0], center)
		var ends: Array[MachineState] = []
		for direction: int in [RIGHT, DOWN, UP].slice(0, expected[3]):
			var step: Vector2i = Grid.DIRECTIONS[direction]
			_place_line(simulation, expected[2], center + step, direction, 3)
			var at: Vector2i = center + step * 4
			ends.append(_place(simulation, &"warehouse", at - Vector2i(0, 1) if direction == UP else at))
		var rates: Array[int] = _measure(simulation, [START], ends)
		var is_right: bool = rates.all(func(rate: int) -> bool: return absi(rate - expected[4]) <= 2)
		_expect(is_right, "%s with %s in, %d %s out: %s per minute each" % [expected[0], expected[1], expected[3], expected[2], rates])
	# Four belts of normal speed, two in and two out, are no problem for one.
	var simulation := _create()
	var center: Vector2i = START + Vector2i(4, 0)
	_place_line(simulation, &"conveyor", START, RIGHT, 4)
	_place_line(simulation, &"conveyor", center - Vector2i(0, 4), DOWN, 4)
	_place(simulation, &"splitter", center)
	_place_line(simulation, &"conveyor", center + Vector2i.RIGHT, RIGHT, 3)
	_place_line(simulation, &"conveyor", center + Vector2i.DOWN, DOWN, 3)
	var ends: Array[MachineState] = [
		_place(simulation, &"warehouse", center + Vector2i(4, 0)), _place(simulation, &"warehouse", center + Vector2i(0, 4)),
	]
	var rates: Array[int] = _measure(simulation, [START, center - Vector2i(0, 4)], ends)
	_expect(rates.min() >= 118, "splitter with two conveyors in and two out: %s" % [rates])


## Fills the first belts for two minutes. Returns what each end got in the second,
## and checks in every tick that nothing is lost.
func _measure(simulation: Simulation, starts: Array[Vector2i], ends: Array[MachineState]) -> Array[int]:
	var sent: int = 0
	var is_right: bool = true
	var before: Array[int] = []
	for index: int in 1200:
		if index == 600:
			for end: MachineState in ends:
				before.append(end.input.get_total())
		for start: Vector2i in starts:
			var belt: BeltState = _get_belt(simulation, start)
			var position: int = belt.get_entry_position()
			if position > 0:
				belt.items.append(BeltState.Item.new(&"iron_ore", position, belt.building.rotation))
				sent += 1
		simulation.tick()
		is_right = is_right and _count(simulation) == sent
	if not is_right:
		_expect(false, "every item is accounted for")
	var got: Array[int] = []
	for index: int in ends.size():
		got.append(ends[index].input.get_total() - before[index])
	return got


## Random belts and splitters of both kinds, and a save in the middle.
func _test_mixed_networks() -> void:
	seed(7)
	var wrong: int = 0
	var moved: int = 0
	for round_number: int in 40:
		var simulation := _create()
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(62, 62, 7, 7)):
			var id: StringName = [&"conveyor", &"fast_conveyor", &"fast_conveyor", &"splitter", &"fast_splitter", &"storage"].pick_random()
			var definition: BuildingDefinition = BuildingCatalog.find(id)
			simulation.place_building(definition, tile, randi() % definition.get_rotation_count())
		var sent: int = 0
		var is_right: bool = true
		for index: int in 500:
			var belt: BeltState = simulation.belts.belts.values().pick_random()
			var position: int = belt.get_entry_position()
			if position > 0:
				belt.items.append(BeltState.Item.new(&"coal", position, belt.building.rotation))
				sent += 1
			simulation.tick()
			is_right = is_right and _count(simulation) == sent and _are_spaced(simulation)
			if index == 300:
				var loaded := _create()
				is_right = is_right and loaded.load_dictionary(JSON.parse_string(_to_text(simulation)))
				var copy := _create()
				is_right = is_right and copy.load_dictionary(JSON.parse_string(_to_text(simulation)))
				_run_ticks(loaded, 60)
				_run_ticks(copy, 60)
				is_right = is_right and _count(loaded) == sent and _to_text(copy) == _to_text(loaded)
		wrong += int(not is_right)
		for machine: MachineState in simulation.machines.values():
			moved += machine.input.get_total()
	_expect(wrong == 0 and moved > 500, "40 random networks: nothing lost, doubled or too close, %d delivered" % moved)

	var simulation := _create()
	_place_line(simulation, &"fast_conveyor", START, RIGHT, 3)
	_place(simulation, &"splitter", START + Vector2i(3, 0))
	_place_line(simulation, &"fast_conveyor", START + Vector2i(4, 0), RIGHT, 4)
	for index: int in 40:
		var belt: BeltState = _get_belt(simulation, START)
		if belt.get_entry_position() > 0:
			belt.items.append(BeltState.Item.new(&"coal", belt.get_entry_position(), RIGHT))
		simulation.tick()
	_expect(not simulation.belts.splitters.values()[0].resting.is_empty(), "a splitter waits between items")
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "which is saved")
	var is_same: bool = true
	for index: int in 60:
		simulation.tick()
		loaded.tick()
		is_same = is_same and _to_text(loaded) == _to_text(simulation)
	_expect(is_same, "and goes on the same")
	for damage: Variant in [5.0, {"x": 1.0}, {"3": 0.0}, {"3": "a"}]:
		var saved: Dictionary = JSON.parse_string(_to_text(simulation))
		saved["splitters"][0]["resting"] = damage
		_expect(not loaded.load_dictionary(saved), "rejects %s" % [damage])
	DirAccess.remove_absolute(SAVE_PATH)


func _test_generator() -> void:
	for fuel: StringName in [&"coal", &"fuel"]:
		var simulation := _create()
		var generator: MachineState = _place(simulation, &"advanced_generator", Vector2i(62, 65))
		generator.input.add(fuel, 50)
		_expect(generator.input.get_total() == 50, "holds 50 %s" % fuel)
		for x: int in [65, 67, 69]:
			_place(simulation, &"assembler", Vector2i(x, 65)).input.add(&"copper_ingot", 12)
		var working: int = 0
		for index: int in 600:
			simulation.tick()
			for machine: MachineState in simulation.machines.values():
				if machine != generator:
					working += int(machine.status == MachineState.Status.WORKING)
					machine.input.add(&"copper_ingot", 1)
					machine.output.clear()
		_expect(working == 1800 and generator.input.get_count(fuel) == 46, "burns 4 %s per minute and powers what is near" % fuel)
		_expect(simulation.get_power_network(generator).capacity_kw == 300, "with 300 kW")


func _test_beacon() -> void:
	var definition: BuildingDefinition = BuildingCatalog.find(&"beacon")
	var simulation := _create()
	simulation.free_building = false
	_expect(simulation.get_building_lock(definition).id == &"signaling", "Beacon: needs Signaling")
	simulation.free_building = true
	var calls: Array[int] = [0]
	simulation.help_called.connect(func() -> void: calls[0] += 1)
	var generator: MachineState = _place_generator(simulation)
	var beacon: MachineState = _place(simulation, &"beacon", BEACON)
	_expect(simulation.place_building(definition, Vector2i(66, 70), 0) == null, "there can be only one")
	_expect(beacon.priority == BuildingDefinition.Priority.HIGH, "it gets power first")
	simulation.research.mark_researched(TechnologyCatalog.find(&"autonomous_industry"))
	_run_ticks(simulation, DAY_TICKS - 1)
	_expect(beacon.progress == DAY_TICKS - 1 and calls[0] == 0 and not _is_done(simulation), "not before a whole day, even with faster machines")
	_run_ticks(simulation, 1)
	_expect(calls[0] == 1 and _is_done(simulation) and beacon.has_called, "after a day someone answers")
	_run_ticks(simulation, 100)
	_expect(beacon.status == MachineState.Status.IDLE and generator.status == MachineState.Status.IDLE, "then it needs no more power")
	_expect(not Diagnostics.is_stopped(beacon), "and is no problem")
	var loaded := _create()
	_expect(loaded.load_dictionary(JSON.parse_string(_to_text(simulation))) and _to_text(loaded) == _to_text(simulation), "which is saved")
	simulation.remove_building(beacon.building.id)
	generator.input.add(&"coal", 50)
	_place(simulation, &"beacon", BEACON)
	_run_ticks(simulation, DAY_TICKS)
	_expect(calls[0] == 1, "a second one gets no message")


## Every way to stop it, halfway through the day.
func _test_beacon_breaks() -> void:
	var breaks: Dictionary[String, Callable] = {
		"no fuel": func(simulation: Simulation) -> void:
			var generator: MachineState = simulation.machines.values()[0]
			generator.input.clear()
			simulation.tick()
			generator.input.add(&"coal", 50),
		"switched off": func(simulation: Simulation) -> void:
			simulation.machines.values()[1].is_on = false
			simulation.tick()
			simulation.machines.values()[1].is_on = true
			simulation.machines.values()[0].input.add(&"coal", 50),
	}
	for what: String in breaks:
		var simulation := _create()
		_place_generator(simulation)
		var beacon: MachineState = _place(simulation, &"beacon", BEACON)
		_run_ticks(simulation, DAY_TICKS / 2)
		# Loading a game in the middle is no break.
		var loaded := _create()
		loaded.load_dictionary(JSON.parse_string(_to_text(simulation)))
		_run_ticks(loaded, DAY_TICKS / 2 - 1)
		_expect(not _is_done(loaded), "loaded: not too early")
		_run_ticks(loaded, 1)
		_expect(_is_done(loaded), "loaded: goes on where it was")
		breaks[what].call(simulation)
		_expect(beacon.progress == 0, "%s for a moment: starts over" % what)
		_run_ticks(simulation, DAY_TICKS - 1)
		_expect(not _is_done(simulation), "%s: needs a whole day again" % what)
		_run_ticks(simulation, 1)
		_expect(_is_done(simulation), "%s: and then works" % what)


## Written before there was any of this, with splitters that never waited.
func _test_old_save() -> void:
	var simulation := _create()
	_place(simulation, &"splitter", START)
	var saved: Dictionary = JSON.parse_string(_to_text(simulation))
	saved["splitters"][0].erase("resting")
	saved["version"] = 14.0
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var loaded := _create()
	var is_loaded: bool = SaveManager.load_game(loaded, SAVE_PATH) == OK
	_expect(is_loaded and loaded.workers.is_on and not loaded.vehicles.get_all().is_empty(), "version 14 gets workers and wrecks")
	var before: Dictionary = simulation.to_dictionary()
	var after: Dictionary = loaded.to_dictionary()
	for added: String in ["workers", "vehicles"]:
		before.erase(added)
		after.erase(added)
	_expect(is_loaded and JSON.stringify(after) == JSON.stringify(before), "version 14 with a splitter loads")
	DirAccess.remove_absolute(SAVE_PATH)


func _place_generator(simulation: Simulation) -> MachineState:
	var generator: MachineState = _place(simulation, &"advanced_generator", Vector2i(62, 65))
	generator.input.add(&"coal", 50)
	return generator


func _is_done(simulation: Simulation) -> bool:
	return simulation.progress.is_done(ObjectiveCatalog.get_all()[-1])


## Items on belts, in splitters and in storages.
func _count(simulation: Simulation) -> int:
	var count: int = 0
	for belt: BeltState in simulation.belts.belts.values():
		count += belt.items.size()
	for splitter: SplitterState in simulation.belts.splitters.values():
		count += splitter.items.size()
	for machine: MachineState in simulation.machines.values():
		count += machine.input.get_total()
	return count


func _are_spaced(simulation: Simulation) -> bool:
	for belt: BeltState in simulation.belts.belts.values():
		for index: int in range(1, belt.items.size()):
			if belt.items[index - 1].position - belt.items[index].position < belt.spacing:
				return false
		if belt.items.size() > belt.capacity:
			return false
	return true


func _place_line(simulation: Simulation, id: StringName, from: Vector2i, direction: int, count: int) -> void:
	for index: int in count:
		_place(simulation, id, from + Grid.DIRECTIONS[direction] * index, direction)


func _get_belt(simulation: Simulation, tile: Vector2i) -> BeltState:
	return simulation.belts.belts[simulation.buildings.get_at(tile).id]


## Null for buildings that aren't machines.
func _place(simulation: Simulation, id: StringName, tile: Vector2i, rotation: int = 0) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, rotation)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
		return null
	return simulation.machines.get(building.id)


## Free building, and nothing in the way around the start.
func _create() -> Simulation:
	var simulation := Simulation.new(_world_data)
	simulation.free_building = true
	simulation.exploration.reveal(WorldData.START_TILE, 100)
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(55, 58, 25, 18)):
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
