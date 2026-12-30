extends SceneTree
## Checks radiation, the detector, injuries, medicine, the radiation suit,
## hospitals and the other places, old pumps, their objectives, saves, and what
## the screen shows. In a window, a folder after `--` gets
## pictures.

const SAVE_PATH := "user://test_radiation.json"

var _failures: int = 0
var _main: Node
var _simulation: Simulation
## Creating worlds takes time, so all tests share one.
var _world: GeneratedWorld = GeneratedWorld.create(1)


func _initialize() -> void:
	_test_recipes()
	_test_sources()
	_test_rising()
	_test_suit()
	_test_effects()
	_test_injury()
	_test_medicine()
	_test_detector()
	_test_dying()
	_test_searches()
	_test_power_plant()
	_test_lab()
	_test_pump()
	_test_objectives()
	_test_saves()
	_test_place_saves()
	_test_old_saves()
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_recipes() -> void:
	var costs: Dictionary[StringName, Dictionary] = {
		&"detector": {&"circuit": 2, &"mechanical_component": 2}, &"bandage": {&"cloth": 2},
		&"radiation_suit": {&"cloth": 10, &"steel": 4, &"circuit": 2},
	}
	for maker: StringName in [&"workbench", &"assembler"]:
		for item_id: StringName in costs:
			var simulation := _create()
			simulation.free_building = true
			var machine: MachineState = _place(simulation, maker, Vector2i(4, 0))
			if maker == &"assembler":
				_place(simulation, &"generator", Vector2i(4, 4)).input.add(&"coal", 20)
			simulation.free_building = false
			var recipe: RecipeDefinition = null
			for candidate: RecipeDefinition in machine.definition.get_recipes():
				if candidate.outputs.has(item_id):
					recipe = candidate
			simulation.set_recipe(machine, recipe)
			for input: StringName in recipe.inputs:
				machine.input.add(input, recipe.inputs[input])
			_run_ticks(simulation, 105)
			_expect(recipe.inputs == costs[item_id] and machine.output.get_count(item_id) == 1, "the %s makes a %s from %s" % [maker, item_id, costs[item_id]])


## Full on a patch, and evenly less until its reach ends.
func _test_sources() -> void:
	var simulation := _create()
	var patch: Rect2i = _world.radiation[0]
	var middle: float = patch.get_center().y + 0.5
	for place: Vector2 in [Vector2(-0.5, 1.5), Vector2(0.0, 1.5), Vector2(1.0, 1.125), Vector2(2.0, 0.75), Vector2(3.0, 0.375), Vector2(4.0, 0.0), Vector2(6.0, 0.0)]:
		var rate: float = simulation.radiation.get_rate(Vector2(patch.position.x - place.x, middle))
		_expect(is_equal_approx(rate, place.y), "%.1f tiles from a patch: %.3f per second" % [place.x, rate])
	var barrels: PropData.Prop = _find_barrels(simulation)
	var beside := Vector2(barrels.tile) + Vector2(-1.0, 0.5)
	_expect(is_equal_approx(simulation.radiation.get_rate(beside), 1.0) and simulation.radiation.get_rate(beside - Vector2(1.0, 0.0)) == 0.0, "toxic barrels reach 2 tiles")
	simulation.props.remove(barrels)
	_expect(simulation.radiation.get_rate(beside) == 0.0, "but not once they are dismantled")
	_expect(simulation.radiation.get_rate(Vector2(_world.start_tile)) == 0.0, "nothing radiates at the start")


func _test_rising() -> void:
	var simulation := _create()
	_run_ticks(simulation, 20)
	_expect(not simulation.ailments.was_exposed and simulation.ailments.get_radiation() == 0.0, "none at first")
	_go_to_patch(simulation)
	_run_ticks(simulation, 200)
	_expect(absf(simulation.ailments.get_radiation() - 30.0) < 0.1 and simulation.ailments.was_exposed, "20 seconds on a patch: %.1f" % simulation.ailments.get_radiation())
	_go_home(simulation)
	_run_ticks(simulation, 300)
	_expect(absf(simulation.ailments.get_radiation() - 20.0) < 0.1, "falls by 10 in 30 seconds elsewhere: %.1f" % simulation.ailments.get_radiation())
	_run_ticks(simulation, 700)
	_expect(simulation.ailments.get_radiation() == 0.0 and simulation.ailments.was_exposed, "down to 0, and the player still knows about it")


