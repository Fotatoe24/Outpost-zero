extends SceneTree
## Checks copper, steel and the Assembler: recipes, limits per input, locks and
## saves. Then runs a circuit factory for an hour, from the drills on real
## patches to a storage, with wire and iron ingots sharing one conveyor.

const SAVE_PATH := "user://test_copper.json"
const RIGHT := 0
const DOWN := 1
const GENERATORS: Array[Vector2i] = [
	Vector2i(74, 10), Vector2i(74, 12), Vector2i(74, 14), Vector2i(74, 16), Vector2i(74, 18)
]
## Building, recipe, inputs, outputs, seconds and the technology it needs.
const RECIPES: Array[Array] = [
	[&"smelter", &"smelt_iron", {&"iron_ore": 1}, {&"iron_ingot": 1}, 10, &""],
	[&"smelter", &"smelt_copper", {&"copper_ore": 1}, {&"copper_ingot": 1}, 10, &"electronics"],
	[&"smelter", &"smelt_steel", {&"iron_ingot": 2, &"coal": 1}, {&"steel": 1}, 20, &"metallurgy"],
	[&"assembler", &"make_wire", {&"copper_ingot": 1}, {&"wire": 2}, 5, &""],
	[&"assembler", &"make_circuit", {&"wire": 3, &"iron_ingot": 1}, {&"circuit": 1}, 10, &""],
	[&"assembler", &"assemble_component", {&"iron_ingot": 2}, {&"mechanical_component": 1}, 5, &""],
]

var _failures: int = 0
var _world_data := WorldData.new()


func _initialize() -> void:
	_test_recipes()
	_test_locks()
	_test_limits()
	_test_old_limits_load()
	_test_saves()
	_test_old_save()
	_test_circuit_factory()
	print("%d failures" % _failures)
	quit(_failures)


func _test_recipes() -> void:
	var assembler: BuildingDefinition = BuildingCatalog.find(&"assembler")
	_expect(assembler.footprint == Vector2i(2, 2) and assembler.power_use_kw == 40 and assembler.working_frame_count == 4, "Assembler: 2x2, 40 kW, 4 frames")
	_expect(assembler.category == BuildingCatalog.find(&"smelter").category, "Assembler: in Production")
	for is_upgraded: bool in [false, true]:
		for expected: Array in RECIPES:
			if is_upgraded and expected[0] != &"smelter":
				continue
			var simulation := _create()
			var machine: MachineState = _place_powered(simulation, expected[0])
			if is_upgraded:
				simulation.upgrade_building(machine.building.id)
			simulation.set_recipe(machine, _find_recipe(expected[1]))
			for item_id: StringName in expected[2]:
				machine.input.add(item_id, expected[2][item_id] * 3)
			var ticks: int = expected[4] * (5 if is_upgraded else 10)
			_run_ticks(simulation, 3 * ticks - 1)
			var is_early: bool = machine.output.get_total() == 2 * _sum(expected[3])
			_run_ticks(simulation, 1)
			var made: Dictionary = {}
			for item_id: StringName in machine.output.get_item_ids():
				made[item_id] = machine.output.get_count(item_id)
			var wanted: Dictionary = {}
			for item_id: StringName in expected[3]:
				wanted[item_id] = 3 * expected[3][item_id]
			_expect(is_early and made == wanted and machine.input.get_total() == 0, "%s%s: 3 times in %d s, with nothing left: %s" % [expected[1], " upgraded" if is_upgraded else "", ticks * 3 / 10, made])


