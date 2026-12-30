extends "res://tests/test_vehicles.gd"
## Checks garages, loading docks and automatic trucks: what they use and move, that
## no item is ever lost, ways, problems, saves, and what the screen shows. In a
## window, a folder after `--` gets pictures. With "rules" or "game" after it, only
## one half of the tests runs.

var _problems: Array[StringName] = []


func _test_rules() -> void:
	# So that it can run at the same time.
	_save_path = "user://test_transport.json"
	_test_technology()
	_test_garage()
	_test_garage_choices()
	_test_dock_loading()
	_test_dock_unloading()
	_test_dock_filter()
	_test_switching()
	_test_route()
	_test_route_problems()
	_test_ways()
	_test_long_way()
	_test_fuel_on_route()
	_test_removed_dock()
	_test_transport_saves()
	_test_version_27()


func _test_technology() -> void:
	var technology: TechnologyDefinition = TechnologyCatalog.find(&"autonomous_transport")
	_expect(technology.cost.recursive_equal({&"steel": 60, &"circuit": 40}, 1) and technology.requires == ([&"autonomous_industry"] as Array[StringName]), "Autonomous Transport: 60 steel, 40 circuits, after Autonomous Industry")
	var garage: BuildingDefinition = BuildingCatalog.find(&"garage")
	var dock: BuildingDefinition = BuildingCatalog.find(&"loading_dock")
	_expect(garage.footprint == Vector2i(3, 3) and garage.power_use_kw == 30, "the garage is 3x3 and uses 30 kW")
	_expect(dock.footprint == Vector2i(2, 2), "the dock is 2x2")
	for definition: BuildingDefinition in [garage, dock]:
		_expect(_create().get_building_lock(definition).id == &"mechanics", "%s needs Mechanics" % definition.id)


## By hand and by conveyor, from a wreck without two parts to a full tank.
func _test_garage() -> void:
	var simulation := _create_yard()
	var garage: MachineState = _build(simulation, &"garage", Vector2i(0, 0))
	_tick(simulation, 20)
	_expect(garage.status == MachineState.Status.IDLE, "nothing to do without a vehicle")
	var vehicle: Vehicle = _park(simulation, &"pickup", Vector2(4.0, 1.5))
	vehicle.set_part(&"tank", -1.0)
	vehicle.set_part(&"body", -1.0)
	vehicle.set_part(&"engine", 30.0)
	vehicle.set_part(&"wheels", 81.0)
	_tick(simulation, 1)
	_expect(garage.status == MachineState.Status.NO_INPUT and Diagnostics.explain(simulation, garage) == "Waiting for fuel tank", Diagnostics.explain(simulation, garage))
	_expect(Diagnostics.get_tip(simulation, garage) == "click Fill, or bring fuel tank with a conveyor", Diagnostics.get_tip(simulation, garage))
	simulation.player_inventory.add(&"body_panel", 5)
	simulation.insert_items(garage, &"body_panel", 5)
	_expect(garage.input.get_count(&"body_panel") == 2 and simulation.player_inventory.get_count(&"body_panel") == 3, "2 of each part fit in")
	_tick(simulation, 99)
	_expect(not vehicle.has_part(&"body") and garage.status == MachineState.Status.WORKING, "it uses what it has")
	_tick(simulation, 2)
	_expect(vehicle.get_condition(&"body") == 100.0 and garage.input.get_count(&"body_panel") == 1 and vehicle.is_wreck(), "10 seconds for a part")
	# The rest comes on one conveyor.
	var belt: BeltState = _belt_to(simulation, Vector2i(-1, 1), 0)
	var waiting: Array[StringName] = [&"fuel_tank", &"engine", &"fuel", &"fuel", &"fuel"]
	for index: int in 1200:
		if not waiting.is_empty() and belt.items.is_empty():
			belt.items.append(BeltState.Item.new(waiting.pop_front(), 0, 0))
		simulation.tick()
	_expect(not vehicle.is_wreck() and vehicle.get_condition(&"tank") == 100.0 and vehicle.get_condition(&"engine") == 100.0, "conveyors bring the others")
	_expect(vehicle.get_condition(&"wheels") == 81.0, "wheels at 81% are good enough")
	_expect(vehicle.fuel == 3.0 and garage.input.get_total() == 1, "and Fuel, and nothing is left over: %s" % garage.input.to_dictionary())
	_expect(simulation.progress.has_counted(ObjectiveProgress.REPAIRED_VEHICLE), "that counts as repairing a vehicle")
	_expect(garage.status == MachineState.Status.IDLE, "then it rests, although the tank isn't full")