func _test_suit() -> void:
	var simulation := _create()
	simulation.gear.has_wear = true
	simulation.player_inventory.add(&"radiation_suit", 1)
	_expect(simulation.gear.wear(&"radiation_suit") and simulation.gear.get_worn(&"body").item.gear.palette_row == 3, "the suit is worn on the body, with colors of its own")
	_go_to_patch(simulation)
	_run_ticks(simulation, 200)
	_expect(absf(simulation.ailments.get_radiation() - 6.0) < 0.1, "80%% less gets through: %.1f instead of 30" % simulation.ailments.get_radiation())
	_expect(simulation.gear.get_worn(&"body").uses == 0, "radiation doesn't wear it down")
	simulation.gear.get_worn(&"body").uses = 100
	_expect(is_equal_approx(simulation.gear.get_radiation_share(), 0.6), "worn out, it keeps off 40%")
	_expect(GearScreen.describe_effect(ItemCatalog.find(&"radiation_suit").gear) == "80% less radiation", "the gear screen says so")


func _test_effects() -> void:
	var gains: Array[float] = []
	for radiation: float in [50.0, 60.0]:
		var simulation := _create()
		simulation.ailments._change(int(radiation * Ailments.UNITS))
		simulation.survival.change(Survival.Need.HEALTH, -50.0)
		_run_ticks(simulation, 200)
		gains.append(simulation.survival.get_value(Survival.Need.HEALTH) - 50.0)
	_expect(absf(gains[1] / gains[0] - 0.5) < 0.01, "above 50, health recovers half as fast: %.2f and %.2f" % gains)
	var simulation := _create()
	var announced: Array[int] = [0]
	simulation.ailments.irradiated.connect(func() -> void: announced[0] += 1)
	_go_to_patch(simulation)
	_run_ticks(simulation, 666)
	_expect(not simulation.ailments.is_critical() and simulation.survival.get_value(Survival.Need.HEALTH) > 99.0, "no health is lost below 100")
	_run_ticks(simulation, 100)
	var health: float = simulation.survival.get_value(Survival.Need.HEALTH)
	_run_ticks(simulation, 120)
	_expect(simulation.ailments.is_critical() and absf(health - simulation.survival.get_value(Survival.Need.HEALTH) - 10.0) < 0.2, "at 100, it drains 10 health in 12 seconds")
	_expect(announced[0] == 1, "being irradiated is announced once")


func _test_injury() -> void:
	var simulation := _create()
	var speed: float = simulation.get_walk_speed()
	simulation.ailments.tick(0.0, 14.0)
	_expect(not simulation.ailments.is_injured, "14 health at once doesn't injure")
	simulation = _create()
	simulation.ailments.tick(0.0, 15.0)
	_expect(simulation.ailments.is_injured and is_equal_approx(simulation.get_walk_speed(), speed * 0.75), "15 do, and the player walks 25% slower")
	_run_ticks(simulation, 600)
	_expect(simulation.ailments.is_injured, "which doesn't heal by itself")
	simulation = _create()
	var barrels: PropData.Prop = _find_barrels(simulation)
	var beside := Vector2(barrels.tile) + Vector2(-1.0, 0.5)
	simulation.player_position = beside
	_run_ticks(simulation, 70)
	_expect(not simulation.ailments.is_injured, "7 seconds beside toxic barrels are fine")
	_run_ticks(simulation, 10)
	_expect(simulation.ailments.is_injured, "8 are not")
	simulation = _create()
	for index: int in 4:
		simulation.player_position = beside
		_run_ticks(simulation, 50)
		_go_home(simulation)
		_run_ticks(simulation, 31)
	_expect(not simulation.ailments.is_injured, "nor do small ones with pauses add up")
	simulation = _create()
	for need: Survival.Need in [Survival.Need.FOOD, Survival.Need.WATER]:
		simulation.survival.change(need, -100.0)
	_run_ticks(simulation, 600)
	_expect(not simulation.ailments.is_injured, "hunger and thirst don't injure")


