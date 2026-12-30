extends SceneTree
## Checks vehicles: driving, the ground, solid things, getting out, fuel, cargo,
## enemies, what parts do, making, installing and repairing them, where wrecks are, saves, and what the screen shows. In a
## window, a folder after `--` gets pictures. With "rules" or "game" after it, only
## one half of the tests runs.

const FRAME := 1.0 / 60.0
## Wrecks are checked in this many worlds.
const SEEDS := 12
## In the older world, without anything on it.
const FIELD := Rect2i(74, 60, 34, 34)

var _failures: int = 0
var _save_path: String = "user://test_vehicles.json"
var _main: Node
var _simulation: Simulation
var _old_world := WorldData.new()
## Creating worlds takes time, so all tests share one.
var _world: GeneratedWorld = GeneratedWorld.create(1)


func _initialize() -> void:
	# Together they take minutes, so they can also run in two parts at once.
	if not OS.get_cmdline_user_args().has("rules"):
		await _test_in_game()
	if not OS.get_cmdline_user_args().has("game"):
		_test_rules()
	print("%d failures" % _failures)
	quit(_failures)


func _test_rules() -> void:
	_test_speed()
	_test_steering()
	_test_ground()
	_test_obstacles()
	_test_rough_driving()
	_test_getting_out()
	_test_entering()
	_test_fuel()
	_test_cold()
	_test_parts()
	_test_making_parts()
	_test_repairs()
	_test_objectives()
	_test_cargo()
	_test_enemies()
	_test_in_the_way()
	_test_interruptions()
	_test_wrecks()
	_test_saves()
	_test_old_saves()


func _test_speed() -> void:
	var simulation := _create()
	var walk: float = simulation.vehicles.settings.walk_tiles_per_second
	var player_speed: float = (Grid.screen_to_grid(Vector2(Player.SPEED, 0.0)) - Grid.screen_to_grid(Vector2.ZERO)).length()
	_expect(absf(walk - player_speed) < 0.01, "the walking speed is that of the player: %.3f tiles per second" % walk)
	for wanted: Array in [[&"quad", 2.5], [&"pickup", 2.0], [&"truck", 1.5]]:
		simulation = _create()
		var vehicle: Vehicle = _enter(simulation, wanted[0])
		_drive(simulation, 130, 1.0, 0.0)
		_expect(absf(vehicle.speed / walk - wanted[1]) < 0.01, "%s: %.2fx walking speed" % [wanted[0], vehicle.speed / walk])
		var from: Vector2 = vehicle.position
		var speed: float = vehicle.speed
		_drive(simulation, 30, 0.0, 0.0)
		_expect(vehicle.speed > 0.0 and vehicle.speed < speed, "%s: rolls on without the key, more slowly" % wanted[0])
		_drive(simulation, 40, -1.0, 0.0)
		_expect(vehicle.speed <= 0.0 and vehicle.position.x > from.x, "%s: brakes" % wanted[0])
		_drive(simulation, 90, -1.0, 0.0)
		_expect(absf(vehicle.speed / walk + wanted[1] * 0.4) < 0.01, "%s: and then goes back, at 40%%" % wanted[0])
		_expect(simulation.player_position == vehicle.position, "%s: the player is where it is" % wanted[0])


func _test_steering() -> void:
	var simulation := _create()
	var vehicle: Vehicle = _enter(simulation, &"quad")
	_drive(simulation, 60, 0.0, 1.0)
	_expect(vehicle.heading == 0.0, "it can't turn while it stands")
	var columns: Array[int] = []
	for index: int in 200:
		vehicle.position = Vector2(FIELD.get_center())
		_drive(simulation, 1, 1.0, 1.0)
		if columns.is_empty() or columns.back() != vehicle.get_column():
			columns.append(vehicle.get_column())
	_expect(columns.slice(0, 9) == [0, 1, 2, 3, 4, 5, 6, 7, 0], "D turns it clockwise through all 8 pictures: %s" % [columns])
	vehicle.speed = 0.0
	vehicle.heading = 0.0
	_drive(simulation, 30, -1.0, 1.0)
	_expect(vehicle.heading > PI, "going back, it turns the other way, like a car")
	for column: int in 8:
		vehicle.heading = column * PI / 4.0
		var on_screen: Vector2 = Grid.grid_to_screen(vehicle.get_direction()) - Grid.grid_to_screen(Vector2.ZERO)
		var seen: Vector2 = (on_screen / Player.ISOMETRIC_SCALE).normalized()
		_expect(seen.distance_to(Vector2.from_angle(column * TAU / 8.0)) < 0.001, "picture %d looks where it drives" % column)


func _test_ground() -> void:
	var simulation := Simulation.new(_world)
	var vehicle: Vehicle = simulation.vehicles.add(_get(&"quad"), Vector2.ZERO)
	var dirt: RegionDefinition = RegionCatalog.get_all()[RegionCatalog.find_index(&"dirt")]
	var ash: RegionDefinition = RegionCatalog.get_all()[RegionCatalog.find_index(&"ash")]
	var normal: float = vehicle.get_top_speed(dirt, false)
	_expect(is_equal_approx(vehicle.get_top_speed(dirt, true), normal * 1.25), "25% faster on roads")
	_expect(is_equal_approx(vehicle.get_top_speed(ash, false), normal), "good wheels are as fast in the ash")
	vehicle.set_part(Vehicle.WHEELS, 49.0)
	_expect(is_equal_approx(vehicle.get_top_speed(ash, false), normal * 0.5) and is_equal_approx(vehicle.get_top_speed(dirt, false), normal), "worn ones half as fast, but only there")
	# On a real road, too.
	for road: WorldDressing.Road in _world.dressing.roads:
		if road.is_x and road.to - road.from > 60:
			vehicle.set_part(Vehicle.WHEELS, 100.0)
			vehicle.position = Vector2(road.from + 10.5, road.across + 0.5)
			vehicle.heading = PI / 4.0
			vehicle.fuel = 10.0
			simulation.enter_vehicle(vehicle)
			var fastest: float = 0.0
			for index: int in 120:
				simulation.drive(FRAME, 1.0, 0.0)
				fastest = maxf(fastest, vehicle.speed)
			_expect(absf(fastest / normal - 1.25) < 0.01, "driving on a road: %.2fx" % (fastest / normal))
			return