func _test_garage_choices() -> void:
	var simulation := _create_yard()
	var first: MachineState = _build(simulation, &"garage", Vector2i(0, 0))
	var second: MachineState = _build(simulation, &"garage", Vector2i(6, 0))
	var vehicle: Vehicle = _park(simulation, &"quad", Vector2(4.5, 1.5))
	vehicle.fuel = 10.0
	vehicle.set_part(&"engine", 20.0)
	for garage: MachineState in [first, second]:
		garage.input.add(&"engine", 1)
	_tick(simulation, 150)
	_expect(vehicle.get_condition(&"engine") == 100.0 and first.input.get_total() + second.input.get_total() == 1, "two garages never both use a part on one vehicle")
	vehicle.set_part(&"engine", 20.0)
	first.is_on = false
	_tick(simulation, 150)
	_expect(second.input.get_total() == 0 and first.input.get_total() == 0 or vehicle.get_condition(&"engine") == 100.0, "one that is off leaves it to the other")
	vehicle.set_part(&"engine", 20.0)
	first.is_on = true
	first.input.add(&"engine", 1)
	second.input.clear()
	simulation.combat.damage_building(first.building, 200)
	_tick(simulation, 150)
	_expect(vehicle.get_condition(&"engine") == 20.0 and first.status == MachineState.Status.DAMAGED, "a broken one does nothing")
	simulation.combat.repair_building(first.building, 200)
	vehicle.position += Vector2(0.0, 8.0)
	_tick(simulation, 150)
	_expect(vehicle.get_condition(&"engine") == 20.0 and first.status == MachineState.Status.IDLE, "nor for one too far away")
	vehicle.position -= Vector2(0.0, 8.0)
	for machine: MachineState in simulation.machines.values():
		if machine.is_generator():
			machine.is_on = false
	_tick(simulation, 150)
	_expect(vehicle.get_condition(&"engine") == 20.0 and first.status == MachineState.Status.NO_POWER, "nor without power")


func _test_dock_loading() -> void:
	var simulation := _create_yard()
	var dock: MachineState = _build(simulation, &"loading_dock", Vector2i(0, 0))
	var belt: BeltState = _belt_to(simulation, Vector2i(-1, 0), 0)
	var given: int = _feed(simulation, belt, &"steel", 300)
	_expect(dock.input.get_count(&"steel") > 40, "conveyors fill it: %d" % dock.input.get_count(&"steel"))
	var quad: Vehicle = _enter(simulation, &"quad")
	quad.fuel = 10.0
	quad.position = Vector2(YARD) + Vector2(4.0, 1.0)
	quad.heading = PI + PI / 4.0
	for index: int in 120:
		simulation.drive(FRAME, 1.0 if quad.position.x > YARD.x + 1.6 else -1.0 if quad.speed > 0.3 else 0.0, 0.0)
	_expect(dock.building.get_footprint().has_point(quad.get_tile()) and quad.speed == 0.0, "vehicles drive onto it")
	given += _feed(simulation, belt, &"steel", 100)
	_expect(quad.cargo.get_count(&"steel") > 0 and dock.dock.vehicle == quad, "it loads a parked one, also with the player in it")
	given += _feed(simulation, belt, &"steel", 600)
	_expect(not quad.cargo.has_space_for_item(&"steel") and dock.input.get_total() == 100, "until both are full")
	_expect(_count(simulation, &"steel") == given, "%d of %d steel are there" % [_count(simulation, &"steel"), given])


func _test_dock_unloading() -> void:
	var simulation := _create_yard()
	var dock: MachineState = _build(simulation, &"loading_dock", Vector2i(0, 0))
	var belt: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"conveyor"), YARD + Vector2i(2, 0), 0)
	var storage: MachineState = _build(simulation, &"storage", Vector2i(3, 0))
	dock.input.add(&"wood", 5)
	_tick(simulation, 100)
	_expect(dock.input.get_total() == 5, "one that loads puts nothing on conveyors")
	simulation.set_dock(dock, false, &"")
	_tick(simulation, 100)
	_expect(storage.input.get_count(&"wood") == 5, "one that unloads does")
	var truck: Vehicle = _park(simulation, &"truck", Vector2(1.0, 1.0))
	truck.cargo.add(&"steel", 80)
	truck.cargo.add(&"wood", 10)
	_tick(simulation, 20)
	_expect(dock.input.get_total() + storage.input.get_total() - 5 + simulation.belts.belts[belt.id].items.size() == 10, "5 items per second")
	_tick(simulation, 700)
	_expect(truck.cargo.get_total() == 0 and storage.input.get_count(&"steel") == 80 and storage.input.get_count(&"wood") == 15, "until it is empty")
	var into: BeltState = _belt_to(simulation, Vector2i(-1, 1), 0)
	_feed(simulation, into, &"steel", 60)
	_expect(dock.input.get_total() == 0 and into.items.size() == 2, "it takes nothing from conveyors")
	truck.cargo.add(&"steel", 5)
	simulation.combat.damage_building(dock.building, 200)
	_tick(simulation, 100)
	_expect(truck.cargo.get_total() == 5, "nor from vehicles while it is broken")