func _test_locks() -> void:
	var simulation := _create()
	simulation.free_building = false
	for expected: Array in RECIPES:
		var lock: TechnologyDefinition = simulation.get_recipe_lock(_find_recipe(expected[1]))
		_expect((lock.id if lock != null else &"") == expected[5], "%s: needs %s" % [expected[1], expected[5]])
	_expect(simulation.get_building_lock(BuildingCatalog.find(&"assembler")).id == &"electronics", "Assembler: needs electronics")
	simulation.free_building = true
	var smelter: MachineState = _place_powered(simulation, &"smelter")
	simulation.free_building = false
	for expected: Array in [[&"smelt_copper", &"electronics"], [&"smelt_steel", &"metallurgy"]]:
		var recipe: RecipeDefinition = _find_recipe(expected[0])
		simulation.set_recipe(smelter, recipe)
		_expect(smelter.recipe.id != expected[0], "%s: refused while locked" % expected[0])
		simulation.research.mark_researched(TechnologyCatalog.find(expected[1]))
		simulation.set_recipe(smelter, recipe)
		_expect(smelter.recipe == recipe, "%s: can be chosen after that" % expected[0])


## Belts and the player fill one input up, and the others must still fit.
func _test_limits() -> void:
	for expected: Array in [[&"smelter", &"smelt_steel", 10], [&"assembler", &"make_circuit", 12]]:
		var recipe: RecipeDefinition = _find_recipe(expected[1])
		for first: StringName in recipe.inputs:
			var simulation := _create()
			var machine: MachineState = _place(simulation, expected[0], Vector2i(61, 65))
			simulation.set_recipe(machine, recipe)
			for index: int in 50:
				if machine.accepts(first):
					machine.add_from_belt(first)
			_expect(machine.input.get_count(first) == expected[2], "%s: at most %d %s" % [expected[1], expected[2], first])
			for item_id: StringName in recipe.inputs:
				simulation.player_inventory.add(item_id, 50)
				simulation.insert_items(machine, item_id, 50)
				_expect(machine.input.get_count(item_id) == expected[2], "%s: then still %d %s" % [expected[1], expected[2], item_id])
			_expect(not machine.accepts(&"wood"), "%s: nothing it can't use" % expected[1])
	var generator: MachineState = _place(_create(), &"generator", Vector2i(61, 65))
	generator.input.add(&"coal", 15)
	_expect(generator.input.add(&"fuel", 50) == 5, "generator: coal and Fuel share its 20, because either will do")


## More than fits, from before a limit was lowered, must stay.
func _test_old_limits_load() -> void:
	var simulation := _create()
	var assembler: MachineState = _place(simulation, &"assembler", Vector2i(61, 65))
	simulation.set_recipe(assembler, _find_recipe(&"make_circuit"))
	_expect(assembler.input.read({"wire": 30.0, "iron_ingot": 2.0}) and assembler.input.get_count(&"wire") == 30, "a machine that holds too much loads")
	_expect(not assembler.accepts(&"wire") and assembler.accepts(&"iron_ingot"), "and takes no more of that")


func _test_saves() -> void:
	var simulation := _create()
	for index: int in RECIPES.size():
		var machine: MachineState = _place(simulation, RECIPES[index][0], Vector2i(58 + 3 * index, 66))
		simulation.set_recipe(machine, _find_recipe(RECIPES[index][1]))
		for item_id: StringName in RECIPES[index][2]:
			machine.input.add(item_id, 9)
	for tile: Vector2i in [Vector2i(60, 64), Vector2i(66, 64), Vector2i(72, 64), Vector2i(69, 69)]:
		_place(simulation, &"generator", tile).input.add(&"coal", 20)
	_run_ticks(simulation, 333)
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "a save with every recipe loads the same")
	_run_ticks(simulation, 400)
	_run_ticks(loaded, 400)
	_expect(_to_text(loaded) == _to_text(simulation), "and goes on the same")
	DirAccess.remove_absolute(SAVE_PATH)