func _test_medicine() -> void:
	var simulation := _create()
	var inventory: Inventory = simulation.player_inventory
	inventory.add(&"bandage", 2)
	inventory.add(&"rad_pills", 3)
	_expect(simulation.use_medicine() == null and inventory.get_total() == 5, "nothing is used without need")
	simulation.ailments.tick(0.0, 20.0)
	simulation.ailments._change(70 * Ailments.UNITS)
	_expect(simulation.use_medicine().id == &"bandage" and not simulation.ailments.is_injured and simulation.get_walk_speed() == 1.0, "a bandage first, and the player walks normally")
	_expect(simulation.use_medicine().id == &"rad_pills" and is_equal_approx(simulation.ailments.get_radiation(), 20.0), "pills remove 50")
	_expect(simulation.use_medicine().id == &"rad_pills" and simulation.ailments.get_radiation() == 0.0, "but not below 0")
	simulation.ailments._change(19 * Ailments.UNITS)
	_expect(simulation.use_medicine() == null and inventory.get_count(&"rad_pills") == 1 and inventory.get_count(&"bandage") == 1, "none are wasted below 20")


func _test_detector() -> void:
	var simulation := _create()
	_expect(not simulation.has_detector(), "no detector at first")
	simulation.player_inventory.add(&"detector", 1)
	_expect(simulation.has_detector(), "it works when it is carried")
	var patch: Rect2i = _world.radiation[0]
	var last: float = 0.0
	var is_rising: bool = true
	for distance: float in [15.0, 12.0, 8.0, 4.0, 1.0, 0.0]:
		var strength: float = simulation.radiation.get_signal(Vector2(patch.position.x - distance, patch.get_center().y), 12.0)
		is_rising = is_rising and strength > last
		last = strength
	_expect(is_rising and last == 1.0, "the signal grows towards a patch")
	_expect(simulation.radiation.get_signal(Vector2(_world.start_tile), 12.0) == 0.0, "nothing at the start")


func _test_dying() -> void:
	var simulation := _create()
	simulation.player_inventory.add(&"detector", 1)
	simulation.ailments.tick(0.0, 20.0)
	simulation.ailments._change(80 * Ailments.UNITS)
	# Whoever has food and water would recover a little in the same tick.
	for need: Survival.Need in [Survival.Need.FOOD, Survival.Need.WATER, Survival.Need.HEALTH]:
		simulation.survival.change(need, -100.0)
	_run_ticks(simulation, 1)
	_expect(not simulation.ailments.is_injured and simulation.ailments.get_radiation() == 0.0 and simulation.has_detector(), "dying cures both, and the only detector is kept")


func _test_searches() -> void:
	for id: StringName in [&"hospital", &"warehouse", &"lab", &"power_plant"]:
		var simulation := _create()
		var ruin: RuinData.Ruin = _go_to_ruin(simulation, id)
		var hits: Array[int] = [0]
		simulation.ruin_searched.connect(func(_ruin: RuinData.Ruin) -> void: hits[0] += 1)
		simulation.is_gathering = true
		var is_right: bool = true
		for index: int in 3:
			_run_ticks(simulation, 49)
			is_right = is_right and ruin.searches == index and not ruin.is_searched
			_run_ticks(simulation, 1)
			is_right = is_right and ruin.searches == index + 1
		_run_ticks(simulation, 100)
		_expect(is_right and hits[0] == 3 and ruin.is_searched, "%s: 3 searches of 5 seconds" % id)
		var found: Dictionary[StringName, int] = {}
		for item_id: StringName in simulation.player_inventory.get_item_ids():
			if simulation.player_inventory.get_count(item_id) > 0:
				found[item_id] = simulation.player_inventory.get_count(item_id)
		var is_paid: bool = found.size() == ruin.definition.items.size()
		for item_id: StringName in ruin.definition.items:
			is_paid = is_paid and found.get(item_id, 0) == 3 * ruin.definition.items[item_id]
		_expect(is_paid, "%s: %s in all" % [id, found])
		_expect(simulation.progress.get_count(ObjectiveProgress.SEARCHED_RUIN) == 1, "which count as one ruin")