func _test_dock_filter() -> void:
	var simulation := _create_yard()
	var dock: MachineState = _build(simulation, &"loading_dock", Vector2i(0, 0))
	simulation.set_dock(dock, true, &"steel")
	var truck: Vehicle = _park(simulation, &"truck", Vector2(1.0, 1.0))
	truck.fuel = 0.0
	dock.input.add(&"wood", 10)
	dock.input.add(&"steel", 10)
	dock.input.add(&"fuel", 15)
	_tick(simulation, 200)
	_expect(truck.cargo.get_count(&"steel") == 10 and truck.cargo.get_total() == 10, "it only loads the item of its filter")
	_expect(truck.fuel == 15.0 and dock.input.get_count(&"wood") == 10, "but Fuel goes into the tank")
	truck.position += Vector2(9.0, 9.0)
	_expect(not dock.accepts(&"wood") and dock.accepts(&"steel") and dock.accepts(&"fuel"), "conveyors can bring that and Fuel")
	while dock.accepts(&"steel"):
		dock.input.add(&"steel", 1)
	while dock.accepts(&"fuel"):
		dock.input.add(&"fuel", 1)
	_expect(dock.input.get_count(&"fuel") == 20 and not dock.accepts(&"steel"), "neither takes the room of the other: %s" % dock.input.to_dictionary())
	truck.position -= Vector2(9.0, 9.0)
	simulation.set_dock(dock, false, &"wood")
	dock.input.clear()
	truck.cargo.add(&"wood", 5)
	_tick(simulation, 100)
	_expect(dock.input.get_count(&"wood") == 5 and truck.cargo.get_total() == truck.cargo.get_count(&"steel"), "unloading follows it, too")
	var other: MachineState = _build(simulation, &"loading_dock", Vector2i(5, 0))
	simulation.apply_settings(other, dock.get_settings())
	_expect(not other.dock.is_loading and other.dock.filter == &"wood" and other.dock.number == 2, "its settings can be copied, but not its number")


func _test_switching() -> void:
	var simulation := _create_yard()
	var truck: Vehicle = _park(simulation, &"truck", Vector2(1.0, 1.0))
	truck.cargo.add(&"steel", 7)
	truck.fuel = 12.0
	truck.set_part(&"engine", 60.0)
	simulation.player_position = truck.position + Vector2(1.5, 0.0)
	_expect(not simulation.switch_vehicle(truck), "a truck needs Autonomous Transport")
	simulation.research.mark_researched(TechnologyCatalog.find(&"autonomous_transport"))
	_expect(not simulation.switch_vehicle(_park(simulation, &"pickup", Vector2(4.0, 1.0))), "a pickup never can")
	simulation.enter_vehicle(truck)
	_expect(simulation.switch_vehicle(truck) and truck.definition.id == &"auto_truck" and simulation.vehicles.driven == null, "then it drives by itself, without the player")
	_expect(truck.cargo.get_count(&"steel") == 7 and truck.fuel == 12.0 and truck.get_condition(&"engine") == 60.0, "with everything it had")
	_expect(not simulation.enter_vehicle(truck), "and the player can't drive it")
	_tick(simulation, 1)
	_expect(truck.route.status == AutoTrucks.NO_ROUTE, "it needs two docks")
	_expect(simulation.switch_vehicle(truck) and truck.definition.id == &"truck" and truck.route == null and simulation.enter_vehicle(truck), "until it is given back")
	_expect(truck.cargo.get_count(&"steel") == 7, "with its cargo")