## Written by version 14 from before there was copper: a normal and an upgraded
## smelter in the middle of a cycle, a generator with coal and Fuel, a storage on
## a copper patch where trees were cut, and Autonomous Industry started.
func _test_old_save() -> void:
	var path: String = "res://tests/data/save_v14.json"
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var simulation := _create()
	_expect(SaveManager.load_game(simulation, path) == OK, "version 14 loads")
	var smelters: Array[MachineState] = simulation.machines.values().filter(func(machine: MachineState) -> bool: return machine.definition.id == &"smelter")
	_expect(smelters.map(func(one: MachineState) -> int: return one.duration) == [100, 50], "smelters work as fast as before")
	var is_same: bool = true
	for entry: Dictionary in saved["machines"]:
		var machine: MachineState = simulation.machines[int(entry["id"])]
		is_same = is_same and (machine.is_storage() or machine.research != null or machine.progress == int(entry["progress"]))
		for item_id: String in entry["input"]:
			is_same = is_same and machine.input.get_count(item_id) == int(entry["input"][item_id])
	_expect(is_same, "with everything they held, as far as they were")
	_expect(smelters.all(func(one: MachineState) -> bool: return one.recipe.id == &"smelt_iron" and Diagnostics.get_cycles(one) >= 3.0), "they make iron, and their rates go on")
	_expect(simulation.research.current.id == &"autonomous_industry", "Autonomous Industry goes on without the new technologies")
	_expect(simulation.buildings.get_at(Vector2i(23, 37)).definition.id == &"storage", "the storage on the patch is still there")
	_expect(simulation.can_place(BuildingCatalog.find(&"drill"), Vector2i(25, 38)), "and a drill fits beside it")
	_run_ticks(simulation, 100)
	_expect(smelters[0].output.get_count(&"iron_ingot") >= 3 and _to_text(simulation).contains("smelt_iron"), "it runs on")


## 3 copper drills and 2 iron drills give 12 wire and 4 iron ingots per minute,
## just what 4 circuits need.
func _test_circuit_factory() -> void:
	var simulation := _create()
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(56, 5, 22, 30)):
		simulation.gatherables.clear(tile)
	for x: int in [60, 62, 64]:
		_place(simulation, &"drill", Vector2i(x, 9))
	_place_belts(simulation, [Vector2i(60, 11), Vector2i(62, 11), Vector2i(64, 11)], DOWN)
	_place_belts(simulation, _get_line(Vector2i(60, 12), Vector2i.RIGHT, 7), RIGHT)
	var copper: MachineState = _place(simulation, &"smelter", Vector2i(67, 12))
	simulation.set_recipe(copper, _find_recipe(&"smelt_copper"))
	_place_belts(simulation, [Vector2i(69, 12)], RIGHT)
	var wire: MachineState = _place(simulation, &"assembler", Vector2i(70, 12))
	for x: int in [62, 64]:
		_place(simulation, &"drill", Vector2i(x, 20))
	_place_belts(simulation, [Vector2i(62, 22), Vector2i(64, 22)], DOWN)
	_place_belts(simulation, _get_line(Vector2i(62, 23), Vector2i.RIGHT, 5), RIGHT)
	var iron: MachineState = _place(simulation, &"smelter", Vector2i(67, 23))
	_place_belts(simulation, [Vector2i(69, 23)], RIGHT)
	# The mixed one. The iron ingots join it on the way.
	_place_belts(simulation, _get_line(Vector2i(70, 14), Vector2i.DOWN, 13), DOWN)
	var circuits: MachineState = _place(simulation, &"assembler", Vector2i(70, 27))
	simulation.set_recipe(circuits, _find_recipe(&"make_circuit"))
	_place_belts(simulation, [Vector2i(70, 29)], DOWN)
	var storage: MachineState = _place(simulation, &"warehouse", Vector2i(70, 30))
	for tile: Vector2i in [Vector2i(63, 7), Vector2i(69, 10), Vector2i(72, 17), Vector2i(72, 25), Vector2i(68, 21), Vector2i(64, 18)]:
		_place(simulation, &"power_pole", tile)
	for tile: Vector2i in GENERATORS:
		_place(simulation, &"generator", tile)

	var start: Dictionary[StringName, int] = {}
	var is_right: bool = true
	var slowest: int = 100
	var most: Dictionary[StringName, int] = {&"wire": 0, &"iron_ingot": 0}
	var mixed: Dictionary[StringName, bool] = {}
	for minute: int in 60:
		var before: int = storage.input.get_count(&"circuit")
		for tile: Vector2i in GENERATORS:
			simulation.machines[simulation.buildings.get_at(tile).id].input.add(&"coal", 2 if minute > 0 else 6)
		for index: int in 600:
			simulation.tick()
			is_right = is_right and _is_every_item_there(simulation, start)
			for item_id: StringName in most:
				most[item_id] = maxi(most[item_id], circuits.input.get_count(item_id))
			for item: BeltState.Item in simulation.belts.belts[simulation.buildings.get_at(Vector2i(70, 26)).id].items:
				mixed[item.id] = true
		if minute >= 5:
			slowest = mini(slowest, storage.input.get_count(&"circuit") - before)
	var made: int = storage.input.get_count(&"circuit")
	_expect(mixed.size() == 2, "wire and iron ingots come on one conveyor")
	_expect(is_right, "every item is accounted for in every tick")
	_expect(made >= 230 and made <= 240, "%d circuits in an hour, of 240 at most" % made)
	_expect(slowest >= 3, "never fewer than %d per minute once it runs" % slowest)
	_expect(most[&"wire"] <= 12 and most[&"iron_ingot"] <= 12, "neither input goes over its limit: %s" % most)
	for machine: MachineState in [copper, wire, iron, circuits]:
		_expect(not Diagnostics.is_stopped(machine), "%s %s: still working" % [machine.definition.id, machine.recipe.id])


