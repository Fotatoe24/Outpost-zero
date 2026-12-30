extends "res://tests/test_workers.gd"
## Checks filter splitters (an hour of mixed items, every item counted in every tick
## and none in the wrong place), sensors, their saves, undo, copying and windows. In
## a window, a folder after `--` gets pictures. With `-- rules` or `-- game` it only
## runs one half.

const SAVE := "user://test_smart_factory.json"
const HOUR := 36000
const RIGHT := 0
const DOWN := 1
const LEFT := 2
const UP := 3
const MIXED: Array[StringName] = [
	&"iron_ore", &"coal", &"wood", &"stone", &"copper_ore", &"scrap", &"iron_ingot", &"food"
]


func _run() -> void:
	var half: Array = Array(OS.get_cmdline_user_args())
	if not half.has("game"):
		_test_rules()
	if not half.has("rules"):
		await _test_windows()
	print("%d failures" % _failures)
	quit(_failures)


func _test_rules() -> void:
	_test_new_data()
	_test_sorting()
	_test_blocked_exits()
	_test_turns_and_speed()
	_test_hour()
	_test_changing_filters()
	_test_sensor()
	_test_sensor_power()
	_test_sensor_rules()
	_test_filter_settings()
	_test_smart_saves()


func _test_new_data() -> void:
	var filter: BuildingDefinition = BuildingCatalog.find(&"filter_splitter")
	var sensor: BuildingDefinition = BuildingCatalog.find(&"sensor")
	_expect(filter.footprint == Vector2i.ONE and filter.cost == ({&"iron_ingot": 5, &"circuit": 2} as Dictionary[StringName, int]) and filter.filter_slots == 3, "the filter splitter")
	_expect(sensor.footprint == Vector2i.ONE and sensor.cost == ({&"circuit": 2, &"wire": 2} as Dictionary[StringName, int]) and sensor.power_use_kw == 1 and sensor.sensor_range == 10, "the sensor")
	var technology: TechnologyDefinition = TechnologyCatalog.find(&"smart_logistics")
	_expect(technology.cost == ({&"steel": 30, &"circuit": 20} as Dictionary[StringName, int]) and technology.requires == ([&"splitters", &"electronics"] as Array[StringName]), "Smart Logistics")
	var simulation := _create()
	simulation.free_building = false
	_expect(simulation.get_building_lock(filter) == technology and simulation.get_building_lock(sensor) == technology, "unlocks both")


## A belt into a filter splitter at (70, 70), and belts to a storage in the given
## directions.
func _build_splitter(simulation: Simulation, exits: Array[int], belt: StringName = &"conveyor") -> Dictionary:
	var center := Vector2i(70, 70)
	var made: Dictionary = {}
	made.input = _put(simulation, belt, center + Vector2i.LEFT, RIGHT)
	made.splitter = simulation.belts.splitters[_put(simulation, &"filter_splitter", center).id]
	for direction: int in exits:
		_put(simulation, belt, center + Grid.DIRECTIONS[direction], direction)
		made[direction] = simulation.machines[_put(simulation, &"warehouse", center + Grid.DIRECTIONS[direction] * 2 + (Vector2i.UP if direction == UP else Vector2i.ZERO)).id]
	return made


func _test_sorting() -> void:
	var simulation := _create()
	var made: Dictionary = _build_splitter(simulation, [RIGHT, DOWN, UP])
	simulation.set_filter(made.splitter, [&"iron_ore", &"coal"], DOWN)
	var fed: Array[StringName] = []
	for index: int in 3000:
		if fed.size() < 160 and _feed(simulation, made.input, MIXED[fed.size() % MIXED.size()]):
			fed.append(MIXED[fed.size() % MIXED.size()])
		simulation.tick()
	var chosen: Inventory = made[DOWN].input
	_expect(chosen.get_count(&"iron_ore") == 20 and chosen.get_count(&"coal") == 20 and chosen.get_total() == 40, "both chosen items took the exit, and nothing else")
	_expect(made[RIGHT].input.get_total() == 60 and made[UP].input.get_total() == 60, "the others share the rest evenly: %d and %d" % [made[RIGHT].input.get_total(), made[UP].input.get_total()])
	_expect(made[RIGHT].input.get_count(&"coal") + made[UP].input.get_count(&"iron_ore") == 0, "without chosen ones")
	# Without a filter, every exit gets a third.
	simulation = _create()
	made = _build_splitter(simulation, [RIGHT, DOWN, UP])
	var count: int = 0
	for index: int in 2000:
		count += int(count < 90 and _feed(simulation, made.input, &"stone"))
		simulation.tick()
	_expect([RIGHT, DOWN, UP].all(func(way: int) -> bool: return made[way].input.get_total() == 30), "without a filter it works like other splitters")