## An hour, with every item counted in every tick.
func _test_route() -> void:
	var simulation := _create_yard()
	var truck: Vehicle = _create_route(simulation, Vector2i(0, 0), Vector2i(22, 18))
	var from: MachineState = simulation.machines[truck.route.from]
	var to: MachineState = simulation.machines[truck.route.to]
	simulation.set_dock(from, true, &"steel")
	var storage: MachineState = _build(simulation, &"warehouse", Vector2i(25, 18))
	simulation.buildings.place(BuildingCatalog.find(&"conveyor"), YARD + Vector2i(24, 18), 0)
	var belt: BeltState = _belt_to(simulation, Vector2i(-1, 0), 0)
	var given: int = 0
	var is_complete: bool = true
	var is_clear: bool = true
	var trips: int = 0
	var was_at: int = truck.route.at
	for index: int in 36000:
		if index % 5 == 0 and belt.has_room_at(0) and given < (240 if index < 6000 else 480):
			belt.items.append(BeltState.Item.new(&"steel", 0, 0))
			given += 1
		if index % 600 == 0:
			from.input.add(&"fuel", 1)
		simulation.tick()
		is_complete = is_complete and _count(simulation, &"steel") == given
		is_clear = is_clear and simulation.vehicles.is_clear(truck.position, truck.definition.radius)
		if truck.route.at != was_at:
			was_at = truck.route.at
			trips += int(was_at == truck.route.to)
	_expect(is_complete, "%d steel were there in every tick" % given)
	_expect(is_clear, "it never touched anything solid")
	_expect(storage.input.get_count(&"steel") == 480 and trips >= 2, "all of it arrived, in %d trips" % trips)
	_expect(truck.route.at == truck.route.from and truck.route.status == AutoTrucks.NO_ITEMS, "then it waits for more: %s" % truck.route.status)
	_expect(to.input.get_total() == 0 and truck.fuel > 0.0, "with Fuel from the dock: %.1f" % truck.fuel)


func _test_route_problems() -> void:
	var simulation := _create_yard()
	var truck: Vehicle = _create_route(simulation, Vector2i(0, 0), Vector2i(20, 0))
	var from: MachineState = simulation.machines[truck.route.from]
	var to: MachineState = simulation.machines[truck.route.to]
	simulation.set_dock(to, true, &"")
	_tick(simulation, 5)
	_expect(truck.route.status == AutoTrucks.WRONG_DOCKS and _problems == [AutoTrucks.WRONG_DOCKS], "two docks that load, which it says once")
	simulation.set_dock(to, false, &"wood")
	from.input.add(&"steel", 20)
	_tick(simulation, 600)
	_expect(truck.route.at == truck.route.to and truck.route.status == AutoTrucks.WRONG_ITEMS and truck.cargo.get_count(&"steel") == 20, "a filter that refuses its cargo keeps it there")
	simulation.set_dock(to, false, &"")
	to.input.add(&"wood", 95)
	_tick(simulation, 50)
	_expect(truck.route.status == AutoTrucks.NO_ROOM and truck.cargo.get_count(&"steel") == 15, "a full dock, too")
	to.input.clear()
	_tick(simulation, 300)
	_expect(truck.route.at == truck.route.from and truck.cargo.get_total() == 0, "then it goes back")
	_problems.clear()
	from.input.add(&"steel", 20)
	var quad: Vehicle = _park(simulation, &"quad", Vector2(21.0, 1.0))
	_tick(simulation, 400)
	_expect(truck.route.status == AutoTrucks.DOCK_TAKEN and truck.route.at == truck.route.from and _problems == [AutoTrucks.DOCK_TAKEN], "it doesn't leave for a dock with another vehicle on it")
	quad.position = Vector2(YARD) + Vector2(10.0, 1.0)
	_tick(simulation, 400)
	_expect(truck.route.at == truck.route.to or truck.route.at == truck.route.from and truck.cargo.get_total() == 0, "and drives around one that is parked on the way")
	simulation.combat.damage_building(from.building, 200)
	_tick(simulation, 400)
	_expect(truck.route.status == AutoTrucks.DOCK_BROKEN, "a broken dock is a problem")