## Three searches without a suit are possible, but the player feels them.
func _test_power_plant() -> void:
	for has_suit: bool in [false, true]:
		var simulation := _create()
		if has_suit:
			simulation.player_inventory.add(&"radiation_suit", 1)
			simulation.gear.wear(&"radiation_suit")
		var ruin: RuinData.Ruin = _go_to_ruin(simulation, &"power_plant")
		var edge := Vector2(ruin.tile) - Vector2(8.0, -1.5)
		_expect(simulation.radiation.get_rate(edge) == 0.0 and simulation.radiation.get_rate(edge + Vector2(1.0, 0.0)) > 0.0, "it reaches 8 tiles")
		simulation.is_gathering = true
		_run_ticks(simulation, 151)
		var radiation: float = simulation.ailments.get_radiation()
		_expect(ruin.is_searched and (radiation < 15.0 if has_suit else radiation > 30.0 and radiation < 60.0), "searching all of it: %.0f radiation %s a suit" % [radiation, "with" if has_suit else "without"])


func _test_lab() -> void:
	var simulation := _create()
	var found: Array[TechnologyDefinition] = []
	simulation.technology_found.connect(func(technology: TechnologyDefinition) -> void: found.append(technology))
	var first: TechnologyDefinition = TechnologyCatalog.get_all().filter(
		func(one: TechnologyDefinition) -> bool: return simulation.research.get_state(one) == Research.State.AVAILABLE)[0]
	_go_to_ruin(simulation, &"lab")
	simulation.is_gathering = true
	_run_ticks(simulation, 120)
	_expect(found.is_empty(), "nothing before the last search")
	_run_ticks(simulation, 40)
	_expect(found == [first] and simulation.research.is_done(first), "then one technology: %s" % first.display_name)
	simulation = _create()
	found.clear()
	simulation.technology_found.connect(func(technology: TechnologyDefinition) -> void: found.append(technology))
	var chosen: TechnologyDefinition = TechnologyCatalog.get_all().filter(
		func(one: TechnologyDefinition) -> bool: return simulation.research.get_state(one) == Research.State.AVAILABLE and one != first)[0]
	_expect(simulation.research.choose(chosen), "choosing %s" % chosen.display_name)
	var item_id: StringName = chosen.cost.keys()[0]
	simulation.research.get_items(chosen).add(item_id, 1)
	_go_to_ruin(simulation, &"lab")
	simulation.is_gathering = true
	_run_ticks(simulation, 151)
	_expect(found == [chosen] and simulation.research.current == null, "or the one being worked on: %s" % chosen.display_name)
	_expect(simulation.player_inventory.get_count(item_id) >= 1, "whose items come back")
	simulation = _create()
	found.clear()
	simulation.technology_found.connect(func(technology: TechnologyDefinition) -> void: found.append(technology))
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		simulation.research.mark_researched(technology)
	_go_to_ruin(simulation, &"lab")
	simulation.is_gathering = true
	_run_ticks(simulation, 151)
	_expect(found.is_empty() and simulation.player_inventory.get_count(&"circuit") == 6, "only circuits once everything is researched")