## Into walls, conveyors and through a gate, from all directions.
func _test_obstacles() -> void:
	for id: StringName in [&"wall", &"conveyor", &"smelter"]:
		for kind: StringName in [&"quad", &"pickup", &"truck"]:
			var simulation := _create_field(_create())
			var middle: Vector2i = FIELD.get_center()
			var building: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(id), middle, 0)
			var is_apart: bool = true
			var is_stopped: bool = true
			for step: int in 16:
				var vehicle: Vehicle = _enter(simulation, kind)
				var angle: float = step * TAU / 16.0
				var center: Vector2 = Vector2(building.get_footprint().get_center()) if building.definition.footprint.x > 1 else Vector2(middle) + Vector2(0.5, 0.5)
				vehicle.position = center - Vector2.from_angle(angle) * 6.0
				vehicle.heading = angle + PI / 4.0
				for frame: int in 130:
					simulation.drive(FRAME, 1.0, 0.0)
					is_apart = is_apart and not vehicle.covers(building.get_footprint())
				# Straight at a flat side, there is no way past.
				if step % 4 == 0:
					is_stopped = is_stopped and vehicle.speed < 1.0
				var stuck: Vector2 = vehicle.position
				_drive(simulation, 60, -1.0, 0.0)
				is_apart = is_apart and vehicle.position.distance_to(stuck) > 1.0
				simulation.leave_vehicle()
				simulation.vehicles._all.clear()
			_expect(is_apart and is_stopped, "%s: a %s stops it from all sides, and it can go back" % [kind, id])
	var simulation := _create()
	var gate: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"gate"), FIELD.get_center(), 0)
	for shift: int in [-3, -2, -1, 1, 2, 3]:
		simulation.buildings.place(BuildingCatalog.find(&"wall"), FIELD.get_center() + Vector2i(0, shift), 0)
	var vehicle: Vehicle = _enter(simulation, &"quad")
	vehicle.position = Vector2(gate.tile) + Vector2(-5.0, 0.5)
	vehicle.heading = PI / 4.0
	_drive(simulation, 90, 1.0, 0.0)
	_expect(vehicle.position.x > gate.tile.x + 2.0, "a quad fits through a gate")
	var other: Vehicle = simulation.vehicles.add(_get(&"pickup"), vehicle.position + Vector2(6.0, 0.0))
	_drive(simulation, 90, 1.0, 0.0)
	_expect(vehicle.position.distance_to(other.position) >= 0.99, "vehicles don't drive over each other")


## At random, in a real world full of trees and props, and across a factory.
func _test_rough_driving() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for kind: StringName in [&"quad", &"pickup", &"truck"]:
		var simulation := Simulation.new(_world)
		simulation.vehicles.add_wrecks(_world)
		for index: int in 40:
			var tile: Vector2i = _world.start_tile + Vector2i(random.randi_range(-20, 20), random.randi_range(-20, 20))
			simulation.exploration.reveal(tile, 3)
			var definition: BuildingDefinition = BuildingCatalog.find([&"conveyor", &"storage", &"wall"][index % 3])
			if simulation.can_place(definition, tile):
				simulation.buildings.place(definition, tile, 0)
		var place: Vector2i = _world.start_tile
		while not simulation.vehicles._is_free_around(_world, place):
			place = _world.start_tile + Vector2i(random.randi_range(-20, 20), random.randi_range(-20, 20))
		var vehicle: Vehicle = simulation.vehicles.add(_get(kind), Vector2(place) + Vector2(0.5, 0.5))
		var is_free: bool = true
		var are_exits_free: bool = true
		var way: float = 0.0
		var throttle: float = 1.0
		var steering: float = 0.0
		simulation.enter_vehicle(vehicle)
		for frame: int in 20000:
			if frame % 25 == 0:
				throttle = 1.0 if random.randf() < 0.75 else -1.0
				steering = random.randi_range(-1, 1)
				vehicle.fuel = 5.0
			var before: Vector2 = vehicle.position
			simulation.drive(FRAME, throttle, steering)
			way += before.distance_to(vehicle.position)
			for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(vehicle.get_tile(), Vector2i.ONE).grow(1)):
				# Positions are rounded a little.
				var near: Vector2 = vehicle.position.clamp(Vector2(tile), Vector2(tile + Vector2i.ONE))
				if vehicle.position.distance_to(near) < vehicle.definition.radius - 0.001 and simulation.path_finder.is_closed_to_vehicles(tile):
					is_free = false
			if frame % 50 == 0:
				are_exits_free = are_exits_free and _is_free_for_player(simulation, simulation.vehicles.get_exit())
		_expect(is_free and way > minf(500.0, 250.0 * vehicle.definition.speed), "%s: %d tiles at random, and never on anything solid" % [kind, way])
		_expect(are_exits_free, "%s: the player could always get out" % kind)


## Between walls on all sides, the player gets out where the vehicle is.
func _test_getting_out() -> void:
	var simulation := _create()
	var vehicle: Vehicle = _enter(simulation, &"quad")
	vehicle.heading = PI / 4.0
	simulation.leave_vehicle()
	_expect(simulation.vehicles.driven == null and absf(simulation.player_position.distance_to(vehicle.position) - 0.75) < 0.01, "beside it")
	_expect(simulation.get_vehicle_to_enter() == vehicle, "from where E gets in again")
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(vehicle.get_tile(), Vector2i.ONE).grow(1)):
		if tile != vehicle.get_tile():
			simulation.buildings.place(BuildingCatalog.find(&"wall"), tile, 0)
	vehicle.position = Vector2(vehicle.get_tile()) + Vector2(0.5, 0.5)
	simulation.enter_vehicle(vehicle)
	_drive(simulation, 60, 1.0, 1.0)
	simulation.leave_vehicle()
	_expect(simulation.player_position.floor() == vehicle.position.floor() and _is_free_for_player(simulation, simulation.player_position), "walled in, where it stands, and never behind the wall")