func _test_blocked_exits() -> void:
	var simulation := _create()
	var made: Dictionary = _build_splitter(simulation, [RIGHT, DOWN])
	simulation.set_filter(made.splitter, [&"coal"], DOWN)
	made[DOWN].input.add(&"stone", 500)
	for index: int in 1000:
		_feed(simulation, made.input, &"coal" if index % 3 == 0 else &"wood")
		simulation.tick()
	_expect(made.splitter.items.count(&"coal") == 4 and made[RIGHT].input.get_count(&"coal") == 0, "with its exit blocked, coal waits in the splitter")
	_expect(made[RIGHT].input.get_count(&"wood") > 0, "while others pass until it is full")
	made[DOWN].input.clear()
	_run_ticks(simulation, 100)
	_expect(made[DOWN].input.get_count(&"coal") > 4 and made[DOWN].input.get_total() == made[DOWN].input.get_count(&"coal"), "then it goes on")
	# No conveyor in the chosen direction at all.
	simulation.set_filter(made.splitter, [&"coal"], UP)
	var before: int = made[DOWN].input.get_count(&"coal") + made[RIGHT].input.get_count(&"coal")
	_run_ticks(simulation, 50)
	before = made[DOWN].input.get_count(&"coal")
	for index: int in 500:
		_feed(simulation, made.input, &"coal")
		simulation.tick()
	_expect(made[DOWN].input.get_count(&"coal") == before and made[RIGHT].input.get_count(&"coal") == 0, "without a conveyor there it waits, too")
	# The others never use the chosen exit.
	simulation = _create()
	made = _build_splitter(simulation, [DOWN])
	simulation.set_filter(made.splitter, [&"coal"], DOWN)
	for index: int in 500:
		_feed(simulation, made.input, &"wood")
		simulation.tick()
	_expect(made[DOWN].input.get_total() == 0 and made.splitter.items.count(&"wood") == 4, "everything else waits, if there is only that exit")


func _test_turns_and_speed() -> void:
	for entry: Array in [[&"conveyor", 120], [&"fast_conveyor", 240]]:
		var simulation := _create()
		var made: Dictionary = _build_splitter(simulation, [RIGHT, DOWN], entry[0])
		simulation.set_filter(made.splitter, [&"coal"], DOWN)
		var count: int = 0
		for index: int in 1500:
			count += int(_feed(simulation, made.input, &"coal" if count % 2 == 0 else &"wood"))
			simulation.tick()
			if index == 299 or index == 899:
				count = 0 if index == 299 else count
			if index == 899:
				_expect(absi(count - int(entry[1])) <= 4, "%s: %d of %d per minute" % [entry[0], count, entry[1]])
	# A chosen item in between doesn't change whose turn it is.
	var simulation := _create()
	var made: Dictionary = _build_splitter(simulation, [RIGHT, DOWN, UP])
	simulation.set_filter(made.splitter, [&"coal"], RIGHT)
	var fed: int = 0
	for index: int in 2500:
		fed += int(fed < 120 and _feed(simulation, made.input, &"coal" if fed % 2 == 0 else &"wood"))
		simulation.tick()
	_expect(made[DOWN].input.get_total() == 30 and made[UP].input.get_total() == 30, "alternating items still share the other exits: %d and %d" % [made[DOWN].input.get_total(), made[UP].input.get_total()])