func _test_pump() -> void:
	var simulation := _create()
	var inventory: Inventory = simulation.player_inventory
	var pump: PropData.Prop = _go_to_pump(simulation)
	simulation.is_gathering = true
	inventory.add(&"mechanical_component", 4)
	inventory.add(&"steel", 1)
	_run_ticks(simulation, 100)
	_expect(simulation.props.get_at(pump.tile) == pump and not simulation.gathering.is_busy and inventory.get_total() == 5, "nothing happens without all parts")
	inventory.add(&"steel", 2)
	_run_ticks(simulation, 49)
	_expect(simulation.props.get_at(pump.tile) == pump, "nor in 4.9 seconds")
	_run_ticks(simulation, 1)
	var building: PlacedBuilding = simulation.buildings.get_at(pump.tile)
	_expect(building != null and simulation.props.get_at(pump.tile) == null and inventory.get_total() == 1, "4 components and 2 steel repair it")
	_expect(simulation.is_solid(pump.tile), "it is still solid")
	simulation.is_gathering = false
	var machine: MachineState = simulation.machines[building.id]
	var made: int = 0
	for index: int in 30:
		_run_ticks(simulation, 100)
		made += machine.output.get_count(&"water")
		machine.output.clear()
	_expect(made == 30, "%d untreated water in 5 minutes" % made)
	_run_ticks(simulation, 1500)
	_expect(machine.output.get_count(&"water") == 10, "it waits when it is full")
	simulation.remove_building(building.id)
	_expect(simulation.buildings.get_at(pump.tile) == building, "and can't be removed")
	_expect(not BuildingCatalog.get_all().has(building.definition), "nor built")
	var free := _create()
	free.free_building = true
	pump = _go_to_pump(free)
	free.is_gathering = true
	_run_ticks(free, 51)
	_expect(free.buildings.get_at(pump.tile) != null, "free building needs no parts")


func _test_objectives() -> void:
	var simulation := _create()
	var done: Array[StringName] = []
	simulation.progress.completed.connect(func(one: ObjectiveDefinition) -> void: done.append(one.id))
	var get_ids := func(one: Simulation) -> Array: return one.progress.get_objectives().map(func(objective: ObjectiveDefinition) -> StringName: return objective.id)
	var ids: Array[StringName] = [&"make_detector", &"search_hospital", &"repair_pump"]
	_expect(ids.all(func(id: StringName) -> bool: return get_ids.call(simulation).has(id)), "new worlds have three more objectives")
	_go_to_ruin(simulation, &"hospital")
	simulation.is_gathering = true
	_run_ticks(simulation, 51)
	_expect(done.has(&"search_hospital"), "search a hospital: once is enough")
	simulation.player_inventory.add(&"mechanical_component", 4)
	simulation.player_inventory.add(&"steel", 2)
	_go_to_pump(simulation)
	_run_ticks(simulation, 51)
	_expect(done.has(&"repair_pump"), "repair a pump")
	simulation.is_gathering = false
	_go_home(simulation)
	_expect(not done.has(&"make_detector"), "the detector is still to be made")
	simulation.free_building = true
	var workbench: MachineState = _place(simulation, &"workbench", Vector2i(4, 0))
	simulation.set_recipe(workbench, load("res://data/recipes/make_detector.tres"))
	workbench.input.add(&"circuit", 2)
	workbench.input.add(&"mechanical_component", 2)
	_run_ticks(simulation, 105)
	_expect(done.has(&"make_detector"), "make a detector")
	for world: WorldData in [WorldData.new(), GeneratedWorld.new(Vector2i(512, 512), 1, WorldData.DRESSED)]:
		var older := Simulation.new(world)
		_expect(not ids.any(func(id: StringName) -> bool: return get_ids.call(older).has(id)), "older worlds don't have them")
		SaveManager.save_game(simulation, SAVE_PATH)
		SaveManager.load_game(older, SAVE_PATH)
		_expect(ids.all(func(id: StringName) -> bool: return get_ids.call(older).has(id)), "until a new one is loaded over it")
	SaveManager.load_game(simulation, "res://tests/data/save_v25_generated.json")
	_expect(not ids.any(func(id: StringName) -> bool: return get_ids.call(simulation).has(id)), "and an older one loaded over a new one doesn't")