## Walls on the way, gates, no way at all, and a wall built in front of it.
func _test_ways() -> void:
	var simulation := _create_yard()
	var truck: Vehicle = _create_route(simulation, Vector2i(0, 5), Vector2i(20, 5))
	var from: MachineState = simulation.machines[truck.route.from]
	var walls: Array[PlacedBuilding] = []
	for y: int in range(-4, 40):
		walls.append(simulation.buildings.place(BuildingCatalog.find(&"wall"), YARD + Vector2i(10, y), 0))
	from.input.add(&"steel", 10)
	# The land is only known in the yard and around the player.
	_tick(simulation, 900)
	_expect(truck.route.status == AutoTrucks.NO_PATH and truck.route.at == truck.route.from and _problems == [AutoTrucks.NO_PATH], "without a way it stays and says so once: %s" % truck.route.status)
	_expect(truck.cargo.get_count(&"steel") == 10, "and keeps its cargo")
	simulation.buildings.remove(walls[14].id)
	_tick(simulation, 600)
	_expect(truck.route.status == AutoTrucks.NO_PATH, "a gap of 1 tile is too narrow")
	simulation.buildings.remove(walls[15].id)
	_tick(simulation, 400)
	_expect(truck.route.at == truck.route.to or truck.cargo.get_total() == 0, "2 are enough")
	_wait_until(simulation, func() -> bool: return truck.route.at == truck.route.from)
	from.input.add(&"steel", 10)
	_wait_until(simulation, func() -> bool: return truck.route.at == 0 and truck.position.x > YARD.x + 5.0)
	for y: int in [10, 11]:
		simulation.buildings.place(BuildingCatalog.find(&"wall"), YARD + Vector2i(10, y), 0)
	_tick(simulation, 50)
	_expect(truck.route.status == AutoTrucks.NO_PATH and simulation.vehicles.is_clear(truck.position, 0.8) and truck.cargo.get_count(&"steel") == 10, "a wall in front of it stops it on the way")
	for y: int in [20, 21]:
		simulation.buildings.remove(simulation.buildings.get_at(YARD + Vector2i(10, y)).id)
	_wait_until(simulation, func() -> bool: return truck.route.at == truck.route.to)
	_expect(truck.route.at == truck.route.to, "until there is another way")


## Across a real world, over land the player has seen, without loaded chunks.
func _test_long_way() -> void:
	var simulation := Simulation.new(_world)
	simulation.free_building = true
	for x: int in range(0, _world.size.x, 24):
		for y: int in range(0, _world.size.x, 24):
			simulation.exploration.reveal(Vector2i(x, y), 20)
	var docks: Array[PlacedBuilding] = []
	# The ends of the roads from the left to the right edge.
	for x: int in [20, 490]:
		var y: int = 420
		while docks.size() < (1 if x == 20 else 2) and y < 450:
			var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(&"loading_dock"), Vector2i(x, y), 0)
			if building != null:
				docks.append(building)
			y += 1
	_expect(docks.size() == 2, "two docks 470 tiles apart")
	if docks.size() < 2:
		return
	simulation.set_dock(simulation.machines[docks[1].id], false, &"")
	simulation.machines[docks[0].id].input.add(&"steel", 30)
	var truck: Vehicle = simulation.vehicles.add(_get(&"auto_truck"), Vector2(docks[0].tile) + Vector2(1.0, 1.0))
	truck.fuel = 30.0
	simulation.trucks.set_route(truck, docks[0].id, docks[1].id)
	var slowest: int = 0
	var ticks: int = 0
	while simulation.machines[docks[1].id].input.get_count(&"steel") < 30 and ticks < 3000:
		var before: int = Time.get_ticks_usec()
		simulation.tick()
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
		ticks += 1
	_expect(ticks < 3000, "it takes 30 steel there in %d seconds" % (ticks / 10))
	_expect(slowest < 60000, "and the slowest tick takes %.1f ms" % (slowest / 1000.0))


func _test_fuel_on_route() -> void:
	var simulation := _create_yard()
	var truck: Vehicle = _create_route(simulation, Vector2i(0, 0), Vector2i(20, 0))
	var from: MachineState = simulation.machines[truck.route.from]
	truck.fuel = 1.5
	from.input.add(&"steel", 5)
	_tick(simulation, 400)
	_expect(truck.route.status == AutoTrucks.NO_FUEL and truck.route.at == truck.route.from, "it doesn't leave without enough for both ways")
	from.input.add(&"fuel", 3)
	_tick(simulation, 25)
	_expect(truck.route.at != truck.route.from and truck.cargo.get_count(&"steel") + _count_at(simulation, truck.route.to) == 5, "Fuel in the dock is enough")
	_wait_until(simulation, func() -> bool: return truck.route.at == truck.route.from)
	from.input.add(&"steel", 5)
	truck.fuel = 10.0
	_wait_until(simulation, func() -> bool: return truck.route.at == 0)
	truck.fuel = 0.05
	_tick(simulation, 100)
	var stays: Vector2 = truck.position
	_expect(truck.route.status == AutoTrucks.NO_FUEL and truck.speed == 0.0 and truck.cargo.get_count(&"steel") == 5, "with an empty tank it stops on the way")
	simulation.player_inventory.add(&"fuel", 5)
	simulation.vehicles.refuel(truck, simulation.player_inventory, 5)
	_wait_until(simulation, func() -> bool: return truck.route.at == truck.route.to)
	_expect(truck.position != stays and truck.route.at == truck.route.to, "until the player adds some")