## What was made must be used up or still be somewhere. Drills and machines count
## what they make as progress.
func _is_every_item_there(simulation: Simulation, there: Dictionary[StringName, int]) -> bool:
	there.clear()
	for belt: BeltState in simulation.belts.belts.values():
		for item: BeltState.Item in belt.items:
			there[item.id] = there.get(item.id, 0) + 1
	for machine: MachineState in simulation.machines.values():
		for inventory: Inventory in [machine.input] if machine.is_storage() else [machine.input, machine.output]:
			for item_id: StringName in inventory.get_item_ids():
				there[item_id] = there.get(item_id, 0) + inventory.get_count(item_id)
	var made := func(item_id: StringName) -> int:
		return simulation.progress._counts.get(ObjectiveProgress.get_made_key(item_id), 0)
	return (
		there.get(&"circuit", 0) == made.call(&"circuit")
		and there.get(&"wire", 0) == made.call(&"wire") - 3 * made.call(&"circuit")
		and there.get(&"copper_ingot", 0) == made.call(&"copper_ingot") - made.call(&"wire") / 2
		and there.get(&"iron_ingot", 0) == made.call(&"iron_ingot") - made.call(&"circuit")
		and there.get(&"copper_ore", 0) == made.call(&"copper_ore") - made.call(&"copper_ingot")
		and there.get(&"iron_ore", 0) == made.call(&"iron_ore") - made.call(&"iron_ingot")
	)


func _find_recipe(id: StringName) -> RecipeDefinition:
	return load("res://data/recipes/%s.tres" % id)


func _sum(amounts: Dictionary) -> int:
	return amounts.values().reduce(func(total: int, amount: int) -> int: return total + amount, 0)


func _get_line(from: Vector2i, step: Vector2i, count: int) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for index: int in count:
		tiles.append(from + step * index)
	return tiles


func _place_belts(simulation: Simulation, tiles: Array[Vector2i], direction: int) -> void:
	for tile: Vector2i in tiles:
		if simulation.place_building(BuildingCatalog.find(&"conveyor"), tile, direction) == null:
			_expect(false, "conveyor fits at %s" % tile)


func _place_powered(simulation: Simulation, id: StringName) -> MachineState:
	_place(simulation, &"generator", Vector2i(64, 65)).input.add(&"coal", 20)
	return _place(simulation, id, Vector2i(61, 65))


## Null for buildings that aren't machines.
func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, 0)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
		return null
	return simulation.machines.get(building.id)


## Free building, and nothing in the way around the start.
func _create() -> Simulation:
	var simulation := Simulation.new(_world_data)
	simulation.free_building = true
	simulation.exploration.reveal(WorldData.START_TILE, 100)
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(55, 60, 25, 15)):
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