## Three filter splitters in a row, on fast conveyors, whose storages are only
## emptied now and then, so that every exit is blocked at times.
func _build_row(simulation: Simulation) -> Dictionary:
	var made: Dictionary = {"input": _put(simulation, &"fast_conveyor", Vector2i(60, 70), RIGHT), "splitters": [], "stores": []}
	var filters: Array = [[&"iron_ore", &"coal", &"wood"], [&"stone"], [&"copper_ore", &"scrap"]]
	for index: int in 3:
		var tile := Vector2i(61 + index * 3, 70)
		var splitter: SplitterState = simulation.belts.splitters[_put(simulation, &"filter_splitter", tile).id]
		made.splitters.append(splitter)
		var typed: Array[StringName] = []
		typed.assign(filters[index])
		simulation.set_filter(splitter, typed, DOWN)
		_put(simulation, &"fast_conveyor", tile + Vector2i.DOWN, DOWN)
		made.stores.append(simulation.machines[_put(simulation, &"storage", tile + Vector2i(0, 2)).id])
		_put(simulation, &"fast_conveyor", tile + Vector2i.RIGHT, RIGHT)
		if index < 2:
			_put(simulation, &"fast_conveyor", tile + Vector2i(2, 0), RIGHT)
	_put(simulation, &"conveyor", Vector2i(67, 69), UP)
	made.stores.append(simulation.machines[_put(simulation, &"storage", Vector2i(67, 68)).id])
	made.stores.append(simulation.machines[_put(simulation, &"storage", Vector2i(69, 70)).id])
	return made


func _test_hour() -> void:
	seed(4)
	var simulation := _create()
	var made: Dictionary = _build_row(simulation)
	# What belongs into each of the five storages.
	var allowed: Array = [[&"iron_ore", &"coal", &"wood"], [&"stone"], [&"copper_ore", &"scrap"], [&"iron_ingot", &"food"], [&"iron_ingot", &"food"]]
	var fed: Dictionary[StringName, int] = {}
	var taken: Array[Inventory] = []
	for index: int in 5:
		taken.append(Inventory.new())
	var next: StringName = MIXED.pick_random()
	var lost: int = 0
	var blocked: int = 0
	for index: int in HOUR:
		if _feed(simulation, made.input, next):
			fed[next] = fed.get(next, 0) + 1
			next = MIXED.pick_random()
		simulation.tick()
		blocked += int(not made.splitters[0].has_room())
		var total: int = _count_all(simulation)
		for inventory: Inventory in taken:
			total += inventory.get_total()
		lost += int(total != fed.values().reduce(func(sum: int, count: int) -> int: return sum + count, 0))
		if randi() % 400 == 0:
			var store: int = randi() % 5
			made.stores[store].input.move_all_to(taken[store])
	_expect(lost == 0, "an hour of mixed items: every one counted in every tick")
	var misplaced: int = 0
	for index: int in 5:
		made.stores[index].input.move_all_to(taken[index])
		for item_id: StringName in taken[index].get_item_ids():
			misplaced += taken[index].get_count(item_id) if item_id not in allowed[index] else 0
	var arrived: int = taken.reduce(func(sum: int, inventory: Inventory) -> int: return sum + inventory.get_total(), 0)
	_expect(misplaced == 0 and arrived > 3000, "and none of %d in the wrong place" % arrived)
	_expect(blocked > 500, "with blocked exits for %d of %d ticks" % [blocked, HOUR])
	for item_id: StringName in fed:
		var count: int = _count_kind(simulation, item_id)
		for inventory: Inventory in taken:
			count += inventory.get_count(item_id)
		if count != fed[item_id]:
			_expect(false, "%s: %d of %d" % [item_id, count, fed[item_id]])


## The player changes filters all the time, and builds and removes.
func _test_changing_filters() -> void:
	seed(9)
	var simulation := _create()
	var made: Dictionary = _build_row(simulation)
	var fed: int = 0
	var lost: int = 0
	for index: int in 12000:
		fed += int(_feed(simulation, made.input, MIXED.pick_random()))
		# Dying would cost some of what the player carries.
		simulation.survival.set_all(100)
		simulation.tick()
		if index % 60 == 0:
			var chosen: Array[StringName] = []
			for number: int in randi() % 4:
				var item_id: StringName = MIXED.pick_random()
				if not chosen.has(item_id):
					chosen.append(item_id)
			simulation.set_filter(made.splitters.pick_random(), chosen, randi() % 4)
		if index % 700 == 0:
			for machine: MachineState in made.stores:
				machine.input.move_all_to(simulation.player_inventory)
		lost += int(_count_all(simulation) + simulation.player_inventory.get_total() != fed)
	_expect(lost == 0 and fed > 500, "changing filters never loses any of %d items" % fed)
	simulation.remove_building(made.splitters[1].building.id)
	_expect(_count_all(simulation) + simulation.player_inventory.get_total() == fed, "removing one gives back what is inside")