func _test_removed_dock() -> void:
	var simulation := _create_yard()
	var truck: Vehicle = _create_route(simulation, Vector2i(0, 0), Vector2i(20, 0))
	var from: int = truck.route.from
	simulation.machines[from].input.add(&"steel", 60)
	_wait_until(simulation, func() -> bool: return truck.route.at == 0)
	simulation.remove_building(truck.route.to)
	_tick(simulation, 20)
	_expect(truck.route.status == AutoTrucks.NO_ROUTE and truck.route.to == 0 and truck.speed == 0.0, "without its dock it stops")
	_expect(_count(simulation, &"steel") == 60, "with all its cargo")
	var other: MachineState = _build(simulation, &"loading_dock", Vector2i(12, 12))
	simulation.set_dock(other, false, &"")
	simulation.trucks.set_route(truck, from, other.building.id)
	_wait_until(simulation, func() -> bool: return other.input.get_count(&"steel") == 60)
	_expect(other.input.get_count(&"steel") == 60, "and brings it to another one")
	simulation.remove_building(other.building.id)
	_expect(simulation.player_inventory.get_count(&"steel") == 60, "the player gets what a removed dock holds")


## At different points of the trip. What goes on after loading is the same trip.
func _test_transport_saves() -> void:
	var simulation := _create_yard()
	var truck: Vehicle = _create_route(simulation, Vector2i(0, 0), Vector2i(20, 6))
	var garage: MachineState = _build(simulation, &"garage", Vector2i(8, 17))
	garage.input.add(&"engine", 2)
	_park(simulation, &"quad", Vector2(12.0, 18.0)).set_part(&"engine", 40.0)
	simulation.buildings.place(BuildingCatalog.find(&"conveyor"), YARD + Vector2i(22, 6), 0)
	_build(simulation, &"storage", Vector2i(23, 6))
	simulation.machines[truck.route.from].input.add(&"steel", 60)
	simulation.set_dock(simulation.machines[truck.route.from], true, &"steel")
	for stop: int in [30, 90, 160, 60, 60, 60, 100]:
		_tick(simulation, stop)
		var text: String = _to_text(simulation)
		SaveManager.save_game(simulation, _save_path)
		var loaded := Simulation.new(_old_world)
		_expect(SaveManager.load_game(loaded, _save_path) == OK and _to_text(loaded) == text, "saved while %s" % truck.route.status)
		_tick(loaded, 900)
		var storage: MachineState = loaded.machines.values()[-1]
		_expect(_count(loaded, &"steel") == 60 and storage.input.get_count(&"steel") == 60, "and all 60 steel arrive")
		_expect(loaded.vehicles.get_all()[1].get_condition(&"engine") == 100.0, "and the garage goes on")
	var before: String = _to_text(simulation)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	var dock_index: int = simulation.machines.keys().find(truck.route.from)
	var damages: Dictionary[String, Callable] = {
		"no route": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0].erase("route"),
		"a dock that isn't there": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0]["route"]["to"] = 999.0,
		"a garage as a dock": func(contents: Dictionary) -> void: contents["vehicles"]["all"][0]["route"]["from"] = float(garage.building.id),
		"a player in an automatic truck": func(contents: Dictionary) -> void: contents["vehicles"]["driven"] = 0.0,
		"an unknown filter": func(contents: Dictionary) -> void: contents["machines"][dock_index]["dock"]["filter"] = "gold",
		"a dock without settings": func(contents: Dictionary) -> void: contents["machines"][dock_index].erase("dock"),
		"wood in a garage": func(contents: Dictionary) -> void: contents["machines"][simulation.machines.keys().find(garage.building.id)]["input"] = {"wood": 1.0},
	}
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_expect(not simulation.load_dictionary(contents) and _to_text(simulation) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(_save_path)


func _test_version_27() -> void:
	for save: String in ["save_v27", "save_v27_generated"]:
		var simulation := Simulation.new(_old_world)
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads" % save)
		var all: Array[Vehicle] = simulation.vehicles.get_all()
		var trucks: Array[Vehicle] = all.filter(func(vehicle: Vehicle) -> bool: return vehicle.definition.id == &"truck")
		_expect(all.size() == 14 and trucks.size() == 3 and trucks.all(_is_wreck_right), "%s: 3 trucks are added to 11 vehicles" % save)
		_expect(all[0].fuel == 6.5 and all[0].cargo.get_count(&"steel") == 3 and not all[0].is_wreck(), "%s: which stay as they were" % save)
		for truck: Vehicle in trucks:
			_expect(simulation.vehicles.is_clear(truck.position, 0.8), "%s: on free ground, %.0f tiles from the start" % [save, truck.position.distance_to(simulation.world_data.start_tile)])
		SaveManager.save_game(simulation, _save_path)
		SaveManager.load_game(simulation, _save_path)
		_expect(simulation.vehicles.get_all().size() == 14, "%s: only once" % save)
	DirAccess.remove_absolute(_save_path)


func _test_in_game() -> void:
	GameSettings.path = "user://test_transport.cfg"
	SaveSlots.folder = "user://test_transport_saves"
	await _wait(1)
	root.size = Vector2i(1152, 648)
	_main = MainMenu.create_game(_old_world, false, false)
	root.add_child(_main)
	await _wait(5)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	_prepare_yard(_simulation)
	var player: Player = _main.get_node("Entities/Player")
	var machine_panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	var panel: VehiclePanel = _main.get_node("Interface/VehiclePanel")
	var survival: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	var build_bar: BuildBar = _main.get_node("Interface/BuildBar")
	for item: ItemDefinition in ItemCatalog.get_all():
		_simulation.progress.seen_items[item.id] = true
	var from: MachineState = _build(_simulation, &"loading_dock", Vector2i(4, 4))
	var to: MachineState = _build(_simulation, &"loading_dock", Vector2i(18, 4))
	var garage: MachineState = _build(_simulation, &"garage", Vector2i(4, 7))
	_build(_simulation, &"generator", Vector2i(1, 8)).input.add(&"coal", 20)
	_belt_to(_simulation, Vector2i(3, 4), 0)
	player.move_to(Vector2(YARD) + Vector2(7.5, 6.5))
	await _wait(10)
	machine_panel._open(from)
	await _wait(5)
	_expect(machine_panel._title.title == "Loading Dock 1" and machine_panel._status.text == "Ready to load, no vehicle parked", "%s: %s" % [machine_panel._title.title, machine_panel._status.text])
	await _take_picture("dock")
	machine_panel._settings_button.button_pressed = true
	await _wait(5)
	_expect(_get_bottom(machine_panel) <= 648.0, "its settings fit with every item: %d" % _get_bottom(machine_panel))
	await _take_picture("dock_settings")
	for button: Button in machine_panel._settings_tab._choices:
		if button.tooltip_text == "Steel":
			button.pressed.emit()
	_expect(from.dock.filter == &"steel" and from.dock.is_loading, "a click chooses the filter")
	machine_panel._open(to)
	machine_panel._settings_button.button_pressed = true
	machine_panel._settings_tab._choices.keys()[1].pressed.emit()
	_expect(not to.dock.is_loading, "or that it unloads")
	var truck: Vehicle = _park(_simulation, &"truck", Vector2(5.0, 5.0))
	truck.set_part(&"engine", 30.0)
	truck.fuel = 25.0
	machine_panel._open(garage)
	await _wait(15)
	_expect(machine_panel._input_slots.size() == 6 and _get_bottom(machine_panel) <= 648.0, "the garage has 6 slots, and its window fits: %d" % _get_bottom(machine_panel))
	_expect(machine_panel._reason.text == "Waiting for engine", "%s, %s" % [machine_panel._status.text, machine_panel._reason.text])
	_simulation.player_inventory.add(&"engine", 1)
	await _wait(3)
	machine_panel.get_insert_slot(&"engine").clicked.emit(MOUSE_BUTTON_LEFT, false)
	await _wait(10)
	_expect(garage.input.get_count(&"engine") == 1 and machine_panel._status.text == "Working" and machine_panel._notes.text.begins_with("Cargo Truck: engine"), machine_panel._notes.text)
	await _take_picture("garage")
	machine_panel.close()
	panel.open(truck)
	panel._show_route.pressed.emit()
	await _wait(3)
	_expect(panel._route_tab._switch.disabled and panel._route_tab._hint.text == "Needs Autonomous Transport", panel._route_tab._hint.text)
	await _take_picture("route_locked")
	_simulation.research.mark_researched(TechnologyCatalog.find(&"autonomous_transport"))
	await _wait(3)
	panel._route_tab._switch.pressed.emit()
	await _wait(3)
	_expect(truck.route != null and panel._status.text == "Stopped" and panel._title.title == "Automatic Truck", "%s: %s" % [panel._status.text, panel._detail.text])
	panel._route_tab._steps[1].pressed.emit()
	panel._route_tab._steps[3].pressed.emit()
	await _wait(15)
	_expect(truck.route.from == from.building.id and truck.route.to == to.building.id and panel._status.text == "On its route", "the arrows choose the docks: %s" % panel._detail.text)
	_expect(_get_bottom(panel) <= 648.0, "the window fits: %d" % _get_bottom(panel))
	await _take_picture("route")
	_expect((_main.get_node("VehicleManager") as VehicleManager)._views[truck].texture == truck.definition.sheet, "it looks different")
	panel.close()
	player.move_to(truck.position + Vector2(0.0, 1.4))
	await _wait(20)
	_expect(survival._message == "Press E to look at the automatic truck.", survival._message)
	await _press(KEY_E)
	_expect(panel.visible and _simulation.vehicles.driven == null, "E opens its window")
	panel.close()
	_main.free()
	DirAccess.remove_absolute(GameSettings.path)


const YARD := Vector2i(78, 64)


func _get_bottom(panel: Control) -> float:
	return (panel.get_node("Panel") as Control).get_global_rect().end.y


## The field with power everywhere, explored, by day and without needs to care for.
func _create_yard() -> Simulation:
	var simulation := _create()
	_prepare_yard(simulation)
	_problems.clear()
	simulation.trucks.stopped.connect(func(_vehicle: Vehicle, problem: StringName) -> void: _problems.append(problem))
	return simulation


func _prepare_yard(simulation: Simulation) -> void:
	_create_field(simulation)
	for tile: Vector2i in Grid.get_footprint_tiles(FIELD):
		simulation.exploration.reveal(tile, 0)
	simulation.player_position = Vector2(YARD) + Vector2(15.0, 26.0)
	for place: Vector2i in [Vector2i(-3, -3), Vector2i(12, -3), Vector2i(4, 25)]:
		_build(simulation, &"generator", place).input.add(&"coal", 1000)


## Places a building for free, at a tile of the yard.
func _build(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	return simulation.machines[simulation.buildings.place(BuildingCatalog.find(id), YARD + tile, 0, true).id]


func _belt_to(simulation: Simulation, tile: Vector2i, rotation: int) -> BeltState:
	return simulation.belts.belts[simulation.buildings.place(BuildingCatalog.find(&"conveyor"), YARD + tile, rotation, true).id]


func _park(simulation: Simulation, id: StringName, place: Vector2) -> Vehicle:
	return simulation.vehicles.add(_get(id), Vector2(YARD) + place)


## Two docks and an automatic truck on the first one.
func _create_route(simulation: Simulation, from: Vector2i, to: Vector2i) -> Vehicle:
	var first: MachineState = _build(simulation, &"loading_dock", from)
	var second: MachineState = _build(simulation, &"loading_dock", to)
	simulation.set_dock(second, false, &"")
	var truck: Vehicle = _park(simulation, &"auto_truck", Vector2(from) + Vector2.ONE)
	truck.fuel = 30.0
	simulation.trucks.set_route(truck, first.building.id, second.building.id)
	return truck


func _tick(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _wait_until(simulation: Simulation, is_done: Callable) -> void:
	for index: int in 3000:
		if is_done.call():
			return
		simulation.tick()


## Puts items on a belt whenever there is room. Returns how many.
func _feed(simulation: Simulation, belt: BeltState, item_id: StringName, ticks: int) -> int:
	var given: int = 0
	for index: int in ticks:
		if belt.has_room_at(0):
			belt.items.append(BeltState.Item.new(item_id, 0, 0))
			given += 1
		simulation.tick()
	return given


func _count_at(simulation: Simulation, id: int) -> int:
	return simulation.machines[id].input.get_total()


## All there are of an item, wherever.
func _count(simulation: Simulation, item_id: StringName) -> int:
	var count: int = simulation.player_inventory.get_count(item_id)
	for machine: MachineState in simulation.machines.values():
		count += machine.input.get_count(item_id)
	for belt: BeltState in simulation.belts.belts.values():
		count += belt.items.filter(func(item: BeltState.Item) -> bool: return item.id == item_id).size()
	for vehicle: Vehicle in simulation.vehicles.get_all():
		count += vehicle.cargo.get_count(item_id)
	return count