## A place searched once, one searched fully and a repaired pump.
func _test_place_saves() -> void:
	var simulation := _create()
	simulation.is_gathering = true
	var hospital: RuinData.Ruin = _go_to_ruin(simulation, &"hospital")
	_run_ticks(simulation, 51)
	var warehouse: RuinData.Ruin = _go_to_ruin(simulation, &"warehouse")
	_run_ticks(simulation, 152)
	simulation.player_inventory.add(&"steel", 9)
	var pump: PropData.Prop = _go_to_pump(simulation)
	_run_ticks(simulation, 251)
	simulation.is_gathering = false
	SaveManager.save_game(simulation, SAVE_PATH)
	for world: WorldData in [_world, WorldData.new()]:
		var loaded := Simulation.new(world)
		_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "places load over a game in world %d" % world.world_seed)
		_expect(loaded.ruins.get_at(hospital.tile).searches == 1 and loaded.ruins.get_at(warehouse.tile).is_searched, "with the searches")
		var building: PlacedBuilding = loaded.buildings.get_at(pump.tile)
		_expect(building != null and loaded.machines[building.id].output.get_count(&"water") >= 1, "and the pump, with its water")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	for damage: Variant in [null, -1.0, 0.5, "one"]:
		var contents: Dictionary = saved.duplicate(true)
		for entry: Dictionary in contents["ruins"]:
			entry["searches"] = damage
		_expect(not _create().load_dictionary(contents), "rejects %s searches" % damage)
	DirAccess.remove_absolute(SAVE_PATH)