## A storage, a generator that runs, a sensor beside it and a smelter.
func _build_sensor(simulation: Simulation) -> Dictionary:
	var made: Dictionary = {}
	made.generator = simulation.machines[_put(simulation, &"generator", Vector2i(66, 66)).id]
	made.generator.input.add(&"coal", 10)
	made.store = simulation.machines[_put(simulation, &"storage", Vector2i(63, 66)).id]
	made.sensor = simulation.machines[_put(simulation, &"sensor", Vector2i(66, 68)).id]
	made.smelter = simulation.machines[_put(simulation, &"smelter", Vector2i(68, 66)).id]
	simulation.sensors.watch(made.sensor, made.store.building)
	made.sensor.sensor.item_id = &"iron_ingot"
	simulation.sensors.toggle(made.sensor, made.smelter.building)
	return made


func _test_sensor() -> void:
	var simulation := _create()
	var made: Dictionary = _build_sensor(simulation)
	_expect(made.sensor.sensor.low == 20 and made.sensor.sensor.high == 50, "it starts with 20 and 50")
	made.smelter.is_on = false
	var seen: Array[bool] = []
	for count: int in [20, 19, 20, 50, 51, 50, 20, 19]:
		made.store.input.clear()
		made.store.input.add(&"iron_ingot", count)
		made.store.input.add(&"wood", 40)
		simulation.tick()
		seen.append(made.smelter.is_on)
	_expect(seen == ([false, true, true, true, false, false, false, true] as Array[bool]), "on below 20, off above 50, and as it was between: %s" % [seen])
	_expect(made.sensor.status == MachineState.Status.WORKING, "it works")
	_expect(simulation.progress.get_count(ObjectiveProgress.SWITCHED_BY_SENSOR) == 3, "only real switches count: %d" % simulation.progress.get_count(ObjectiveProgress.SWITCHED_BY_SENSOR))
	# A machine that keeps its own products between two amounts.
	simulation = _create()
	made = _build_sensor(simulation)
	simulation.sensors.watch(made.sensor, made.smelter.building)
	simulation.sensors.set_low(made.sensor, 2)
	simulation.sensors.set_high(made.sensor, 4)
	made.smelter.input.add(&"iron_ore", 10)
	_run_ticks(simulation, 1500)
	_expect(made.smelter.output.get_count(&"iron_ingot") == 5 and not made.smelter.is_on, "a smelter stops with more than 4 of its own: %d" % made.smelter.output.get_count(&"iron_ingot"))
	made.smelter.output.remove(&"iron_ingot", 4)
	_run_ticks(simulation, 2)
	_expect(made.smelter.is_on, "and goes on below 2")


func _test_sensor_power() -> void:
	var simulation := _create()
	var made: Dictionary = _build_sensor(simulation)
	simulation.tick()
	_expect(made.smelter.is_on, "on, because the storage is empty")
	made.store.input.add(&"iron_ingot", 90)
	made.generator.input.clear()
	made.generator.is_on = false
	_run_ticks(simulation, 50)
	_expect(made.sensor.status == MachineState.Status.NO_POWER and made.smelter.is_on, "without power, the smelter stays on")
	made.smelter.is_on = false
	made.store.input.clear()
	_run_ticks(simulation, 50)
	_expect(not made.smelter.is_on, "or off")
	made.generator.is_on = true
	made.generator.input.add(&"coal", 5)
	_run_ticks(simulation, 2)
	_expect(made.smelter.is_on, "until it has power again")
	made.sensor.is_on = false
	made.store.input.add(&"iron_ingot", 90)
	_run_ticks(simulation, 5)
	_expect(made.smelter.is_on, "a sensor that is off changes nothing")
	made.sensor.is_on = true
	simulation.combat.damage_building(made.sensor.building, 1000)
	_run_ticks(simulation, 5)
	_expect(made.sensor.status == MachineState.Status.DAMAGED and made.smelter.is_on, "nor does a broken one")