func _test_entering() -> void:
	var simulation := _create()
	var vehicle: Vehicle = simulation.vehicles.add(_get(&"quad"), Vector2(FIELD.get_center()))
	simulation.player_position = vehicle.position + Vector2(1.3, 0.0)
	_expect(simulation.get_vehicle_to_enter() == null, "not from 0.9 tiles away")
	simulation.player_position = vehicle.position + Vector2(1.1, 0.0)
	_expect(simulation.get_vehicle_to_enter() == vehicle, "but from 0.7")
	vehicle.set_part(Vehicle.TANK, -1.0)
	_expect(vehicle.is_wreck() and not simulation.enter_vehicle(vehicle) and simulation.vehicles.driven == null, "a wreck can't be driven")
	vehicle.set_part(Vehicle.TANK, 100.0)
	simulation.is_gathering = true
	_expect(simulation.enter_vehicle(vehicle) and not simulation.is_gathering, "getting in stops gathering")
	simulation.is_gathering = false
	simulation.tick()
	simulation.leave_vehicle()
	simulation.is_gathering = true
	simulation.tick()
	_expect(simulation._is_key_spent, "holding E after getting out gathers nothing")
	simulation.is_gathering = false
	simulation.tick()
	_expect(not simulation._is_key_spent, "until it is released")


func _test_fuel() -> void:
	var simulation := _create()
	var problems: Array[Vehicles.Problem] = []
	simulation.vehicles.refused.connect(func(problem: Vehicles.Problem) -> void: problems.append(problem))
	var vehicle: Vehicle = _enter(simulation, &"quad")
	vehicle.fuel = 0.0
	_drive(simulation, 30, 1.0, 0.0)
	_expect(vehicle.speed == 0.0 and problems == [Vehicles.Problem.NO_FUEL], "nothing moves without fuel, and it says so once per second")
	simulation.player_inventory.add(&"fuel", 14)
	_expect(simulation.vehicles.refuel(vehicle, simulation.player_inventory, 3) == 3 and vehicle.fuel == 3.0, "3 Fuel by hand")
	vehicle.fuel = 2.5
	_expect(simulation.vehicles.refuel(vehicle, simulation.player_inventory, 99) == 7 and simulation.player_inventory.get_count(&"fuel") == 4, "only whole ones, as many as fit")
	_drive(simulation, 60, 0.0, 0.0)
	_expect(vehicle.fuel == 9.5, "none is burned while it stands")
	var way: float = 0.0
	vehicle.fuel = 1.0
	for index: int in 600:
		var before: Vector2 = vehicle.position
		_drive(simulation, 1, 1.0, 0.0)
		way += before.distance_to(vehicle.position)
		vehicle.position = Vector2(FIELD.get_center())
	_expect(vehicle.fuel == 0.0 and vehicle.speed == 0.0 and way > 50.0 and way < 62.0, "1 Fuel lasts 50 tiles, and then it rolls to a stop: %.1f" % way)
	_expect(problems.back() == Vehicles.Problem.NO_FUEL, "which it says")
	simulation.leave_vehicle()
	_expect(simulation.vehicles.driven == null, "getting out works without fuel")


func _test_cold() -> void:
	var simulation := _create()
	var vehicle: Vehicle = _enter(simulation, &"quad")
	vehicle.set_part(Vehicle.BATTERY, 10.0)
	_expect(vehicle.get_start_chance(false) == 1.0 and is_equal_approx(vehicle.get_start_chance(true), 0.36), "an old battery starts 36% of the time in the cold")
	var refusals: Array[int] = [0]
	simulation.vehicles.refused.connect(func(_problem: Vehicles.Problem) -> void: refusals[0] += 1)
	var region: RegionDefinition = simulation.get_region()
	var most_tries: int = 0
	for start: int in 200:
		var tries: int = 0
		while not simulation.vehicles._is_running and tries < 100:
			simulation.clock.ticks += 10
			simulation.vehicles.drive(1.0, 1.0, 0.0, region, true)
			tries += 1
		most_tries = maxi(most_tries, tries)
		simulation.vehicles.enter(vehicle)
		vehicle.position = Vector2(FIELD.get_center())
		vehicle.fuel = 10.0
	var share: float = 200.0 / (200.0 + refusals[0])
	_expect(share > 0.27 and share < 0.45 and most_tries < 30, "%.0f%% of tries, and it always starts in the end" % (share * 100.0))
	refusals[0] = 0
	vehicle.set_part(Vehicle.BATTERY, 50.0)
	for start: int in 50:
		simulation.clock.ticks += 10
		simulation.vehicles.drive(FRAME, 1.0, 0.0, region, true)
		simulation.vehicles.enter(vehicle)
	_expect(refusals[0] == 0, "a good one always does")


func _test_parts() -> void:
	var simulation := _create()
	var vehicle: Vehicle = simulation.vehicles.add(_get(&"quad"), Vector2(FIELD.get_center()))
	var region: RegionDefinition = simulation.get_region()
	var speed: float = vehicle.get_top_speed(region, false)
	var use: float = vehicle.get_fuel_use()
	vehicle.set_part(Vehicle.ENGINE, 0.0)
	_expect(is_equal_approx(vehicle.get_top_speed(region, false), speed * 0.5), "a worn out engine is half as fast")
	vehicle.set_part(Vehicle.TANK, 50.0)
	_expect(is_equal_approx(vehicle.get_fuel_use(), use * 1.5), "a leaking tank burns more")
	vehicle.set_part(Vehicle.BODY, 0.0)
	_expect(is_equal_approx(vehicle.cargo.most_kg, 20.0), "a broken body carries half")
	_expect(not vehicle.is_wreck(), "but it still drives with all of them at 0")
	for part: VehiclePart in simulation.vehicles.settings.parts:
		vehicle.set_part(part.id, -1.0)
		_expect(vehicle.is_wreck() and vehicle.get_missing_parts() == [part], "not without the %s" % part.id)
		vehicle.set_part(part.id, 100.0)