func _test_saves() -> void:
	var simulation := _create()
	simulation.player_inventory.add(&"radiation_suit", 1)
	simulation.gear.wear(&"radiation_suit")
	_go_to_patch(simulation)
	_run_ticks(simulation, 333)
	simulation.ailments.tick(0.0, 16.0)
	SaveManager.save_game(simulation, SAVE_PATH)
	for world: WorldData in [_world, WorldData.new()]:
		var loaded := Simulation.new(world)
		_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "loads over a game in world %d" % world.world_seed)
		_expect(loaded.ailments.is_injured and loaded.radiation.get_rate(loaded.player_position) == 1.5, "with the injury and the same sources")
		_run_ticks(loaded, 50)
		var other := Simulation.new(_world)
		SaveManager.load_game(other, SAVE_PATH)
		_run_ticks(other, 50)
		_expect(_to_text(loaded) == _to_text(other), "and goes on the same way")
	var running := _create()
	var before: String = _to_text(running)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"no ailments": func(contents: Dictionary) -> void: contents.erase("ailments"),
		"radiation below 0": func(contents: Dictionary) -> void: contents["ailments"]["radiation"] = -1.0,
		"too much radiation": func(contents: Dictionary) -> void: contents["ailments"]["radiation"] = Ailments.FULL + 1.0,
		"no injury": func(contents: Dictionary) -> void: contents["ailments"].erase("is_injured"),
		"text": func(contents: Dictionary) -> void: contents["ailments"]["calm_ticks"] = "many",
	}
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_expect(not running.load_dictionary(contents) and _to_text(running) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(SAVE_PATH)


func _test_old_saves() -> void:
	for save: String in ["save_v4", "save_v12", "save_v18_generated", "save_v24_generated", "save_v25", "save_v25_generated"]:
		var simulation := _create()
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads" % save)
		var world: WorldData = simulation.world_data
		_expect(world.radiation.is_empty() and world.generator < WorldData.DANGEROUS, "in its own world, without radiation in the ground")
		_expect(not simulation.ailments.was_exposed and not simulation.ailments.is_injured, "and the player is well")
		_run_ticks(simulation, 20)
		var text: String = _to_text(simulation)
		SaveManager.save_game(simulation, SAVE_PATH)
		_expect(SaveManager.load_game(simulation, SAVE_PATH) == OK and _to_text(simulation) == text, "and stays so when saved again")
	var geared := _create()
	SaveManager.load_game(geared, "res://tests/data/save_v25.json")
	_expect(geared.gear.get_worn(&"body").item.id == &"work_suit" and geared.gear.has_wear, "version 25 keeps its gear")
	DirAccess.remove_absolute(SAVE_PATH)


func _test_in_game() -> void:
	GameSettings.path = "user://test_radiation.cfg"
	SaveSlots.folder = "user://test_radiation_saves"
	_main = MainMenu.create_game(_world, false, false)
	root.add_child(_main)
	await _wait(5)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	var player: Player = _main.get_node("Entities/Player")
	var hud: Hud = _main.get_node("Interface/Hud")
	var edge: RadiationEdge = _main.get_node("Interface/RadiationEdge")
	var clicks: DetectorClicks = _main.get_node("DetectorClicks")
	var panel: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	var minimap: MapView = _main.get_node("Interface/Minimap/%View")
	var has_spot := func() -> bool:
		return minimap._get_spots().any(func(spot: MapView.Spot) -> bool: return spot.kind == MapMarker.Kind.RADIATION)
	_expect(not hud._radiation.visible and not hud._injured.visible and not edge.visible, "nothing about radiation at first")
	var patch: Rect2i = _world.radiation[0]
	player.move_to(Vector2(patch.position.x - 7.0, patch.get_center().y + 0.5))
	await _wait(30)
	_expect(not has_spot.call() and clicks.count == 0 and not edge.visible, "without a detector, nothing warns outside of it")
	_simulation.player_inventory.add(&"detector", 1)
	await _wait(120)
	_expect(has_spot.call() and clicks.count > 0 and not hud._radiation.visible, "a detector clicks before the player enters, and shows it on the minimap")
	var slow: float = clicks.get_rate()
	await _take_picture("before")
	player.move_to(Vector2(patch.get_center()) + Vector2(0.5, 0.5))
	await _wait(60)
	_expect(clicks.get_rate() > 2.0 * slow, "faster inside: %.1f and %.1f per second" % [slow, clicks.get_rate()])
	_expect(edge.visible and hud._radiation.visible and panel._message == SurvivalPanel.RADIATION_WARNING, "the edges glow, and the bar and a warning appear")
	_simulation.player_inventory.remove(&"detector", 1)
	await _wait(5)
	_expect(edge.visible and clicks.get_rate() == 0.0 and not has_spot.call(), "without a detector the edges still glow")
	_simulation.ailments._change(60 * Ailments.UNITS)
	_simulation.ailments.tick(0.0, 20.0)
	await _wait(5)
	_expect(hud._injured.visible and hud._radiation_text.text.ends_with("irradiated"), "both are named: %s, %s" % [hud._injured_text.text, hud._radiation_text.text])
	_expect(panel._message == SurvivalPanel.INJURED_NOTICE, "with what to do about it")
	await _take_picture("inside")
	await _press(KEY_H)
	_expect(_simulation.ailments.is_injured and panel.build_bar._status.text.begins_with("No bandage"), "H says what is missing")
	_simulation.player_inventory.add(&"bandage", 1)
	_simulation.player_inventory.add(&"rad_pills", 1)
	await _press(KEY_H)
	_expect(not _simulation.ailments.is_injured and not hud._injured.visible, "H uses a bandage")
	await _press(KEY_H)
	_expect(_simulation.ailments.get_radiation() < 40.0 and _simulation.player_inventory.get_count(&"rad_pills") == 0, "and then pills")
	_simulation.player_inventory.add(&"radiation_suit", 1)
	_simulation.gear.wear(&"radiation_suit")
	(_main.get_node("Interface/GearScreen") as GearScreen).open()
	await _wait(5)
	await _take_picture("suit")
	(_main.get_node("Interface/GearScreen") as GearScreen).hide()
	await _test_places_in_game(player, panel)
	_main.free()
	DirAccess.remove_absolute(GameSettings.path)


func _test_places_in_game(player: Player, panel: SurvivalPanel) -> void:
	for id: StringName in [&"hospital", &"warehouse", &"lab", &"power_plant"]:
		var ruin: RuinData.Ruin = _find_ruin(_simulation, id)
		_simulation.survival.set_all(100)
		_simulation.ailments.clear()
		player.move_to(Vector2(ruin.get_footprint().end) + Vector2(0.4, -1.5))
		panel._notice_timer.stop()
		await _wait(30)
		_expect(panel._message == "Hold E to search the %s (1 of 3)." % ruin.definition.display_name.to_lower(), panel._message)
		await _take_picture(id)
	_simulation.survival.set_all(100)
	_simulation.ailments.clear()
	_simulation.player_inventory.clear()
	var pump: PropData.Prop = _find_pump(_simulation)
	player.move_to(Vector2(pump.tile) + Vector2(1.6, 0.5))
	await _wait(30)
	_expect(panel._message.contains("can be repaired with mechanical component x4, steel x2"), panel._message)
	await _take_picture("pump_broken")
	_simulation.player_inventory.add(&"mechanical_component", 4)
	_simulation.player_inventory.add(&"steel", 2)
	await _wait(10)
	_expect(panel._message == "Hold E to repair the old pump.", panel._message)
	Input.action_press("gather")
	await _wait(330)
	Input.action_release("gather")
	_expect(_simulation.buildings.get_at(pump.tile) != null and panel.build_bar._status.text == "The old pump works again", panel.build_bar._status.text)
	await _wait(60)
	await _take_picture("pump_on")
	var placer: BuildingPlacer = _main.find_children("*", "BuildingPlacer", true, false)[0]
	var building: PlacedBuilding = _simulation.buildings.get_at(pump.tile)
	_expect(placer.building_manager.get_building_at_point(Grid.get_footprint_center(building.get_footprint())) == building, "it is shown as a building")


func _take_picture(picture_name: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join("%s.png" % picture_name))


func _press(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await _wait(3)


func _create() -> Simulation:
	return Simulation.new(_world)


## Offset from the start.
func _place(simulation: Simulation, id: StringName, offset: Vector2i) -> MachineState:
	var definition: BuildingDefinition = BuildingCatalog.find(id)
	for shift: int in 6:
		var building: PlacedBuilding = simulation.place_building(definition, simulation.world_data.start_tile + offset + Vector2i(0, shift), 0)
		if building != null:
			return simulation.machines[building.id]
	return null


func _find_ruin(simulation: Simulation, id: StringName) -> RuinData.Ruin:
	return simulation.ruins.get_all().filter(func(ruin: RuinData.Ruin) -> bool: return ruin.definition.id == id)[0]


func _go_to_ruin(simulation: Simulation, id: StringName) -> RuinData.Ruin:
	var ruin: RuinData.Ruin = _find_ruin(simulation, id)
	simulation.player_position = Vector2(ruin.tile) + Vector2(-0.4, 1.5)
	return ruin


func _find_pump(simulation: Simulation) -> PropData.Prop:
	for tile: Vector2i in simulation.world_data.props:
		if PropCatalog.IDS[simulation.world_data.props[tile].x] == &"old_pump" and simulation.props.get_at(tile) != null:
			return simulation.props.get_at(tile)
	return null


func _go_to_pump(simulation: Simulation) -> PropData.Prop:
	var pump: PropData.Prop = _find_pump(simulation)
	simulation.player_position = Vector2(pump.tile) + Vector2(-0.4, 0.5)
	return pump


func _find_barrels(simulation: Simulation) -> PropData.Prop:
	for prop: PropData.Prop in simulation.props.get_harmful():
		if prop.definition.id == &"toxic_barrels":
			return prop
	return null


func _go_to_patch(simulation: Simulation) -> void:
	simulation.player_position = Vector2(_world.radiation[0].get_center())


func _go_home(simulation: Simulation) -> void:
	simulation.player_position = Vector2(_world.start_tile) + Vector2(0.5, 0.5)


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