func _test_sensor_rules() -> void:
	var simulation := _create()
	var made: Dictionary = _build_sensor(simulation)
	var sensors: Sensors = simulation.sensors
	var sensor: MachineState = made.sensor
	# The sensor stands on (66, 68), so 10 tiles away is x = 76.
	var near: PlacedBuilding = _put(simulation, &"storage", Vector2i(76, 68))
	var far: PlacedBuilding = _put(simulation, &"storage", Vector2i(77, 68))
	_expect(sensors.get_watch_problem(sensor, near) == Sensors.Problem.NONE and sensors.get_watch_problem(sensor, far) == Sensors.Problem.TOO_FAR, "10 tiles, but not 11")
	var smelter: PlacedBuilding = _put(simulation, &"smelter", Vector2i(76, 70))
	var far_smelter: PlacedBuilding = _put(simulation, &"smelter", Vector2i(77, 72))
	_expect(sensors.get_switch_problem(sensor, smelter) == Sensors.Problem.NONE and sensors.get_switch_problem(sensor, far_smelter) == Sensors.Problem.TOO_FAR, "for machines, too")
	var other: MachineState = simulation.machines[_put(simulation, &"sensor", Vector2i(66, 70)).id]
	_expect(sensors.get_switch_problem(sensor, near) == Sensors.Problem.NO_MACHINE and sensors.get_switch_problem(sensor, other.building) == Sensors.Problem.NO_MACHINE, "no storage and no sensors")
	_expect(sensors.get_watch_problem(sensor, other.building) == Sensors.Problem.NO_ITEMS and sensors.get_watch_problem(sensor, _put(simulation, &"conveyor", Vector2i(70, 72))) == Sensors.Problem.NO_ITEMS, "nothing to watch in sensors and conveyors")
	_expect(sensors.get_switch_problem(other, made.smelter.building) == Sensors.Problem.TAKEN, "one sensor per machine")
	sensors.set_low(sensor, 70)
	_expect(sensor.sensor.low == 70 and sensor.sensor.high == 70, "raising the lower amount moves the other")
	sensors.set_high(sensor, 10)
	_expect(sensor.sensor.low == 10 and sensor.sensor.high == 10, "and the other way round")
	sensors.set_low(sensor, -5)
	sensors.set_high(sensor, 9999)
	_expect(sensor.sensor.low == 0 and sensor.sensor.high == 500, "from 0 to 500")
	# The other one gets what it may have.
	sensors.toggle(sensor, smelter)
	simulation.apply_settings(other, sensor.get_settings())
	_expect(other.sensor.watched == made.store.building.id and other.sensor.item_id == &"iron_ingot" and other.sensor.high == 500 and other.sensor.machines.is_empty(), "copied settings leave out machines that are taken")
	sensors.watch(other, made.generator.building)
	_expect(other.sensor.item_id.is_empty(), "another building needs another item")
	# Undo.
	var history := BuildHistory.new()
	history.add_removed(simulation, sensor.building)
	simulation.remove_building(sensor.building.id)
	_expect(sensors.get_sensor_of(made.smelter.building.id) == null and history.undo(simulation), "removed and brought back")
	sensor = simulation.machines[simulation.buildings.get_at(Vector2i(66, 68)).id]
	_expect(sensor.sensor.machines.size() == 2 and sensor.sensor.is_ready() and sensor.sensor.high == 500, "with everything set")
	simulation.remove_building(made.smelter.building.id)
	_expect(sensor.sensor.machines == ([smelter.id] as Array[int]), "a removed machine is forgotten")
	simulation.remove_building(made.store.building.id)
	_expect(sensor.sensor.watched == SensorState.NOTHING and other.sensor.watched == made.generator.building.id, "and a removed storage")
	_run_ticks(simulation, 5)
	_expect(sensor.status == MachineState.Status.IDLE, "then it rests")