func _test_making_parts() -> void:
	var costs: Dictionary[StringName, Dictionary] = {
		&"engine": {&"steel": 6, &"mechanical_component": 4}, &"battery": {&"wire": 4, &"circuit": 2},
		&"wheels": {&"scrap": 6, &"steel": 3}, &"tank": {&"steel": 5}, &"body": {&"scrap": 10, &"steel": 4},
	}
	var mechanics: TechnologyDefinition = TechnologyCatalog.find(&"mechanics")
	_expect(mechanics.cost.recursive_equal({&"steel": 40, &"mechanical_component": 15}, 1), "Mechanics costs 40 steel and 15 components")
	for part: VehiclePart in (load("res://data/vehicles.tres") as VehicleSettings).parts:
		var simulation := _create()
		simulation.free_building = true
		simulation.exploration.reveal(FIELD.get_center(), 12)
		var assembler: MachineState = simulation.machines[simulation.place_building(BuildingCatalog.find(&"assembler"), FIELD.get_center(), 0).id]
		simulation.machines[simulation.place_building(BuildingCatalog.find(&"generator"), FIELD.get_center() + Vector2i(3, 0), 0).id].input.add(&"coal", 20)
		simulation.free_building = false
		_expect(part.recipe.inputs.recursive_equal(costs[part.id], 1) and simulation.get_recipe_lock(part.recipe) == mechanics, "%s: made from %s, after Mechanics" % [part.id, costs[part.id]])
		simulation.set_recipe(assembler, part.recipe)
		_expect(assembler.recipe != part.recipe, "%s: not before" % part.id)
		simulation.research.mark_researched(mechanics)
		simulation.set_recipe(assembler, part.recipe)
		for item_id: StringName in part.recipe.inputs:
			assembler.input.add(item_id, part.recipe.inputs[item_id])
		for index: int in 210:
			simulation.tick()
		_expect(assembler.output.get_count(part.item.id) == 1 and assembler.input.get_total() == 0, "%s: the Assembler makes one" % part.id)


func _test_repairs() -> void:
	var simulation := _create()
	var inventory: Inventory = simulation.player_inventory
	var settings: VehicleSettings = simulation.vehicles.settings
	var vehicle: Vehicle = simulation.vehicles.add(_get(&"pickup"), Vector2(FIELD.get_center()))
	simulation.player_position = vehicle.position + Vector2(1.0, 0.0)
	var engine: VehiclePart = settings.find_part(&"engine")
	var body: VehiclePart = settings.find_part(&"body")
	_expect(vehicle.get_repair_cost(engine).is_empty() and not simulation.repair_part(vehicle, engine), "a good part needs nothing")
	for expected: Array in [[0.0, 3, 2], [50.0, 2, 1], [99.0, 1, 1]]:
		vehicle.set_part(&"engine", expected[0])
		_expect(vehicle.get_repair_cost(engine) == ({&"steel": expected[1], &"mechanical_component": expected[2]} as Dictionary[StringName, int]), "an engine at %d%%: %s" % [expected[0], vehicle.get_repair_cost(engine)])
	vehicle.set_part(&"engine", 0.0)
	inventory.add(&"steel", 4)
	inventory.add(&"mechanical_component", 1)
	_expect(not simulation.repair_part(vehicle, engine) and inventory.get_total() == 5, "nothing is taken if something is missing")
	inventory.add(&"mechanical_component", 1)
	simulation.player_position = vehicle.position + Vector2(4.0, 0.0)
	_expect(not simulation.repair_part(vehicle, engine), "nor from too far away")
	simulation.player_position = vehicle.position + Vector2(1.0, 0.0)
	_expect(simulation.repair_part(vehicle, engine) and vehicle.get_condition(&"engine") == 100.0 and inventory.get_total() == 1, "then it is as good as new")
	vehicle.set_part(&"body", -1.0)
	_expect(vehicle.get_repair_cost(body).is_empty() and not simulation.install_part(vehicle, body), "a missing part must be made")
	inventory.add(&"body_panel", 2)
	_expect(simulation.install_part(vehicle, body) and inventory.get_count(&"body_panel") == 1 and vehicle.cargo.most_kg == 200.0, "and is then installed")
	_expect(not simulation.install_part(vehicle, body) and inventory.get_count(&"body_panel") == 1, "but not twice")
	simulation.free_building = true
	vehicle.set_part(&"tank", -1.0)
	_expect(simulation.install_part(vehicle, settings.find_part(&"tank")), "free building needs no parts")


func _test_objectives() -> void:
	var simulation := _create()
	var get_ids := func(one: Simulation) -> Array: return one.progress.get_objectives().map(func(objective: ObjectiveDefinition) -> StringName: return objective.id)
	_expect(not get_ids.call(simulation).has(&"repair_vehicle"), "no objectives without vehicles")
	var vehicle: Vehicle = simulation.vehicles.add(_get(&"quad"), Vector2(FIELD.get_center()))
	_expect(get_ids.call(simulation).has(&"repair_vehicle") and get_ids.call(simulation).has(&"drive_vehicle"), "two with them")
	var done: Array[StringName] = []
	simulation.progress.completed.connect(func(one: ObjectiveDefinition) -> void: done.append(one.id))
	vehicle.set_part(&"tank", -1.0)
	vehicle.set_part(&"body", -1.0)
	simulation.player_position = vehicle.position
	simulation.player_inventory.add(&"fuel_tank", 1)
	simulation.player_inventory.add(&"body_panel", 1)
	simulation.install_part(vehicle, simulation.vehicles.settings.find_part(&"tank"))
	_expect(done.is_empty(), "one of two missing parts isn't enough")
	simulation.install_part(vehicle, simulation.vehicles.settings.find_part(&"body"))
	_expect(done == [&"repair_vehicle"], "the last one repairs it")
	vehicle.fuel = 10.0
	simulation.enter_vehicle(vehicle)
	var way: float = 0.0
	while way < 199.0:
		var before: Vector2 = vehicle.position
		_drive(simulation, 1, 1.0, 0.0)
		way += before.distance_to(vehicle.position)
		vehicle.position = Vector2(FIELD.get_center())
	_expect(done.size() == 1, "%.0f tiles aren't enough" % way)
	_drive(simulation, 15, 1.0, 0.0)
	_expect(done == [&"repair_vehicle", &"drive_vehicle"], "200 are")
	var loaded := _create()
	SaveManager.load_game(loaded, "res://tests/data/save_v26.json")
	_expect(get_ids.call(loaded).has(&"repair_vehicle"), "older saves have both, too")