func _test_filter_settings() -> void:
	var simulation := _create()
	var made: Dictionary = _build_splitter(simulation, [RIGHT, DOWN])
	simulation.set_filter(made.splitter, [&"coal", &"wood", &"stone", &"food"], UP)
	_expect(made.splitter.filter == ([&"coal", &"wood", &"stone"] as Array[StringName]), "at most 3 items")
	var other: PlacedBuilding = _put(simulation, &"filter_splitter", Vector2i(80, 75))
	simulation.apply_building_settings(other.id, simulation.get_building_settings(made.splitter.building.id))
	var state: SplitterState = simulation.belts.splitters[other.id]
	_expect(state.filter == made.splitter.filter and state.exit == UP, "copied to another one")
	simulation.set_filter(state, [], RIGHT)
	_expect(made.splitter.filter.size() == 3, "which is then on its own")
	var history := BuildHistory.new()
	history.add_removed(simulation, made.splitter.building)
	simulation.remove_building(made.splitter.building.id)
	_expect(history.undo(simulation), "undone")
	state = simulation.belts.splitters[simulation.buildings.get_at(Vector2i(70, 70)).id]
	_expect(state.filter.size() == 3 and state.exit == UP, "with its filter")
	_expect(simulation.get_building_settings(_put(simulation, &"splitter", Vector2i(82, 75)).id).is_empty(), "normal ones have no settings")


func _test_smart_saves() -> void:
	seed(5)
	var simulation := _create()
	var row: Dictionary = _build_row(simulation)
	var made: Dictionary = _build_sensor(simulation)
	for index: int in 700:
		_feed(simulation, row.input, MIXED.pick_random())
		simulation.tick()
	var text: String = _to_text(simulation)
	var loaded := Simulation.new(WorldData.new())
	_expect(SaveManager.save_game(simulation, SAVE) == OK and SaveManager.load_game(loaded, SAVE) == OK and _to_text(loaded) == text, "saving keeps filters and sensors")
	loaded.free_building = true
	for each: Simulation in [simulation, loaded]:
		each.machines[made.store.building.id].input.add(&"iron_ingot", 80)
		_run_ticks(each, 300)
	_expect(_to_text(loaded) == _to_text(simulation) and not loaded.machines[made.smelter.building.id].is_on, "and both go on the same")
	text = _to_text(loaded)
	var damages: Array[Array] = [
		["filter", ["gold"]], ["filter", ["coal", "coal"]], ["filter", null], ["exit", 4.0], ["exit", -1.0],
		["watched", 9999.0], ["item", "gold"], ["low", 60.0], ["high", -1.0], ["machines", [9999.0]],
		["machines", [float(made.store.building.id)]], ["machines", [float(made.sensor.building.id)]], ["machines", null],
	]
	for damage: Array in damages:
		var contents: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if damage[0] in ["filter", "exit"]:
			contents["splitters"][0][damage[0]] = damage[1]
		else:
			for entry: Dictionary in contents["machines"]:
				if entry.has("sensor"):
					entry["sensor"][damage[0]] = damage[1]
		_expect(not loaded.load_dictionary(contents) and _to_text(loaded) == text, "rejects %s and changes nothing" % [damage])
	DirAccess.remove_absolute(SAVE)


func _test_windows() -> void:
	GameSettings.path = "user://test_smart_factory.cfg"
	SaveSlots.folder = "user://test_smart_factory_saves"
	await _wait(1)
	root.size = Vector2i(1152, 648)
	_main = MainMenu.create_game(WorldData.new(), false, false)
	root.add_child(_main)
	await _wait(5)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	_simulation.exploration.reveal(Vector2i(64, 64), 30)
	_simulation.free_building = true
	for gatherable: GatherableData.Gatherable in _simulation.gatherables.get_all():
		if Rect2i(50, 50, 60, 40).has_point(gatherable.tile):
			_simulation.gatherables.set_exists(gatherable.tile, false)
	for item: ItemDefinition in ItemCatalog.get_all():
		if item.gear == null and not item.is_rare():
			_simulation.player_inventory.add(item.id, 1)
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	var filter_panel: FilterPanel = _main.get_node("Interface/FilterPanel")
	var linker: SensorLinker = _main.get_node("Interface/SensorLinker")
	var minimap: Control = _main.get_node("Interface/Minimap")
	var player: Player = _main.get_node("Entities/Player")
	_put(_simulation, &"conveyor", Vector2i(66, 70), RIGHT)
	var splitter: PlacedBuilding = _put(_simulation, &"filter_splitter", Vector2i(67, 70))
	_put(_simulation, &"conveyor", Vector2i(68, 70), RIGHT)
	_put(_simulation, &"conveyor", Vector2i(67, 71), DOWN)
	player.move_to(Vector2(65.5, 68.5))
	await _wait(60)
	if _has_real_mouse():
		filter_panel.open(_simulation.belts.splitters[splitter.id])
	else:
		await _click_place(splitter)
	await _wait(3)
	_expect(filter_panel.visible and not minimap.visible and not panel.visible, "a click opens the filter splitter's window")
	_expect(filter_panel._note.text.begins_with("Choose up to 3 items"), filter_panel._note.text)
	var state: SplitterState = _simulation.belts.splitters[splitter.id]
	for item_id: StringName in [&"coal", &"iron_ore", &"wood"]:
		await _click_control(filter_panel._item_buttons[item_id])
	_expect(state.filter == ([&"coal", &"iron_ore", &"wood"] as Array[StringName]), "clicks choose 3 items")
	await _click_control(filter_panel._item_buttons[&"stone"])
	await _wait(2)
	_expect(state.filter.size() == 3 and not filter_panel._item_buttons[&"stone"].button_pressed, "but not 4")
	await _click_control(filter_panel._item_buttons[&"wood"])
	_expect(state.filter.size() == 2, "a second click takes one away")
	await _click_control(filter_panel._exits[UP])
	await _wait(2)
	_expect(state.exit == UP and filter_panel._note.text == FilterPanel.NO_EXIT, "an exit without a conveyor: %s" % filter_panel._note.text)
	await _click_control(filter_panel._exits[DOWN])
	await _wait(2)
	_expect(state.exit == DOWN and filter_panel._note.text == FilterPanel.READY, filter_panel._note.text)
	_expect((filter_panel.get_node("Panel") as Control).get_global_rect().end.y < 540.0, "its window is low enough")
	await _save_picture("filter")
	await _press(KEY_ESCAPE)
	_expect(not filter_panel.visible and not (_main.get_node("Interface/PauseMenu") as Control).visible, "Esc closes it, and doesn't pause")

	var generator: MachineState = _simulation.machines[_put(_simulation, &"generator", Vector2i(66, 66)).id]
	generator.input.add(&"coal", 20)
	var store: MachineState = _simulation.machines[_put(_simulation, &"storage", Vector2i(63, 66)).id]
	store.input.add(&"iron_ingot", 30)
	var smelter: MachineState = _simulation.machines[_put(_simulation, &"smelter", Vector2i(68, 65)).id]
	var sensor: MachineState = _simulation.machines[_put(_simulation, &"sensor", Vector2i(66, 68)).id]
	await _wait(5)
	if _has_real_mouse():
		panel._open(sensor)
	else:
		await _click_place(sensor.building)
	await _wait(3)
	var settings: MachineSettings = panel._settings_tab
	_expect(panel.visible and settings.visible and not filter_panel.visible, "a new sensor opens with its settings")
	var choose: Array[Node] = settings.find_children("", "Button", true, false).filter(func(button: Button) -> bool: return button.text == "Choose")
	await _click_control(choose[0])
	_expect(linker._panel.visible, linker._prompt.text)
	await _click_place(generator.building)
	await _click_control(settings.find_children("", "Button", true, false).filter(func(button: Button) -> bool: return button.text == "Choose")[0])
	await _click_place(store.building)
	await _wait(3)
	_expect(sensor.sensor.watched == store.building.id and panel.visible and not linker._panel.visible, "a click chooses the storage")
	for button: Button in settings.find_children("", "Button", true, false):
		if button.tooltip_text == "Iron ingot":
			await _click_control(button)
			break
	_expect(sensor.sensor.item_id == &"iron_ingot", "and one the item")
	choose = settings.find_children("", "Button", true, false).filter(func(button: Button) -> bool: return button.text == "Choose")
	await _click_control(choose[1])
	await _click_place(store.building)
	_expect(sensor.sensor.machines.is_empty(), "a storage can't be switched")
	await _click_place(smelter.building)
	await _click_place(generator.building)
	_expect(sensor.sensor.machines == ([smelter.building.id, generator.building.id] as Array[int]), "two clicks choose two machines")
	await _click_place(generator.building)
	await _wait(3)
	_expect(sensor.sensor.machines == ([smelter.building.id] as Array[int]) and panel.visible, "and a second one takes it away")
	await _save_picture("sensor_choosing")
	await _press(KEY_ESCAPE)
	_expect(panel.visible and not linker._panel.visible, "Esc only ends the choosing")
	for button: Button in settings.find_children("", "Button", true, false):
		if button.text == "-10":
			await _click_control(button)
	_expect(sensor.sensor.low == 10 and sensor.sensor.high == 40, "the buttons change the amounts: %d and %d" % [sensor.sensor.low, sensor.sensor.high])
	var bottom: float = (panel.get_node("Panel") as Control).get_global_rect().end.y
	_expect(bottom <= 648.0, "the settings fit: %d" % bottom)
	await _save_picture("sensor_settings")
	store.input.add(&"iron_ingot", 30)
	await _wait(10)
	_expect(not smelter.is_on, "it switched the smelter off")
	await _click_control(panel._settings_button)
	await _wait(3)
	_expect(panel._status.text == "Working" and panel._notes.text.contains("Storage: 60 iron ingot inside") and panel._notes.text.contains("0 of 1 machines on"), panel._notes.text)
	await _save_picture("sensor")
	panel._open(smelter)
	await _wait(3)
	_expect(panel._notes.text.contains("A sensor switches it on and off") and linker._sensor == null, "the smelter says so, too")
	panel.close()
	await _press(KEY_Y)
	await _wait(5)
	var scroll: ScrollContainer = _main.get_node("Interface/ResearchScreen").find_children("", "ScrollContainer", true, false)[0]
	scroll.scroll_vertical = 2000
	await _wait(3)
	await _save_picture("research_end")
	await _press(KEY_Y)
	_main.free()
	DirAccess.remove_absolute(GameSettings.path)