func _test_cargo() -> void:
	var simulation := _create()
	for wanted: Array in [[&"quad", 40.0], [&"pickup", 200.0], [&"truck", 600.0]]:
		var vehicle: Vehicle = simulation.vehicles.add(_get(wanted[0]), Vector2(FIELD.get_center()))
		var inventory: Inventory = simulation.player_inventory
		inventory.clear()
		inventory.add(&"steel", 1000)
		inventory.add(&"wood", 1000)
		inventory.move_to(vehicle.cargo, &"steel", 5)
		inventory.move_all_to(vehicle.cargo)
		var weight: float = vehicle.cargo.get_weight()
		var least: float = minf(ItemCatalog.find(&"steel").weight, ItemCatalog.find(&"wood").weight)
		_expect(weight <= wanted[1] + 0.001 and weight > wanted[1] - least - 0.001, "%s: %.1f of %d kg" % [wanted[0], weight, wanted[1]])
		_expect(inventory.get_total() + vehicle.cargo.get_total() == 2000, "%s: nothing is lost" % wanted[0])
		_expect(not vehicle.cargo.has_space_for_item(&"steel"), "%s: full" % wanted[0])
		vehicle.set_part(Vehicle.BODY, 0.0)
		_expect(vehicle.cargo.get_weight() == weight and vehicle.cargo.add(&"wood", 1) == 0, "%s: what is inside stays if the body breaks" % wanted[0])
		vehicle.cargo.move_all_to(inventory)
		_expect(inventory.get_total() == 2000 and vehicle.cargo.get_total() == 0, "%s: and all comes out" % wanted[0])


func _test_enemies() -> void:
	var simulation := _create()
	simulation.combat.set_difficulty(&"normal")
	var vehicle: Vehicle = _enter(simulation, &"quad")
	vehicle.heading = PI / 4.0
	vehicle.position = Vector2(FIELD.position) + Vector2(4.5, 8.5)
	var mite: Enemy = _add_enemy(simulation, &"mite", vehicle.position + Vector2(8.0, 0.0))
	var drone: Enemy = _add_enemy(simulation, &"drone", vehicle.position + Vector2(10.0, 0.0))
	var health: int = mite.health
	_drive(simulation, 90, 1.0, 0.0)
	_expect(mite.health == health - 20, "driving over a mite takes 20 health, once: %d" % mite.health)
	_expect(vehicle.get_condition(Vehicle.BODY) == 99.0, "and 1% of the body")
	_expect(drone.health == drone.definition.health, "drones fly over it")
	vehicle.speed = 0.0
	vehicle.position = mite.position - Vector2(0.75, 0.0)
	_drive(simulation, 5, 1.0, 0.0)
	_expect(mite.health == health - 20, "touching one slowly does nothing")
	vehicle.position = mite.position - Vector2(4.0, 0.0)
	_drive(simulation, 90, 1.0, 0.0)
	_expect(not simulation.combat.enemies.has(mite) and vehicle.get_condition(Vehicle.BODY) == 98.0, "the second time it is gone")


func _test_in_the_way() -> void:
	var simulation := _create()
	var vehicle: Vehicle = simulation.vehicles.add(_get(&"pickup"), Vector2(FIELD.get_center()) + Vector2(0.5, 0.5))
	simulation.free_building = true
	simulation.exploration.reveal(vehicle.get_tile(), 8)
	simulation.player_position = vehicle.position + Vector2(6.0, 0.0)
	_expect(simulation.place_building(BuildingCatalog.find(&"wall"), vehicle.get_tile(), 0) == null, "nothing can be built on a vehicle")
	_expect(simulation.place_building(BuildingCatalog.find(&"conveyor"), vehicle.get_tile() + Vector2i(1, 0), 0) == null, "also not on its side")
	_expect(simulation.place_building(BuildingCatalog.find(&"wall"), vehicle.get_tile() + Vector2i(2, 0), 0) != null, "but beside it")
	_expect(simulation._is_anyone_on(vehicle.get_tile()), "nothing grows under it")


## Dying, setting out for another shelter and another world.
func _test_interruptions() -> void:
	var simulation := _create()
	var vehicle: Vehicle = _enter(simulation, &"quad")
	for need: Survival.Need in [Survival.Need.FOOD, Survival.Need.WATER, Survival.Need.HEALTH]:
		simulation.survival.change(need, -100.0)
	simulation.tick()
	_expect(simulation.vehicles.driven == null and simulation.player_position.distance_to(vehicle.position) > 5.0 and simulation.vehicles.get_all().has(vehicle), "dying leaves it where it is")
	simulation = _create()
	simulation.free_building = true
	simulation.exploration.reveal(FIELD.get_center(), 30)
	var near: PlacedBuilding = simulation.place_building(BuildingCatalog.find(&"shelter"), FIELD.position + Vector2i(4, 4), 0)
	var far: PlacedBuilding = simulation.place_building(BuildingCatalog.find(&"shelter"), FIELD.position + Vector2i(26, 26), 0)
	vehicle = _enter(simulation, &"quad")
	vehicle.position = Vector2(near.get_footprint().end) + Vector2(1.0, 1.0)
	simulation.player_position = vehicle.position
	_expect(simulation.start_travel(far) and simulation.vehicles.driven == null, "a trip starts without it")
	var stays: Vector2 = vehicle.position
	for index: int in 1200:
		simulation.tick()
	_expect(not simulation.is_travelling() and vehicle.position == stays, "and it stays")


func _test_wrecks() -> void:
	var texts: Array[String] = []
	for world_seed: int in range(1, SEEDS + 1):
		var world: GeneratedWorld = _world if world_seed == 1 else GeneratedWorld.create(world_seed)
		var simulation := Simulation.new(world)
		simulation.vehicles.add_wrecks(world)
		var all: Array[Vehicle] = simulation.vehicles.get_all()
		var kinds: Dictionary[StringName, int] = {}
		var is_right: bool = true
		var nearest: float = INF
		for vehicle: Vehicle in all:
			kinds[vehicle.definition.id] = kinds.get(vehicle.definition.id, 0) + 1
			if vehicle.definition.id == &"quad":
				nearest = minf(nearest, vehicle.position.distance_to(world.start_tile))
			if vehicle.definition.id == &"truck":
				is_right = is_right and vehicle.position.distance_to(world.start_tile) >= 149.0
			is_right = is_right and _is_wreck_right(vehicle)
			var is_beside_road: bool = Grid.get_footprint_tiles(Rect2i(vehicle.get_tile(), Vector2i.ONE).grow(3)).any(world.dressing.was_road)
			is_right = is_right and is_beside_road and not world.has_road(vehicle.get_tile())
			for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(vehicle.get_tile(), Vector2i.ONE).grow(1)):
				is_right = is_right and not simulation.is_solid(tile)
			is_right = is_right and all.all(func(other: Vehicle) -> bool: return other == vehicle or other.position.distance_to(vehicle.position) > 15.0)
		_expect(is_right and kinds == ({&"quad": 6, &"pickup": 5, &"truck": 3} as Dictionary[StringName, int]) and nearest <= 60.0, "seed %d: %s beside roads, the first quad %.0f tiles away" % [world_seed, kinds, nearest])
		texts.append(JSON.stringify(simulation.vehicles.to_dictionary()))
		if world_seed == 1:
			var again := Simulation.new(world)
			again.vehicles.add_wrecks(world)
			_expect(JSON.stringify(again.vehicles.to_dictionary()) == texts[0], "the same ones every time")
	_expect(texts[0] != texts[1], "and others for another seed")


func _is_wreck_right(vehicle: Vehicle) -> bool:
	var missing: int = vehicle.get_missing_parts().size()
	return missing >= 2 and missing <= 3 and vehicle.fuel == 0.0 and vehicle.cargo.get_total() == 0 and vehicle.parts.values().all(
		func(condition: float) -> bool: return condition >= 20.0 and condition <= 70.0)


func _test_saves() -> void:
	var simulation := Simulation.new(_world)
	simulation.vehicles.add_wrecks(_world)
	var place := Vector2(simulation.find_free_tile(Vector2(_world.start_tile))) + Vector2(0.5, 0.5)
	var vehicle: Vehicle = simulation.vehicles.add(_get(&"pickup"), place)
	vehicle.fuel = 12.0
	vehicle.has_lights = true
	vehicle.cargo.add(&"steel", 7)
	vehicle.cargo.add(&"axe_iron", 1)
	vehicle.set_part(Vehicle.BODY, 41.5)
	simulation.enter_vehicle(vehicle)
	_drive(simulation, 47, 1.0, 1.0)
	SaveManager.save_game(simulation, _save_path)
	for world: WorldData in [_world, _old_world]:
		var loaded := Simulation.new(world)
		if world == _old_world:
			loaded.vehicles.add(_get(&"quad"), Vector2(20.0, 20.0))
		_expect(SaveManager.load_game(loaded, _save_path) == OK and _to_text(loaded) == _to_text(simulation), "loads over a game in world %d" % world.world_seed)
		var driven: Vehicle = loaded.vehicles.driven
		_expect(driven != null and driven.cargo.get_count(&"steel") == 7 and driven.has_lights and driven.get_condition(Vehicle.BODY) == 41.5, "with cargo, lights and parts, and the player in it")
		_expect(driven.position.is_equal_approx(vehicle.position) and loaded.player_position == driven.position, "where it was")
		_expect(driven.cargo.most_kg == vehicle.cargo.most_kg, "and carries as much")
	simulation.leave_vehicle()
	SaveManager.save_game(simulation, _save_path)
	var walking := Simulation.new(_world)
	_expect(SaveManager.load_game(walking, _save_path) == OK and walking.vehicles.driven == null and walking.vehicles.get_all().size() == 15, "or beside it")
	var before: String = _to_text(walking)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	var damages: Dictionary[String, Callable] = {
		"no vehicles": func(contents: Dictionary) -> void: contents.erase("vehicles"),
		"an unknown kind": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0]["type"] = "tank",
		"an unknown part": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0]["parts"]["wing"] = 1.0,
		"a condition over 100": func(contents: Dictionary) -> void: contents["vehicles"]["all"][14]["parts"]["engine"] = 101.0,
		"less than no fuel": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0]["fuel"] = -1.0,
		"a place outside": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0]["x"] = -3.0,
		"unknown cargo": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0]["cargo"] = {"gold": 1.0},
		"no cargo": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0].erase("cargo"),
		"a player in a wreck": func(contents: Dictionary) -> void: contents["vehicles"]["driven"] = 0.0,
		"a player in nothing": func(contents: Dictionary) -> void: contents["vehicles"]["driven"] = 15.0,
	}
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_expect(not walking.load_dictionary(contents) and _to_text(walking) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(_save_path)


func _test_old_saves() -> void:
	for save: String in ["save_v4", "save_v12", "save_v18_generated", "save_v24_generated", "save_v26", "save_v26_generated"]:
		var simulation := Simulation.new(_old_world)
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads" % save)
		var all: Array[Vehicle] = simulation.vehicles.get_all()
		var is_right: bool = all.size() == 14
		var at_edge: int = 0
		for vehicle: Vehicle in all:
			is_right = is_right and _is_wreck_right(vehicle) and simulation.exploration.is_explored(vehicle.get_tile())
			for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(vehicle.get_tile(), Vector2i.ONE).grow(1)):
				is_right = is_right and not simulation.is_solid(tile) and simulation.buildings.get_at(tile) == null
			at_edge += int(Grid.get_footprint_tiles(Rect2i(vehicle.get_tile(), Vector2i.ONE).grow(2)).any(
				func(tile: Vector2i) -> bool: return not simulation.exploration.is_explored(tile)))
		_expect(is_right and at_edge == 14, "%s: 14 wrecks on free tiles, %d at the edge of the explored land" % [save, at_edge])
		for index: int in 20:
			simulation.tick()
		var text: String = _to_text(simulation)
		SaveManager.save_game(simulation, _save_path)
		_expect(SaveManager.load_game(simulation, _save_path) == OK and _to_text(simulation) == text, "%s: and they stay when saved again" % save)
	DirAccess.remove_absolute(_save_path)