## In a window, the game asks where the real mouse is, so simulated clicks can't open
## a building.
func _has_real_mouse() -> bool:
	return DisplayServer.get_name() != "headless"


func _click_place(building: PlacedBuilding) -> void:
	await _wait(2)
	await _click((_main as Node2D).get_canvas_transform() * Grid.get_footprint_center(building.get_footprint()))


func _put(simulation: Simulation, id: StringName, tile: Vector2i, direction: int = 0) -> PlacedBuilding:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, direction)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
	return building


## Puts an item on a belt, if there is room.
func _feed(simulation: Simulation, belt: PlacedBuilding, item_id: StringName) -> bool:
	var state: BeltState = simulation.belts.belts[belt.id]
	if state.get_entry_position() <= 0 or state.items.size() >= state.capacity:
		return false
	state.items.append(BeltState.Item.new(item_id, state.get_entry_position(), belt.rotation))
	return true


func _count_kind(simulation: Simulation, item_id: StringName) -> int:
	var count: int = _count(simulation, item_id)
	for belt: BeltState in simulation.belts.belts.values():
		count += belt.items.filter(func(item: BeltState.Item) -> bool: return item.id == item_id).size()
	for splitter: SplitterState in simulation.belts.splitters.values():
		count += splitter.items.count(item_id)
	return count


## On belts, in splitters and in storages.
func _count_all(simulation: Simulation) -> int:
	var count: int = 0
	for machine: MachineState in simulation.machines.values():
		count += machine.input.get_total()
	for belt: BeltState in simulation.belts.belts.values():
		count += belt.items.size()
	for splitter: SplitterState in simulation.belts.splitters.values():
		count += splitter.items.size()
	return count


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()