func _test_in_game() -> void:
	GameSettings.path = "user://test_vehicles.cfg"
	SaveSlots.folder = "user://test_vehicles_saves"
	# Without a window it is 64x64 from the first frame on, which makes texts higher than they are.
	await _wait(1)
	root.size = Vector2i(1152, 648)
	_main = MainMenu.create_game(_world, false, false)
	root.add_child(_main)
	await _wait(5)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	_expect(_simulation.vehicles.get_all().size() == 14, "a new game has 14 wrecks")
	var player: Player = _main.get_node("Entities/Player")
	var hud: Hud = _main.get_node("Interface/Hud")
	var survival: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	var panel: VehiclePanel = _main.get_node("Interface/VehiclePanel")
	var horn: Horn = _main.get_node("Horn")
	var minimap: MapView = _main.get_node("Interface/Minimap/%View")
	var get_spots := func() -> Array:
		return minimap._get_spots().filter(func(spot: MapView.Spot) -> bool: return spot.kind == MapMarker.Kind.VEHICLE)
	_expect(get_spots.call().is_empty(), "they are not on the map until they are found")
	var wreck: Vehicle = _simulation.vehicles.get_all()[0]
	await _go_to(player, wreck)
	_expect(survival._message == "This quad is broken. Press E to look at it.", survival._message)
	_expect(get_spots.call().size() == 1 and get_spots.call()[0].name == "Quad (broken)", "then they are")
	await _press(KEY_E)
	_expect(_simulation.vehicles.driven == null and panel.visible and panel._status.text == "Broken" and panel._detail.text.begins_with("Missing: "), "E opens its window: %s" % panel._detail.text)
	await _take_picture("wreck")
	await _press(KEY_ESCAPE)
	_expect(not panel.visible and not (_main.get_node("Interface/PauseMenu") as Control).visible, "Esc closes it")
	await _test_parts_in_game(panel, wreck)
	_expect(survival._message == "Press E to drive the quad.", survival._message)
	await _click(Grid.grid_to_screen(wreck.position) + Vector2(0.0, -12.0))
	if DisplayServer.get_name() != "headless":
		# In a window, the real mouse counts instead.
		panel.open(wreck)
	_expect(panel.visible and panel._status.text == "No fuel", "a click opens it, too: %s" % panel._status.text)
	_simulation.player_inventory.add(&"fuel", 12)
	_simulation.player_inventory.add(&"wood", 100)
	await _wait(5)
	panel._add_fuel.pressed.emit()
	await _wait(3)
	_expect(wreck.fuel == 10.0 and _simulation.player_inventory.get_count(&"fuel") == 2 and panel._add_fuel.disabled, "the button fills the tank")
	panel.get_insert_slot(&"wood").clicked.emit(MOUSE_BUTTON_LEFT, false)
	panel.get_insert_slot(&"fuel").clicked.emit(MOUSE_BUTTON_LEFT, true)
	await _wait(3)
	_expect(wreck.cargo.get_count(&"wood") == 1 and wreck.cargo.get_count(&"fuel") == 2, "clicks put cargo in")
	panel.get_insert_slot(&"wood").clicked.emit(MOUSE_BUTTON_LEFT, true)
	await _wait(3)
	var full: float = wreck.cargo.get_weight()
	_expect(full <= 40.0 and full > 38.0, "until it is full: %s" % panel._cargo_title.text)
	await _take_picture("window")
	panel.get_take_slot(&"fuel").clicked.emit(MOUSE_BUTTON_LEFT, false)
	await _wait(3)
	_expect(_simulation.player_inventory.get_count(&"fuel") == 1, "and take it out")
	panel._take_all.pressed.emit()
	await _wait(3)
	_expect(wreck.cargo.get_total() == 0 and _simulation.player_inventory.get_count(&"wood") == 100, "or all of it")
	panel.close()
	await _test_driving_in_game(player, hud, horn, wreck, get_spots)
	_main.free()
	DirAccess.remove_absolute(GameSettings.path)


## Installs what is missing and repairs the rest with the buttons.
func _test_parts_in_game(panel: VehiclePanel, wreck: Vehicle) -> void:
	await _press(KEY_E)
	_expect(panel._parts_tab.visible and not panel._cargo_tab.visible, "a wreck shows its parts first")
	var part: VehiclePart = wreck.get_missing_parts()[0]
	var row: VehiclePanel.Row = panel._rows[part]
	_expect(row.effect.text == "Missing" and row.button.text == "Install" and row.button.disabled, "what is missing can't be installed without one")
	for missing: VehiclePart in wreck.get_missing_parts():
		_simulation.player_inventory.add(missing.item.id, 1)
	for item_id: StringName in [&"steel", &"scrap", &"wire", &"circuit"]:
		_simulation.player_inventory.add(item_id, 10)
	await _wait(3)
	_expect(not row.button.disabled and row.cost.text == "You have 1", "but with one")
	await _take_picture("parts")
	for missing: VehiclePart in wreck.get_missing_parts():
		panel._rows[missing].button.pressed.emit()
	await _wait(3)
	_expect(not wreck.is_wreck() and row.percent.text == "100%" and not row.button.visible and row.effect.text == "Good", "the button installs it")
	for other: VehiclePart in panel._rows:
		if wreck.get_condition(other.id) < 100.0:
			var other_row: VehiclePanel.Row = panel._rows[other]
			_simulation.player_inventory.add(&"mechanical_component", 2)
			await _wait(3)
			_expect(other_row.button.text == "Repair" and other_row.cost.text == Diagnostics.describe_items(wreck.get_repair_cost(other)), "%s: %s, for %s" % [other.id, other_row.effect.text, other_row.cost.text])
			other_row.button.pressed.emit()
			await _wait(3)
			_expect(wreck.get_condition(other.id) == 100.0, "%s: repaired" % other.id)
	_simulation.player_inventory.clear()
	panel.close()
	await _wait(5)


func _test_driving_in_game(player: Player, hud: Hud, horn: Horn, vehicle: Vehicle, get_spots: Callable) -> void:
	await _press(KEY_E)
	_expect(_simulation.vehicles.driven == vehicle and not player.animator.visible and hud._vehicle.visible, "E gets in, and the picture shows the player on it")
	_expect(get_spots.call().is_empty(), "the map shows the player instead")
	await _press(KEY_H)
	_expect(horn.count == 1, "H honks")
	await _press(KEY_L)
	_expect(vehicle.has_lights, "L switches the lights on")
	var from: Vector2 = vehicle.position
	Input.action_press("move_up")
	await _wait(40)
	Input.action_release("move_up")
	_expect(vehicle.position.distance_to(from) > 0.5 and vehicle.fuel < 10.0, "W drives: %.1f tiles" % vehicle.position.distance_to(from))
	_expect(player.global_position.distance_to(Grid.grid_to_screen(vehicle.position)) < 1.0, "with the player")
	await _take_picture("driving")
	await _press(KEY_L)
	_expect(not vehicle.has_lights, "L again switches them off")
	vehicle.has_lights = true
	_simulation.clock.ticks = 5000
	await _wait(120)
	await _take_picture("night")
	await _press(KEY_E)
	_expect(_simulation.vehicles.driven == null and player.animator.visible and not hud._vehicle.visible, "E gets out")
	_expect(_is_free_for_player(_simulation, _simulation.player_position), "on a free tile")
	await _press(KEY_H)
	_expect(horn.count == 1, "H honks only inside")
	_simulation.clock.ticks = 6000
	var pickup: Vehicle = _simulation.vehicles.get_all()[6]
	for part: VehiclePart in _simulation.vehicles.settings.parts:
		pickup.set_part(part.id, 100.0)
	pickup.cargo.add(&"steel", 20)
	pickup.fuel = 20.0
	await _test_assembler_settings()
	await _go_to(player, pickup)
	await _press(KEY_E)
	_expect(_simulation.vehicles.driven == pickup, "the same with a pickup")
	await _wait(60)
	await _take_picture("pickup")
	await _press(KEY_E)


## The longest window there is must still end above the bottom of the screen.
func _test_assembler_settings() -> void:
	_simulation.free_building = true
	var place: Vector2i = Vector2i(_simulation.player_position)
	var building: PlacedBuilding = null
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(place, Vector2i.ONE).grow(3)):
		if building == null and not Rect2(Rect2i(tile, Vector2i(2, 2)).grow(1)).has_point(_simulation.player_position):
			building = _simulation.place_building(BuildingCatalog.find(&"assembler"), tile, 0)
	_simulation.free_building = false
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	panel._open(_simulation.machines[building.id])
	panel._settings_button.button_pressed = true
	await _wait(5)
	var bottom: float = (panel.get_node("Panel") as Control).get_global_rect().end.y
	_expect(bottom <= root.get_visible_rect().end.y, "the Assembler's settings fit on the screen: %d of %d" % [bottom, root.get_visible_rect().end.y])
	_expect(panel._settings_tab._recipe_locks.text == "Ammo needs Defense, parts need Mechanics", panel._settings_tab._recipe_locks.text)
	await _take_picture("settings")
	panel.close()
	_simulation.remove_building(building.id)


func _go_to(player: Player, vehicle: Vehicle) -> void:
	player.move_to(vehicle.position + Vector2(vehicle.definition.radius + 0.4, 0.0))
	await _wait(40)


func _take_picture(picture_name: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or args[0] in ["rules", "game"] or DisplayServer.get_name() == "headless":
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


## At a point of the world.
func _click(point: Vector2) -> void:
	var place: Vector2 = root.get_final_transform() * ((_main as Node2D).get_canvas_transform() * point)
	var motion := InputEventMouseMotion.new()
	motion.position = place
	motion.global_position = place
	Input.parse_input_event(motion)
	await _wait(2)
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = place
		event.global_position = place
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await _wait(3)


func _get(id: StringName) -> VehicleDefinition:
	return (load("res://data/vehicles.tres") as VehicleSettings).find_vehicle(id)


## A game in the older world with an empty field, by day.
func _create() -> Simulation:
	return _create_field(Simulation.new(_old_world))


func _create_field(simulation: Simulation) -> Simulation:
	for tile: Vector2i in Grid.get_footprint_tiles(FIELD.grow(4)):
		if simulation.gatherables.is_blocked(tile):
			simulation.gatherables.set_exists(tile, false)
	return simulation


## A new one with a full tank in the middle of the field, looking right.
func _enter(simulation: Simulation, id: StringName) -> Vehicle:
	var vehicle: Vehicle = simulation.vehicles.add(_get(id), Vector2(FIELD.get_center()))
	vehicle.fuel = vehicle.definition.fuel_capacity
	simulation.enter_vehicle(vehicle)
	return vehicle


## Real frames, without anything else going on.
func _drive(simulation: Simulation, frames: int, throttle: float, steering: float) -> void:
	for index: int in frames:
		simulation.drive(FRAME, throttle, steering)


func _add_enemy(simulation: Simulation, id: StringName, position: Vector2) -> Enemy:
	var settings: CombatSettings = simulation.combat.settings
	var enemy: Enemy = simulation.combat._create_enemy(settings.mite if id == &"mite" else settings.drone, Vector2i(position.floor()))
	enemy.position = position
	enemy.last_position = position
	simulation.combat.enemies.append(enemy)
	simulation.combat.enemies_changed.emit()
	return enemy


func _is_free_for_player(simulation: Simulation, place: Vector2) -> bool:
	return Grid.get_footprint_tiles(Rect2i(Vector2i(place.floor()), Vector2i.ONE).grow(1)).all(func(tile: Vector2i) -> bool:
		return not simulation.is_solid(tile) or place.distance_to(place.clamp(Vector2(tile), Vector2(tile + Vector2i.ONE))) >= 0.25)


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame
