class_name Simulation
extends RefCounted
## The whole game: time, terrain, gatherables, buildings, machines, belts and the
## player's items and needs.
## Advances only through tick(), and knows nothing about scenes or chunks.

## The player is already back when this is emitted. `lost` maps item IDs to
## amounts.
signal player_died(lost: Dictionary[StringName, int], is_at_shelter: bool)
## Shortly before the first night.
signal night_noticed
## The player ate or drank something from a shelter.
signal supply_used(item: ItemDefinition)
## The player ate or drank something, from the inventory or a shelter.
signal item_consumed(item: ItemDefinition)
signal item_gathered(item_id: StringName)
signal ruin_searched(ruin: RuinData.Ruin)
## The prop is still there while this is emitted.
signal prop_dismantled(prop: PropData.Prop)
## A building stands in its place now.
signal prop_repaired(prop: PropData.Prop)
## In a lab. It is researched now.
signal technology_found(technology: TechnologyDefinition)
## Someone answered the Beacon. Only the first time.
signal help_called
## The player set out for another shelter. Time then passes quickly.
signal travel_started
signal travel_finished
## Another world was loaded, and nothing is in it yet.
signal world_changed

## Why the player can't travel to a shelter.
enum TravelProblem { NONE, NO_SHELTER, ALREADY_THERE, NIGHT, TOO_FAR_TODAY }

const TICKS_PER_SECOND := 10
## Size of the player when standing on a tile, in tiles.
const PLAYER_RADIUS := 0.3
## Places tried for the tower that appears after the ending.
const LAST_TOWER_ATTEMPTS := 2000

var world_data: WorldData
var buildings := BuildingData.new()
## Building ID -> state, in ID order. Conveyors have none.
var machines: Dictionary[int, MachineState] = {}
var belts := BeltSystem.new(buildings, machines)
var player_inventory := Inventory.new()
var player_settings: PlayerSettings = load("res://data/player.tres")
var gatherables: GatherableData
var gathering: Gathering
var ruins: RuinData
var props: PropData
var exploration := Exploration.new()
var exploration_settings: ExplorationSettings = load("res://data/exploration.tres")
var markers := MapMarkers.new()
var progress := ObjectiveProgress.new()
var research := Research.new()
var production := ProductionLog.new()
var story := Story.new()
var survival_settings: SurvivalSettings = load("res://data/survival.tres")
var clock := DayClock.new(survival_settings)
var survival := Survival.new(survival_settings)
## Off until turn_on_weather().
var weather := Weather.new()
var path_finder: PathFinder
## Off until turned on.
var workers: Workers
## Peaceful until another difficulty is set.
var combat: Combat
var defenses: Defenses
var vehicles: Vehicles
var trucks: AutoTrucks
var depots: Depots
var sensors := Sensors.new(machines)
## What the player wears. Weight and wear are off until turned on.
var gear := Gear.new(player_inventory)
## What radiates, and what that and big hits did to the player.
var radiation: Radiation
var ailments := Ailments.new()

## Real seconds played, however fast time passes in the game.
var playtime: float = 0.0
## Set by the player: grid position, whether the player walks, and whether the
## gather key is held.
var player_position: Vector2
var is_walking: bool = false
var is_gathering: bool = false
var is_sleeping: bool = false
## For testing. New buildings cost nothing, and refund nothing when removed.
## Also ignores what isn't researched yet, and researching needs no items.
var free_building: bool = false:
	set(value):
		free_building = value
		research.needs_no_items = value

## Where the player is going, or null. Not saved: the player is still at the first
## shelter until the last tick of the trip.
var _travel_target: PlacedBuilding = null
var _travel_ticks: int = 0
var _power := PowerSolver.new()
## The tile the player last looked around from.
var _seen_from := Vector2i(-1, -1)
## Ticks done in the current game second.
var _second_ticks: int = 0
## IDs of buildings that can keep the player warm.
var _heaters: Dictionary[int, bool] = {}
## IDs of buildings that hold supplies for the player.
var _suppliers: Dictionary[int, bool] = {}
var _poles: Dictionary[int, PlacedBuilding] = {}
## Whether the player has been alive since nightfall.
var _is_surviving_night: bool = false
## After sleeping, the gather key does nothing until it is released.
var _is_key_spent: bool = false
## Ticks since the player last ate or drank by hand, or died, and the needs that
## shelters supplied since then.
var _hands_free_ticks: int = 0
var _supplied_needs: Dictionary[Survival.Need, bool] = {}


func _init(p_world_data: WorldData) -> void:
	world_data = p_world_data
	player_position = Vector2(world_data.start_tile) + Vector2(0.5, 0.5)
	gatherables = GatherableData.new(world_data)
	ruins = RuinData.new(world_data)
	props = PropData.new(world_data)
	radiation = Radiation.new(world_data, ruins, props)
	buildings.world_data = world_data
	exploration.map_size = world_data.size
	gathering = Gathering.new(
		gatherables, world_data, buildings, player_inventory, ruins, props, gear, exploration_settings.search_seconds
	)
	gathering.get_missing_items = get_missing_items
	gathering.ruin_searched.connect(_on_ruin_searched)
	gathering.prop_repaired.connect(_on_prop_repaired)
	gathering.prop_dismantled.connect(_on_prop_dismantled)
	buildings.building_added.connect(_on_building_added)
	buildings.building_removed.connect(_on_building_removed)
	buildings.building_rotated.connect(_on_building_changed)
	buildings.building_upgraded.connect(_on_building_upgraded)
	research.changed.connect(_on_research_changed)
	research.finished.connect(_on_research_finished)
	weather.changed.connect(_on_weather_changed)
	gear.changed.connect(_on_gear_changed)
	progress.has_places = world_data.has_places()
	path_finder = PathFinder.new(buildings, gatherables, ruins, props)
	workers = Workers.new(buildings, machines, player_inventory, clock, path_finder)
	workers.road_speed = player_settings.road_speed
	workers.arrived.connect(func(_worker: Worker) -> void: progress.add(ObjectiveProgress.WORKER_ARRIVED))
	workers.changed.connect(_on_workers_changed)
	workers.speed_changed.connect(_on_worker_speed_changed)
	combat = Combat.new(buildings, machines, belts, clock, path_finder, player_inventory, workers)
	defenses = Defenses.new(buildings, machines, combat, workers, player_inventory)
	vehicles = Vehicles.new(buildings, path_finder, combat, clock)
	vehicles.changed.connect(_on_vehicles_changed)
	trucks = AutoTrucks.new(buildings, machines, vehicles, path_finder, exploration)
	depots = Depots.new(buildings, machines, vehicles)
	combat.health_changed.connect(_on_health_changed)
	sensors.switched.connect(func(_machine: MachineState) -> void: progress.add(ObjectiveProgress.SWITCHED_BY_SENSOR))
	belts.item_delivered.connect(_on_item_delivered)
	player_inventory.changed.connect(_on_player_inventory_changed)
	for item_id: StringName in player_settings.starting_items:
		player_inventory.add(item_id, player_settings.starting_items[item_id])
	_look_around()


## For new games. Those without weather stay as they are.
func turn_on_weather() -> void:
	weather.turn_on(world_data.world_seed, clock.get_day_ticks())


func tick() -> void:
	progress.tick()
	_tick_clock()
	_look_around()
	var region: RegionDefinition = get_region()
	weather.tick(clock.ticks, region)
	story.happen(Story.get_visited_key(region.id))
	_update_sleep()
	workers.tick()
	combat.tick(player_position)
	defenses.update(player_position)
	trucks.tick()
	depots.tick()
	var generators: Array[MachineState] = []
	var batteries: Array[MachineState] = []
	var consumers: Array[MachineState] = []
	for machine: MachineState in machines.values():
		if machine.is_storage():
			continue
		machine.status = machine.get_readiness()
		if machine.status == MachineState.Status.WORKING:
			if machine.is_battery():
				batteries.append(machine)
			elif clock.is_night() and machine.definition.needs_daylight or not clock.is_night() and machine.definition.only_at_night:
				machine.status = MachineState.Status.IDLE
			elif machine.is_generator():
				generators.append(machine)
			elif machine.building.get_power_use() > 0:
				consumers.append(machine)
	_power.solve(generators, batteries, _get_working_poles(), consumers)
	_listen_to_power(generators, consumers)
	for machine: MachineState in machines.values():
		if not machine.is_storage() and machine.tick():
			_count_products(machine)
			if machine.definition.acts():
				defenses.act(machine)
			if machine.definition.is_garage() and depots.act(machine):
				progress.add(ObjectiveProgress.REPAIRED_VEHICLE)
	sensors.tick()
	production.tick()
	belts.tick()
	gathering.boost = survival.get_speed()
	var is_using_key: bool = is_gathering and not _is_key_spent
	var is_defending: bool = defenses.tick_player(player_position, player_settings.gather_reach, is_using_key)
	var gathered: StringName = gathering.tick(player_position, player_settings.gather_reach, is_using_key and not is_defending)
	if gathered != &"":
		progress.add(ObjectiveProgress.get_gathered_key(gathered))
		item_gathered.emit(gathered)
	gatherables.tick(buildings, _is_anyone_on)
	# Toxic barrels hurt whoever is too near.
	var harmful: PropData.Prop = props.get_harmful_at(player_position)
	var harm: float = harmful.definition.harm * gear.get_harm_share() if harmful != null else 0.0
	if harmful != null:
		gear.take_harm()
	ailments.tick(radiation.get_rate(player_position) * gear.get_radiation_share(), harm / TICKS_PER_SECOND)
	survival.tick(
		clock.is_night() or weather.is_cold(), _is_warm(), is_sleeping,
		region.water_rate * weather.get_water_rate(), region.warmth_rate * weather.get_warmth_rate(),
		harm + ailments.get_harm(), ailments.get_recovery_rate()
	)
	_use_supplies()
	_count_hands_free()
	if survival.is_dead():
		_respawn_player()
	elif is_travelling():
		_travel_ticks -= 1
		if _travel_ticks <= 0:
			_arrive()
	_second_ticks += 1
	if _second_ticks == TICKS_PER_SECOND:
		_second_ticks = 0
		for machine: MachineState in machines.values():
			if not machine.is_storage():
				machine.history.finish_second()


## Whether a building fits, leaving its cost aside. Drills must stand entirely on
## one type of deposit. Nothing can be built where the player hasn't been, or on a
## vehicle.
func can_place(definition: BuildingDefinition, tile: Vector2i) -> bool:
	if not buildings.can_place(definition, tile):
		return false
	for covered: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, definition.footprint)):
		if gatherables.is_blocked(covered) or ruins.get_at(covered) != null or props.get_at(covered) != null:
			return false
		if not exploration.is_explored(covered):
			return false
	if vehicles.is_on(Rect2i(tile, definition.footprint)):
		return false
	return not definition.is_drill() or world_data.get_deposit_under(Rect2i(tile, definition.footprint)) != null


## The technology a building needs before it can be placed, or null.
func get_building_lock(definition: BuildingDefinition) -> TechnologyDefinition:
	return _get_lock(TechnologyCatalog.find_for_building(definition.id))


## The technology a recipe needs before it can be chosen, or null.
func get_recipe_lock(recipe: RecipeDefinition) -> TechnologyDefinition:
	return _get_lock(TechnologyCatalog.find_for_recipe(recipe.id))


## The technology a kind of vehicle needs before one can become it, or null.
func get_vehicle_lock(definition: VehicleDefinition) -> TechnologyDefinition:
	return _get_lock(TechnologyCatalog.find_for_vehicle(definition.id))


## The technology an upgrade needs before it can be bought, or null.
func get_upgrade_lock(upgrade: UpgradeDefinition) -> TechnologyDefinition:
	return _get_lock(TechnologyCatalog.find_for_upgrade(upgrade.id))


## Whether the player has as many of a building as allowed.
func is_at_max_count(definition: BuildingDefinition) -> bool:
	return definition.max_count > 0 and count_buildings(definition) >= definition.max_count


func count_buildings(definition: BuildingDefinition) -> int:
	var count: int = 0
	for building: PlacedBuilding in buildings.get_all():
		count += int(building.definition == definition)
	return count


func has_research_station() -> bool:
	return machines.values().any(func(machine: MachineState) -> bool: return machine.research != null)


## Changes what the Research Station works on. Returns false if there is none or
## the technology can't be researched now.
func choose_technology(technology: TechnologyDefinition) -> bool:
	return has_research_station() and research.choose(technology)


## Item ID -> amount the player still needs to pay a cost.
func get_missing_items(cost: Dictionary[StringName, int]) -> Dictionary[StringName, int]:
	var missing: Dictionary[StringName, int] = {}
	if not free_building:
		for item_id: StringName in cost:
			var amount: int = cost[item_id] - player_inventory.get_count(item_id)
			if amount > 0:
				missing[item_id] = amount
	return missing


## Pays for and places a building. Returns null, and takes nothing, if it doesn't
## fit, is locked, or the player can't afford it or have another one.
func place_building(definition: BuildingDefinition, tile: Vector2i, rotation: int) -> PlacedBuilding:
	if not can_place(definition, tile) or not get_missing_items(definition.cost).is_empty():
		return null
	if get_building_lock(definition) != null or is_at_max_count(definition):
		return null
	_pay(definition.cost)
	var building: PlacedBuilding = buildings.place(definition, tile, rotation, free_building)
	_count_built(building)
	return building


## Pays for and adds a building's next upgrade. Returns false, and takes nothing,
## if there is none, it is locked or the player can't afford it.
func upgrade_building(id: int) -> bool:
	var building: PlacedBuilding = buildings.get_by_id(id)
	var upgrade: UpgradeDefinition = building.get_next_upgrade()
	if upgrade == null or get_upgrade_lock(upgrade) != null or not get_missing_items(upgrade.cost).is_empty():
		return false
	_pay(upgrade.cost)
	buildings.upgrade(id, free_building)
	progress.add(ObjectiveProgress.get_upgraded_key(building.definition.id))
	return true


## Changes what a machine makes, unless that is locked. The player gets its
## inputs.
func set_recipe(machine: MachineState, recipe: RecipeDefinition) -> void:
	if recipe != machine.recipe and get_recipe_lock(recipe) == null:
		machine.input.move_all_to(player_inventory)
		machine.set_recipe(recipe)


## Changes everything that MachineState.get_settings() returned for a machine of
## the same type.
func apply_settings(machine: MachineState, settings: Dictionary) -> void:
	machine.is_on = settings["is_on"]
	machine.priority = settings["priority"]
	machine.output_limit = settings["output_limit"]
	if settings["recipe"] != null:
		set_recipe(machine, settings["recipe"])
	if machine.dock != null:
		set_dock(machine, settings["is_loading"], settings["filter"])
	if machine.sensor != null:
		sensors.apply(machine, settings["sensor"])


## The same for any building, also filter splitters. Empty if there is nothing to
## set.
func get_building_settings(id: int) -> Dictionary:
	if belts.splitters.has(id):
		return belts.splitters[id].get_settings()
	if not machines.has(id) or (machines[id].is_storage() and machines[id].dock == null):
		return {}
	return machines[id].get_settings()


## For a building of the same type.
func apply_building_settings(id: int, settings: Dictionary) -> void:
	if machines.has(id):
		apply_settings(machines[id], settings)
	else:
		set_filter(belts.splitters[id], settings["filter"], settings["exit"])


## Changes which items take only one exit of a filter splitter, and which one.
func set_filter(splitter: SplitterState, item_ids: Array[StringName], exit: int) -> void:
	splitter.filter = item_ids.slice(0, splitter.building.definition.filter_slots)
	splitter.exit = exit


## Changes whether a loading dock loads or unloads, and what. An empty filter is
## for everything.
func set_dock(machine: MachineState, is_loading: bool, filter: StringName) -> void:
	machine.dock.filter = filter
	if machine.dock.is_loading != is_loading:
		machine.dock.is_loading = is_loading
		# Conveyors lead away from it now, or don't any more.
		belts.invalidate()


## What a building gathers from, or would if it stood there. Null for others.
func get_gather_area(definition: BuildingDefinition, footprint: Rect2i) -> GatherArea:
	return GatherArea.new(gatherables, buildings, definition, footprint) if definition.is_gatherer() else null


## What a hauler could take from a building: what is inside, and what may come.
## In the order of the catalog.
func get_items_to_haul(machine: MachineState) -> Array[StringName]:
	var ids: Array[StringName] = []
	for item: ItemDefinition in ItemCatalog.get_all():
		var may_come: bool = machine.produces.has(item.id)
		if machine.is_storage():
			may_come = machine.can_hold(item.id) and (progress.seen_items.has(item.id) or not machine.input.item_limits.is_empty())
		if may_come or machine.output.get_count(item.id) > 0:
			ids.append(item.id)
	return ids


## Moves up to `amount` items from the player into a machine.
func insert_items(machine: MachineState, item_id: StringName, amount: int) -> void:
	var before: int = player_inventory.get_count(item_id)
	player_inventory.move_to(machine.input, item_id, amount)
	var inserted: int = before - player_inventory.get_count(item_id)
	if inserted > 0:
		progress.add(ObjectiveProgress.get_inserted_key(item_id, machine.definition.id), inserted)


## Whether the player is near a building where gear can be repaired.
func can_repair_gear_here() -> bool:
	return buildings.get_all().any(func(building: PlacedBuilding) -> bool:
		if not building.definition.repairs_gear or building.is_broken():
			return false
		return Grid.get_distance(player_position, building.get_footprint()) <= player_settings.reach)


## Pays for and repairs everything the player wears. Returns false, and takes
## nothing, if nothing needs it, or the player can't afford it or is too far away.
func repair_gear() -> bool:
	var cost: Dictionary[StringName, int] = gear.get_repair_cost()
	if cost.is_empty() or not get_missing_items(cost).is_empty() or not can_repair_gear_here():
		return false
	_pay(cost)
	for slot: StringName in gear.repair_all():
		if Gear.TOOLS.has(slot):
			progress.add(ObjectiveProgress.REPAIRED_TOOL)
	return true


## The vehicle the player would get into now, which may be a wreck. Null if there is
## none, or the player has something else to do.
func get_vehicle_to_enter() -> Vehicle:
	if vehicles.driven != null or is_travelling() or is_sleeping or defenses.has_player_work():
		return null
	return null if can_sleep() else vehicles.find_near(player_position, vehicles.settings.enter_reach)


## Returns false if it is a wreck or drives by itself.
func enter_vehicle(vehicle: Vehicle) -> bool:
	_is_key_spent = true
	if not vehicles.enter(vehicle):
		return false
	player_position = vehicle.position
	is_walking = false
	is_gathering = false
	return true


## The player gets out beside it.
func leave_vehicle() -> void:
	_is_key_spent = true
	player_position = vehicles.get_exit()
	vehicles.leave()


## Moves the vehicle and the player in it. Like walking, this happens in each
## frame and not in tick().
func drive(delta: float, throttle: float, steering: float) -> void:
	if not is_travelling():
		var tiles: int = vehicles.drive(delta, throttle, steering, get_region(), clock.is_night() or weather.is_cold())
		if tiles > 0:
			progress.add(ObjectiveProgress.DRIVEN_TILES, tiles)
		player_position = vehicles.driven.position


## Whether the player can reach a vehicle, to repair or load it.
func is_vehicle_in_reach(vehicle: Vehicle) -> bool:
	return vehicle.get_distance(player_position) <= player_settings.reach


## Puts a new part where one is missing. Returns false, and takes nothing, if none
## is missing, or the player has none or is too far away.
func install_part(vehicle: Vehicle, part: VehiclePart) -> bool:
	var cost: Dictionary[StringName, int] = {part.item.id: 1}
	if vehicle.has_part(part.id) or not get_missing_items(cost).is_empty() or not is_vehicle_in_reach(vehicle):
		return false
	_pay(cost)
	vehicle.set_part(part.id, Vehicle.FULL)
	if not vehicle.is_wreck():
		progress.add(ObjectiveProgress.REPAIRED_VEHICLE)
	return true


## Makes a worn part as good as new. Returns false, and takes nothing, if it
## doesn't need it, or the player can't afford it or is too far away.
func repair_part(vehicle: Vehicle, part: VehiclePart) -> bool:
	var cost: Dictionary[StringName, int] = vehicle.get_repair_cost(part)
	if cost.is_empty() or not get_missing_items(cost).is_empty() or not is_vehicle_in_reach(vehicle):
		return false
	_pay(cost)
	vehicle.set_part(part.id, Vehicle.FULL)
	return true


## Lets a truck drive by itself, or gives it back to the player, with everything it
## has. Returns false if that isn't researched, or it is broken or too far away.
func switch_vehicle(vehicle: Vehicle) -> bool:
	var definition: VehicleDefinition = vehicle.definition
	var other: VehicleDefinition = vehicles.settings.find_vehicle(
		definition.manual_form if definition.is_automatic() else definition.automatic_form)
	if other == null or get_vehicle_lock(other) != null or vehicle.is_wreck() or not is_vehicle_in_reach(vehicle):
		return false
	if vehicles.driven == vehicle:
		leave_vehicle()
	vehicle.become(other)
	vehicles.changed.emit()
	return true


## Whether something solid is on a tile.
func is_solid(tile: Vector2i) -> bool:
	return path_finder.is_solid(tile)


## Removes a building. The player gets its contents, and what was paid for it and
## its upgrades. What a Research Station received stays with the technologies.
func remove_building(id: int) -> void:
	var building: PlacedBuilding = buildings.get_by_id(id)
	if building.definition.is_found:
		return
	var refund: Dictionary[StringName, int] = building.get_refund()
	for item_id: StringName in refund:
		player_inventory.add(item_id, refund[item_id])
	if machines.has(id) and machines[id].research == null:
		machines[id].input.move_all_to(player_inventory)
		machines[id].output.move_all_to(player_inventory)
	if belts.belts.has(id):
		belts.belts[id].move_all_to(player_inventory)
	if belts.splitters.has(id):
		belts.splitters[id].move_all_to(player_inventory)
	buildings.remove(id)


## Places a building again that was removed, with its upgrades and settings, for
## exactly what the player got for it. What was inside stays with the player.
## Returns null, and takes nothing, if it doesn't fit or the player lacks items.
func restore_building(removed: PlacedBuilding, settings: Dictionary) -> PlacedBuilding:
	var cost: Dictionary[StringName, int] = removed.get_refund()
	if not can_place(removed.definition, removed.tile) or is_at_max_count(removed.definition):
		return null
	if cost.keys().any(func(item_id: StringName) -> bool: return player_inventory.get_count(item_id) < cost[item_id]):
		return null
	for item_id: StringName in cost:
		player_inventory.remove(item_id, cost[item_id])
	var building: PlacedBuilding = buildings.place(removed.definition, removed.tile, removed.rotation, removed.is_free)
	for is_upgrade_free: bool in removed.upgrades:
		buildings.upgrade(building.id, is_upgrade_free)
	if removed.damage > 0:
		combat.damage_building(building, removed.damage)
	if not settings.is_empty():
		apply_building_settings(building.id, settings)
	return building


## Whether the player could use some food or water.
func can_consume(need: Survival.Need) -> bool:
	return survival.get_value(need) <= survival_settings.refuse_above


## Eats or drinks one item. Returns what it was, or null if there is none.
func consume(need: Survival.Need) -> ItemDefinition:
	var item: ItemDefinition = _consume_from(player_inventory, need)
	if item != null:
		_restart_hands_free()
	return item


## Uses up one item that helps against what is wrong with the player, against
## injuries first. Returns what it was, or null if nothing helps or is needed.
func use_medicine() -> ItemDefinition:
	for item: ItemDefinition in ItemCatalog.get_all():
		if player_inventory.get_count(item.id) > 0 and ailments.can_treat(item):
			player_inventory.remove(item.id, 1)
			_treat(item)
			return item
	return null


## Uses up one item that restores health, which also cures an injury. Returns what
## it was, or null if there is none or the player is well.
func use_medkit() -> ItemDefinition:
	for item: ItemDefinition in ItemCatalog.get_all():
		if item.restores_health() and player_inventory.get_count(item.id) > 0 and needs_medkit():
			player_inventory.remove(item.id, 1)
			_treat(item)
			return item
	return null


func needs_medkit() -> bool:
	return ailments.is_injured or survival.get_value(Survival.Need.HEALTH) < 100.0


func has_medkit() -> bool:
	return player_inventory.get_item_ids().any(
		func(item_id: StringName) -> bool: return ItemCatalog.find(item_id).restores_health())


## Whether the player carries what finds radiation.
func has_detector() -> bool:
	return player_inventory.get_count(ailments.settings.detector_item) > 0


## Whether the player can sleep here and now by holding the gather key.
func can_sleep() -> bool:
	return clock.is_night() and not survival.is_losing_health() and not ailments.is_critical() and get_near_shelter() != null


## The nearest shelter the player stands beside, or null.
func get_near_shelter() -> PlacedBuilding:
	var nearest: PlacedBuilding = null
	var nearest_distance: float = player_settings.gather_reach
	for id: int in _heaters:
		var building: PlacedBuilding = buildings.get_by_id(id)
		if building.definition.is_shelter and not building.is_broken():
			var distance: float = Grid.get_distance(player_position, building.get_footprint())
			if distance < nearest_distance or (nearest == null and distance == nearest_distance):
				nearest = building
				nearest_distance = distance
	return nearest


func get_shelters() -> Array[PlacedBuilding]:
	var shelters: Array[PlacedBuilding] = []
	for id: int in _heaters:
		var building: PlacedBuilding = buildings.get_by_id(id)
		if building.definition.is_shelter:
			shelters.append(building)
	return shelters


func get_travel_problem(shelter: PlacedBuilding) -> TravelProblem:
	if _get_departure_shelter(shelter) == null:
		var is_there: bool = Grid.get_distance(player_position, shelter.get_footprint()) <= player_settings.travel_reach
		return TravelProblem.ALREADY_THERE if is_there else TravelProblem.NO_SHELTER
	if clock.is_night():
		return TravelProblem.NIGHT
	if get_travel_ticks(shelter) >= clock.get_ticks_until_night():
		return TravelProblem.TOO_FAR_TODAY
	return TravelProblem.NONE


## Game time that the trip from the player to a shelter takes.
func get_travel_ticks(shelter: PlacedBuilding) -> int:
	var distance: float = player_position.distance_to(shelter.get_footprint().get_center())
	return maxi(ceili(distance / 100.0 * player_settings.travel_seconds * TICKS_PER_SECOND), 1)


## Returns false if the player can't go there now.
func start_travel(shelter: PlacedBuilding) -> bool:
	if is_travelling() or get_travel_problem(shelter) != TravelProblem.NONE:
		return false
	vehicles.leave()
	_travel_target = shelter
	_travel_ticks = get_travel_ticks(shelter)
	is_walking = false
	is_gathering = false
	is_sleeping = false
	travel_started.emit()
	return true


func is_travelling() -> bool:
	return _travel_target != null


## The tile nearest to a grid position that has nothing solid on it.
func find_free_tile(near: Vector2) -> Vector2i:
	return path_finder.find_free_tile(near)


## Where the player is.
func get_region() -> RegionDefinition:
	return world_data.get_region(Vector2i(player_position.floor()).clamp(Vector2i.ZERO, world_data.size - Vector2i.ONE))


## How fast the player walks compared to normal.
func get_walk_speed() -> float:
	var is_on_road: bool = path_finder.is_on_road(Vector2i(player_position.floor()))
	return research.walk_speed * (player_settings.road_speed if is_on_road else 1.0) * gear.get_walk_share() * ailments.get_walk_share() * survival.get_speed()


## Null if the generator has no fuel.
func get_power_network(generator: MachineState) -> PowerSolver.Network:
	return _power.get_network(generator)


## Networks of generators with coal, as of the last tick.
func get_power_networks() -> Array[PowerSolver.Network]:
	return _power.get_networks()


## The network that would power a machine, or null if none reaches it.
func get_reachable_network(machine: MachineState) -> PowerSolver.Network:
	return _power.get_reachable_network(machine)


## What a generator or solar panel can supply in this weather.
func get_power_output(machine: MachineState) -> int:
	var output: int = machine.building.get_power_output()
	return roundi(output * weather.get_solar_share()) if machine.definition.needs_daylight else output


func get_power_poles() -> Array[PlacedBuilding]:
	return _poles.values()


## Power buildings a new one would share a network with if it stood there,
## whether they have fuel or not.
func get_joined_power_buildings(definition: BuildingDefinition, footprint: Rect2i) -> Array[PlacedBuilding]:
	return buildings.get_all().filter(
		func(other: PlacedBuilding) -> bool:
			if other.definition.power_output_kw == 0 and not other.definition.is_power_pole():
				return false
			return PowerSolver.are_joined(definition, footprint, other.definition, other.get_footprint())
	)


func to_dictionary() -> Dictionary:
	var saved: Dictionary = {"world": world_data.to_dictionary()}
	saved.merge(buildings.to_dictionary())
	var entries: Array[Dictionary] = []
	for machine: MachineState in machines.values():
		entries.append(machine.to_dictionary())
	saved["machines"] = entries
	var belt_entries: Array[Dictionary] = []
	for belt: BeltState in belts.belts.values():
		belt_entries.append(belt.to_dictionary())
	saved["belts"] = belt_entries
	var splitter_entries: Array[Dictionary] = []
	for splitter: SplitterState in belts.splitters.values():
		splitter_entries.append(splitter.to_dictionary())
	saved["splitters"] = splitter_entries
	saved["second_ticks"] = _second_ticks
	saved["gatherables"] = gatherables.to_array()
	saved["changed_gatherables"] = gatherables.get_changed()
	saved["ruins"] = ruins.to_array()
	saved["removed_props"] = props.to_array()
	saved["explored"] = exploration.to_array()
	saved["player_inventory"] = player_inventory.to_dictionary()
	saved["gear"] = gear.to_dictionary()
	saved["ailments"] = ailments.to_dictionary()
	saved["progress"] = progress.to_dictionary()
	saved["research"] = research.to_dictionary()
	saved["production"] = production.to_dictionary()
	saved["clock"] = clock.ticks
	saved["survival"] = survival.to_dictionary()
	saved["surviving_night"] = _is_surviving_night
	saved["hands_free_ticks"] = _hands_free_ticks
	var supplied: Array[String] = []
	for need: Survival.Need in Survival.NAMES:
		if _supplied_needs.has(need):
			supplied.append(Survival.NAMES[need])
	saved["supplied_needs"] = supplied
	saved["playtime"] = int(playtime)
	saved["markers"] = markers.to_array()
	saved["weather"] = weather.to_value()
	saved["workers"] = workers.to_dictionary()
	saved["combat"] = combat.to_dictionary()
	saved["story"] = story.to_dictionary()
	saved["vehicles"] = vehicles.to_dictionary()
	saved["player_position"] = [player_position.x, player_position.y]
	return saved


## Replaces everything with a saved state. If anything in `saved` is invalid,
## returns false and changes nothing.
func load_dictionary(saved: Dictionary) -> bool:
	var saved_world: WorldData = WorldData.read(saved.get("world"), world_data)
	if saved_world == null:
		return false
	var loaded := Simulation.new(saved_world)
	if not loaded._read(saved):
		return false
	var is_other_world: bool = saved_world != world_data
	if is_other_world:
		_change_world(saved_world)
	workers.clear()
	combat.clear()
	buildings.replace_with(loaded.buildings)
	# Before the machines, whose speed depends on them.
	research.copy_from(loaded.research)
	weather.copy_from(loaded.weather)
	workers.copy_from(loaded.workers)
	combat.copy_from(loaded.combat)
	for id: int in machines:
		machines[id].copy_from(loaded.machines[id])
	for id: int in belts.belts:
		belts.belts[id].copy_from(loaded.belts.belts[id])
	for id: int in belts.splitters:
		belts.splitters[id].copy_from(loaded.belts.splitters[id])
	# The docks say now where conveyors lead away.
	belts.invalidate()
	_second_ticks = loaded._second_ticks
	production.copy_from(loaded.production)
	gatherables.copy_from(loaded.gatherables)
	gathering.reset()
	ruins.copy_from(loaded.ruins)
	props.copy_from(loaded.props)
	exploration.copy_from(loaded.exploration)
	_seen_from = Vector2i(-1, -1)
	clock.ticks = loaded.clock.ticks
	survival.copy_from(loaded.survival)
	_is_surviving_night = loaded._is_surviving_night
	_hands_free_ticks = loaded._hands_free_ticks
	_supplied_needs = loaded._supplied_needs
	is_sleeping = false
	_travel_target = null
	# Before the progress, which says which objectives there are.
	vehicles.copy_from(loaded.vehicles)
	markers.copy_from(loaded.markers)
	progress.copy_from(loaded.progress)
	story.copy_from(loaded.story)
	player_inventory.copy_from(loaded.player_inventory)
	gear.copy_from(loaded.gear)
	ailments.copy_from(loaded.ailments)
	playtime = loaded.playtime
	# Older saves don't say, so the player stays, but not in another world.
	if saved["player_position"] != null or is_other_world:
		player_position = loaded.player_position
	if vehicles.driven != null:
		player_position = vehicles.driven.position
	workers.changed.emit()
	return true


## Leaves nothing in the new world, for loading a game into it.
func _change_world(new_world: WorldData) -> void:
	vehicles.clear()
	buildings.clear()
	world_data = new_world
	buildings.world_data = new_world
	gathering.world_data = new_world
	gatherables.change_world(new_world)
	ruins.change_world(new_world)
	props.change_world(new_world)
	radiation.change_world(new_world)
	progress.has_places = new_world.has_places()
	world_changed.emit()


## Machines and belts without a saved entry stay empty.
func _read(saved: Dictionary) -> bool:
	# Read before the buildings, which clear the tiles they stand on.
	var is_older: bool = saved.has("missing_gatherables")
	if is_older and not gatherables.read_missing(saved["missing_gatherables"]):
		return false
	if not is_older and not gatherables.read_changed(saved.get("changed_gatherables")):
		return false
	if not gatherables.read(saved.get("gatherables")) or not buildings.load_dictionary(saved):
		return false
	if not ruins.read(saved.get("ruins"), world_data, buildings, story.settings.last_tower) or not saved.has("explored"):
		return false
	if not props.read(saved.get("removed_props"), buildings):
		return false
	if is_older and saved["missing_gatherables"] == null:
		_leave_out_new_gatherables()
	# Before the machines, whose speed depends on them.
	if not saved.has("workers") or (saved["workers"] != null and not workers.read(saved["workers"])):
		return false
	if not saved.has("combat") or (saved["combat"] != null and not combat.read(saved["combat"])):
		return false
	if not saved.has("weather") or not weather.read(saved["weather"]):
		return false
	if not saved.has("research") or (saved["research"] != null and not research.read(saved["research"])):
		return false
	if not _read_states(saved.get("splitters"), belts.splitters):
		return false
	if not _read_states(saved.get("machines"), machines) or not _read_states(saved.get("belts"), belts.belts):
		return false
	if not sensors.is_valid():
		return false
	var saved_ticks: Variant = saved.get("second_ticks")
	if not JsonValues.is_whole_number(saved_ticks) or saved_ticks < 0 or saved_ticks >= TICKS_PER_SECOND:
		return false
	_second_ticks = int(saved_ticks)
	if not saved.has("production") or not production.read(saved["production"]):
		return false
	if not markers.read(saved.get("markers"), world_data):
		return false
	if not _read_survival(saved) or not _read_hands_free(saved) or not _read_session(saved):
		return false
	if not player_inventory.read(saved.get("player_inventory")) or not saved.has("progress"):
		return false
	if not saved.has("gear") or (saved["gear"] != null and not gear.read(saved["gear"])):
		return false
	if not saved.has("ailments") or (saved["ailments"] != null and not ailments.read(saved["ailments"])):
		return false
	if saved["progress"] == null:
		_estimate_progress()
	elif not progress.read(saved["progress"]):
		return false
	if saved["research"] == null:
		_estimate_research()
	if saved["workers"] == null:
		workers.turn_on()
	if saved["explored"] == null:
		_estimate_exploration()
	elif not exploration.read(saved["explored"]):
		return false
	if not saved.has("vehicles"):
		return false
	if saved["vehicles"] == null:
		vehicles.add_wrecks_at_edge(world_data, exploration)
	elif not vehicles.read(saved["vehicles"], world_data):
		return false
	for kind: Variant in saved.get("added_vehicles", []):
		_add_later_wrecks(vehicles.settings.find_vehicle(kind))
	if not trucks.are_routes_valid():
		return false
	if not saved.has("story"):
		return false
	if saved["story"] == null:
		_estimate_story()
	elif not story.read(saved["story"]):
		return false
	return true


func _read_survival(saved: Dictionary) -> bool:
	var saved_clock: Variant = saved.get("clock")
	var is_surviving: Variant = saved.get("surviving_night")
	if not JsonValues.is_whole_number(saved_clock) or saved_clock < 0 or not is_surviving is bool:
		return false
	clock.ticks = int(saved_clock)
	_is_surviving_night = is_surviving
	return survival.read(saved.get("survival"))


func _read_session(saved: Dictionary) -> bool:
	var saved_playtime: Variant = saved.get("playtime")
	if not JsonValues.is_whole_number(saved_playtime) or saved_playtime < 0 or not saved.has("player_position"):
		return false
	playtime = saved_playtime
	var saved_position: Variant = saved["player_position"]
	if saved_position == null:
		return true
	if not saved_position is Array or saved_position.size() != 2:
		return false
	if not saved_position[0] is float or not saved_position[1] is float:
		return false
	player_position = Vector2(saved_position[0], saved_position[1])
	return world_data.has_tile(Vector2i(player_position.floor()))


func _read_hands_free(saved: Dictionary) -> bool:
	var saved_ticks: Variant = saved.get("hands_free_ticks")
	var supplied: Variant = saved.get("supplied_needs")
	if not JsonValues.is_whole_number(saved_ticks) or saved_ticks < 0 or not supplied is Array:
		return false
	_hands_free_ticks = int(saved_ticks)
	for need_name: Variant in supplied:
		var need: Variant = Survival.NAMES.find_key(need_name) if need_name is String else null
		if need == null:
			return false
		_supplied_needs[need] = true
	return true


## For saves from before version 6, which didn't count anything.
func _estimate_progress() -> void:
	for building: PlacedBuilding in buildings.get_all():
		_count_built(building)
	var inventories: Array[Inventory] = [player_inventory]
	for machine: MachineState in machines.values():
		inventories.append(machine.input)
		if not machine.is_storage():
			inventories.append(machine.output)
	for item: ItemDefinition in ItemCatalog.get_all():
		var held: int = 0
		for inventory: Inventory in inventories:
			held += inventory.get_count(item.id)
		if held > 0:
			progress.seen_items[item.id] = true
			var is_gatherable: bool = GatherableCatalog.get_all().any(
				func(gatherable: GatherableDefinition) -> bool: return gatherable.item_id == item.id
			)
			var is_product: bool = BuildingCatalog.get_all().any(
				func(definition: BuildingDefinition) -> bool:
					return definition.get_recipes().any(
						func(recipe: RecipeDefinition) -> bool: return recipe.outputs.has(item.id)
					)
			)
			if is_gatherable:
				progress.add(ObjectiveProgress.get_gathered_key(item.id), held)
			if is_product:
				progress.add(ObjectiveProgress.get_made_key(item.id), held)
	progress.complete_from_buildings()


## For saves from before version 10. Whatever is in use, or ever was, counts as
## researched, so that nothing the player had is locked.
func _estimate_research() -> void:
	var used: Array[TechnologyDefinition] = []
	for building: PlacedBuilding in buildings.get_all():
		used.append(TechnologyCatalog.find_for_building(building.definition.id))
		for index: int in building.upgrades.size():
			used.append(TechnologyCatalog.find_for_upgrade(building.definition.upgrades[index].id))
	for machine: MachineState in machines.values():
		if machine.recipe != null:
			used.append(TechnologyCatalog.find_for_recipe(machine.recipe.id))
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		if progress.has_counted(ObjectiveProgress.get_built_key(definition.id)):
			used.append(TechnologyCatalog.find_for_building(definition.id))
		if progress.has_counted(ObjectiveProgress.get_upgraded_key(definition.id)):
			used.append(TechnologyCatalog.find_for_upgrade(definition.upgrades[0].id))
		for recipe: RecipeDefinition in definition.get_recipes():
			for item_id: StringName in recipe.outputs:
				if progress.has_counted(ObjectiveProgress.get_made_key(item_id)):
					used.append(TechnologyCatalog.find_for_recipe(recipe.id))
	for technology: TechnologyDefinition in used:
		if technology != null:
			research.mark_researched(technology)


## For saves from before version 14. What regions added only grows on free tiles.
func _leave_out_new_gatherables() -> void:
	for tile: Vector2i in world_data.added_gatherables:
		for near: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, Vector2i.ONE).grow(1)):
			if buildings.get_at(near) != null or ruins.get_at(near) != null:
				gatherables.set_exists(tile, false)


## For saves from before version 13. The player has been where the buildings are.
func _estimate_exploration() -> void:
	_look_around()
	for building: PlacedBuilding in buildings.get_all():
		exploration.reveal(building.tile, exploration_settings.sight)


## For saves from before a kind of vehicle. Beside roads, if there are any.
func _add_later_wrecks(kind: VehicleDefinition) -> void:
	var generated := world_data as GeneratedWorld
	if generated != null and generated.dressing != null:
		vehicles.add_wrecks(generated, kind)
	else:
		vehicles.add_wrecks_at_edge(world_data, exploration, kind)


## For saves from before version 21. What was found in the ruins searched so far,
## and what the survivor would have written.
func _estimate_story() -> void:
	for event: StringName in story.get_known_events():
		if progress.has_counted(event):
			story.recall(event)
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if research.is_done(technology):
			story.recall(ObjectiveProgress.get_researched_key(technology.id))
	if clock.get_day() > 1 or clock.is_night():
		story.recall(Story.NIGHT_STARTED)
	if DepositCatalog.get_all().any(func(deposit: DepositDefinition) -> bool:
		return progress.has_counted(ObjectiveProgress.get_made_key(deposit.item_id))
	):
		story.recall(Story.DRILL_WORKED)
	if progress.has_conveyed():
		story.recall(Story.CONVEYOR_DELIVERED)
	if _is_shelter_fed():
		story.recall(Story.SHELTER_FED)
	for ruin: RuinData.Ruin in ruins.get_all():
		if ruin.is_searched:
			story.recall_ruin(ruin.definition.kind, _get_logs_per_ruin())
			if ruin.definition.kind == RuinDefinition.Kind.TOWER:
				story.recall(Story.TOWER_SEARCHED)
	if progress.has_counted(ObjectiveProgress.CALLED_FOR_HELP):
		story.recall(Story.BEACON_POWERED)
	# They weren't counted, but the last one left a marker.
	if not progress.has_counted(ObjectiveProgress.DIED) and markers.get_all().size() > markers.get_count():
		progress.add(ObjectiveProgress.DIED)


## On free ground far from the start, where the player can't see it appear. If no
## place is found, the next morning tries again.
func _add_last_tower() -> void:
	var settings: StorySettings = story.settings
	var random := RandomNumberGenerator.new()
	random.seed = world_data.world_seed + clock.ticks
	var distance: float = settings.last_tower_distance * maxi(world_data.size.x, world_data.size.y)
	for attempt: int in LAST_TOWER_ATTEMPTS:
		var tile := Vector2i(random.randi_range(2, world_data.size.x - 3), random.randi_range(2, world_data.size.y - 3))
		if tile.distance_to(world_data.start_tile) < distance or Vector2(tile).distance_to(player_position) < settings.last_tower_player_distance:
			continue
		var is_free: bool = Grid.get_footprint_tiles(Rect2i(tile, settings.last_tower.footprint).grow(1)).all(
			func(near: Vector2i) -> bool:
				if buildings.get_at(near) != null or ruins.get_at(near) != null:
					return false
				if props.get_at(near) != null or world_data.has_road(near) or vehicles.is_on(Rect2i(near, Vector2i.ONE)):
					return false
				return gatherables.find_in_layout(near) == null and world_data.get_deposit_index(near) < 0
		)
		if is_free:
			ruins.add(settings.last_tower, tile)
			return


## For the story, until both have happened.
func _listen_to_power(generators: Array[MachineState], consumers: Array[MachineState]) -> void:
	if not story.has_happened(Story.GENERATORS_RUNNING) and generators.size() >= story.settings.generators_heard:
		var running: int = 0
		for generator: MachineState in generators:
			running += int(generator.status == MachineState.Status.WORKING and not generator.definition.needs_daylight)
		if running >= story.settings.generators_heard:
			story.happen(Story.GENERATORS_RUNNING)
	if not story.has_happened(Story.BEACON_POWERED):
		for machine: MachineState in consumers:
			if machine.definition.is_beacon and machine.status == MachineState.Status.WORKING:
				story.happen(Story.BEACON_POWERED)


## Whether conveyors have brought both food and clean water to a shelter.
func _is_shelter_fed() -> bool:
	return [&"food", &"clean_water"].all(func(item_id: StringName) -> bool:
		return progress.has_counted(ObjectiveProgress.get_conveyed_key(item_id, ObjectiveProgress.SHELTER)))


## Small worlds have too few ruins for one log in each.
func _get_logs_per_ruin() -> int:
	var side: int = maxi(world_data.size.x, world_data.size.y)
	return story.settings.logs_per_ruin_in_small_world if side <= story.settings.small_world_side else story.settings.logs_per_ruin


func _get_lock(technology: TechnologyDefinition) -> TechnologyDefinition:
	return null if free_building or technology == null or research.is_done(technology) else technology


func _pay(cost: Dictionary[StringName, int]) -> void:
	if not free_building:
		for item_id: StringName in cost:
			player_inventory.remove(item_id, cost[item_id])


func _count_built(building: PlacedBuilding) -> void:
	var built_key: StringName = ObjectiveProgress.get_built_key(building.definition.id)
	progress.add(built_key)
	story.happen(built_key)
	var deposit: DepositDefinition = world_data.get_deposit_under(building.get_footprint())
	if building.definition.is_drill() and deposit != null:
		for kind: StringName in deposit.counts_as:
			progress.add(ObjectiveProgress.get_built_on_key(building.definition.id, kind))


## Call when a machine has completed a cycle.
func _count_products(machine: MachineState) -> void:
	if machine.definition.is_beacon:
		var is_first: bool = not progress.has_counted(ObjectiveProgress.CALLED_FOR_HELP)
		progress.add(ObjectiveProgress.CALLED_FOR_HELP)
		if is_first:
			story.end()
			help_called.emit()
	if machine.definition.is_drill():
		story.happen(Story.DRILL_WORKED)
	for item_id: StringName in machine.produces:
		var made_key: StringName = ObjectiveProgress.get_made_key(item_id)
		progress.add(made_key, machine.produces[item_id])
		story.happen(made_key)
		production.record(item_id, machine.produces[item_id])
		var item_gear: GearDefinition = ItemCatalog.find(item_id).gear
		if item_gear != null and Gear.TOOLS.has(item_gear.slot):
			progress.add(ObjectiveProgress.MADE_TOOL, machine.produces[item_id])
		if machine.was_conveyor_fed:
			progress.add(ObjectiveProgress.get_conveyor_fed_key(item_id), machine.produces[item_id])


## `states` maps building IDs to MachineStates, BeltStates or SplitterStates.
func _read_states(entries: Variant, states: Dictionary) -> bool:
	if not entries is Array:
		return false
	var seen: Dictionary[int, bool] = {}
	for entry: Variant in entries:
		if not entry is Dictionary or not JsonValues.is_whole_number(entry.get("id")):
			return false
		var id := int(entry["id"])
		if seen.has(id) or not states.has(id) or not states[id].read(entry):
			return false
		seen[id] = true
	return true


func _tick_clock() -> void:
	clock.ticks += 1
	var notice_ticks: int = roundi(survival_settings.night_notice_seconds * TICKS_PER_SECOND)
	if clock.get_day() == 1 and clock.get_ticks_until_night() == notice_ticks:
		night_noticed.emit()
	if clock.is_morning():
		story.pass_morning()
		if story.mornings >= story.settings.last_tower_morning and ruins.get_added() == null:
			_add_last_tower()
	if clock.is_nightfall():
		_is_surviving_night = true
		story.happen(Story.NIGHT_STARTED)
	elif clock.is_morning() and _is_surviving_night:
		_is_surviving_night = false
		progress.add(ObjectiveProgress.SURVIVED_NIGHT)
		story.happen(ObjectiveProgress.SURVIVED_NIGHT)


func _look_around() -> void:
	var tile := Vector2i(player_position.floor())
	if tile != _seen_from:
		_seen_from = tile
		exploration.reveal(tile, exploration_settings.sight)


func _update_sleep() -> void:
	is_sleeping = is_gathering and not is_walking and can_sleep() and not defenses.has_player_work()
	if is_sleeping:
		_is_key_spent = true
	elif not is_gathering:
		_is_key_spent = false


func _is_warm() -> bool:
	for id: int in _heaters:
		if not machines.has(id) or machines[id].is_running():
			var footprint: Rect2i = buildings.get_by_id(id).get_footprint()
			if Grid.get_distance(player_position, footprint) <= survival_settings.warmth_reach:
				return true
	return false


func _treat(item: ItemDefinition) -> void:
	ailments.treat(item)
	survival.change(Survival.Need.HEALTH, item.health_change)
	item_consumed.emit(item)


## Uses up one item for a need: meals first, and then the healthiest. Null if there
## is none.
func _consume_from(inventory: Inventory, need: Survival.Need) -> ItemDefinition:
	var best: ItemDefinition = null
	for item: ItemDefinition in ItemCatalog.get_all():
		var amount: float = item.food if need == Survival.Need.FOOD else item.water
		if amount > 0.0 and inventory.get_count(item.id) > 0:
			if best == null or _is_better(item, best):
				best = item
	if best != null:
		inventory.remove(best.id, 1)
		survival.change(need, best.food if need == Survival.Need.FOOD else best.water)
		survival.change_health_by_item(best.health_change)
		survival.feed_well(best.well_fed_seconds)
		item_consumed.emit(best)
	return best


static func _is_better(item: ItemDefinition, other: ItemDefinition) -> bool:
	if item.well_fed_seconds != other.well_fed_seconds:
		return item.well_fed_seconds > other.well_fed_seconds
	return item.health_change > other.health_change


## Eats and drinks from the nearest shelter that has something.
func _use_supplies() -> void:
	for need: Survival.Need in [Survival.Need.FOOD, Survival.Need.WATER]:
		if survival.get_value(need) >= survival_settings.supply_below:
			continue
		for shelter: MachineState in _get_supplies_in_reach():
			if shelter.building.is_broken():
				continue
			var item: ItemDefinition = _consume_from(shelter.input, need)
			if item != null:
				_supplied_needs[need] = true
				supply_used.emit(item)
				break


## Nearest first.
func _get_supplies_in_reach() -> Array[MachineState]:
	var shelters: Array[MachineState] = []
	var distances: Dictionary[MachineState, float] = {}
	for id: int in _suppliers:
		var distance: float = Grid.get_distance(player_position, machines[id].building.get_footprint())
		if distance <= survival_settings.supply_reach:
			shelters.append(machines[id])
			distances[machines[id]] = distance
	shelters.sort_custom(func(a: MachineState, b: MachineState) -> bool: return distances[a] < distances[b])
	return shelters


## A whole day only counts once shelters supplied both food and water in it, so
## that ignoring all needs for that long isn't enough.
func _count_hands_free() -> void:
	_hands_free_ticks += 1
	var minutes: int = _hands_free_ticks / (60 * TICKS_PER_SECOND)
	if not _supplied_needs.has(Survival.Need.FOOD) or not _supplied_needs.has(Survival.Need.WATER):
		var day_minutes: int = roundi((survival_settings.day_seconds + survival_settings.night_seconds) / 60.0)
		minutes = mini(minutes, day_minutes - 1)
	progress.set_count(ObjectiveProgress.HANDS_FREE_MINUTES, minutes)


func _restart_hands_free() -> void:
	_hands_free_ticks = 0
	_supplied_needs.clear()
	progress.set_count(ObjectiveProgress.HANDS_FREE_MINUTES, 0)


## The nearest shelter to start from, or null.
func _get_departure_shelter(target: PlacedBuilding) -> PlacedBuilding:
	var nearest: PlacedBuilding = null
	var nearest_distance: float = player_settings.travel_reach
	for shelter: PlacedBuilding in get_shelters():
		var distance: float = Grid.get_distance(player_position, shelter.get_footprint())
		if shelter != target and distance <= nearest_distance:
			nearest = shelter
			nearest_distance = distance
	return nearest


func _arrive() -> void:
	player_position = _get_place_at(_travel_target)
	_travel_target = null
	gathering.reset()
	_look_around()
	travel_finished.emit()


## In front of a shelter.
func _get_place_at(shelter: PlacedBuilding) -> Vector2:
	var near: Vector2 = Vector2(shelter.get_footprint().end) + Vector2(0.5, -0.5)
	return Vector2(find_free_tile(near)) + Vector2(0.5, 0.5)


## Buildings and time are not affected.
func _respawn_player() -> void:
	var died_at: Vector2i = Vector2i(player_position.floor()).clamp(Vector2i.ZERO, world_data.size - Vector2i.ONE)
	progress.add(ObjectiveProgress.DIED)
	markers.mark_death(died_at, "Died on day %d" % clock.get_day())
	_travel_target = null
	vehicles.leave()
	var lost: Dictionary[StringName, int] = {}
	for item_id: StringName in player_inventory.get_item_ids():
		var amount: int = player_inventory.get_count(item_id) * survival_settings.lost_percent / 100
		if amount > 0:
			lost[item_id] = amount
			player_inventory.remove(item_id, amount)
	if story.has_happened(ObjectiveProgress.get_made_key(&"steel")):
		story.happen(Story.DIED_AFTER_STEEL)
	survival.reset()
	ailments.clear()
	_restart_hands_free()
	_is_surviving_night = false
	is_sleeping = false
	gathering.reset()
	# The newest shelter has the highest ID.
	var shelter: PlacedBuilding = null
	for other: PlacedBuilding in get_shelters():
		if shelter == null or other.id > shelter.id:
			shelter = other
	if shelter != null:
		player_position = _get_place_at(shelter)
	else:
		player_position = Vector2(find_free_tile(Vector2(world_data.start_tile) + Vector2(0.5, 0.5))) + Vector2(0.5, 0.5)
	player_died.emit(lost, shelter != null)


## Whether the player, a worker or a vehicle is on a tile.
func _is_anyone_on(tile: Vector2i) -> bool:
	if vehicles.is_on(Rect2i(tile, Vector2i.ONE)):
		return true
	return workers.is_on_tile(tile) or Grid.get_distance(player_position, Rect2i(tile, Vector2i.ONE)) < PLAYER_RADIUS


func _on_ruin_searched(ruin: RuinData.Ruin) -> void:
	var is_first: bool = ruin.searches == 0
	ruins.mark_searched(ruin)
	for item_id: StringName in ruin.definition.items:
		player_inventory.add(item_id, ruin.definition.items[item_id])
	if ruin.definition.reveal_radius > 0:
		exploration.reveal(ruin.tile, ruin.definition.reveal_radius)
	progress.add(ObjectiveProgress.get_searched_key(ruin.definition.id))
	if is_first:
		_count_ruin(ruin)
	ruin_searched.emit(ruin)
	if ruin.definition.has_technology and ruin.is_searched:
		_find_technology()


## Only for the first search of a ruin.
func _count_ruin(ruin: RuinData.Ruin) -> void:
	progress.add(ObjectiveProgress.SEARCHED_RUIN)
	if ruin.is_added:
		story.find_last_log()
	elif not ruin.definition.is_small:
		story.search_ruin(ruin.definition.kind, _get_logs_per_ruin())
	if ruin.definition.kind == RuinDefinition.Kind.TOWER:
		story.happen(Story.TOWER_SEARCHED)


## Finishes the technology being worked on, or else the first one that can be. The
## player gets back what it had received.
func _find_technology() -> void:
	var found: TechnologyDefinition = research.current
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if found == null and research.get_state(technology) == Research.State.AVAILABLE:
			found = technology
	if found == null:
		return
	research.get_items(found).move_all_to(player_inventory)
	research.mark_researched(found)
	research.finished.emit(found)
	technology_found.emit(found)


func _on_vehicles_changed() -> void:
	progress.has_vehicles = not vehicles.get_all().is_empty()


## Its items count as gathered.
func _on_prop_dismantled(prop: PropData.Prop) -> void:
	for item_id: StringName in prop.definition.items:
		var amount: int = prop.definition.items[item_id]
		player_inventory.add(item_id, amount)
		progress.add(ObjectiveProgress.get_gathered_key(item_id), amount)
	prop_dismantled.emit(prop)
	props.remove(prop)


## The building in its place was never paid for as one, so it is free.
func _on_prop_repaired(prop: PropData.Prop) -> void:
	_pay(prop.definition.repair_cost)
	prop_repaired.emit(prop)
	props.remove(prop)
	buildings.place(BuildingCatalog.find(prop.definition.becomes), prop.tile, 0, true)
	progress.add(ObjectiveProgress.REPAIRED_PUMP)


func _on_building_added(building: PlacedBuilding) -> void:
	for tile: Vector2i in Grid.get_footprint_tiles(building.get_footprint()):
		gatherables.clear(tile)
	_power.invalidate()
	belts.invalidate()
	if building.definition.gives_warmth:
		_heaters[building.id] = true
	if not building.definition.supply_capacity.is_empty():
		_suppliers[building.id] = true
	if building.definition.is_belt():
		belts.belts[building.id] = BeltState.new(building)
	if building.definition.is_splitter():
		belts.splitters[building.id] = SplitterState.new(building)
	if building.definition.is_power_pole():
		_poles[building.id] = building
	if building.definition.holds_items():
		var deposit: DepositDefinition = world_data.get_deposit_under(building.get_footprint())
		var gather_area: GatherArea = get_gather_area(building.definition, building.get_footprint())
		machines[building.id] = MachineState.new(building, deposit, gather_area, research)
		_apply_effects_to(machines[building.id])
		if building.definition.is_dock():
			machines[building.id].dock.number = depots.get_free_number()
		if building.definition.is_sensor():
			sensors.add(machines[building.id])


func _on_building_removed(building: PlacedBuilding) -> void:
	_power.invalidate()
	belts.invalidate()
	_heaters.erase(building.id)
	_suppliers.erase(building.id)
	machines.erase(building.id)
	belts.belts.erase(building.id)
	belts.splitters.erase(building.id)
	_poles.erase(building.id)
	sensors.remove(building.id)


func _on_item_delivered(machine: MachineState, item_id: StringName) -> void:
	# Every kind of generator counts as one.
	var building_id: StringName = ObjectiveProgress.GENERATOR if machine.is_generator() else machine.definition.id
	progress.add(ObjectiveProgress.get_conveyed_key(item_id, building_id))
	story.happen(Story.CONVEYOR_DELIVERED)
	if machine.definition.is_shelter and _is_shelter_fed():
		story.happen(Story.SHELTER_FED)


func _on_player_inventory_changed() -> void:
	for item_id: StringName in player_inventory.get_item_ids():
		progress.seen_items[item_id] = true


func _on_building_changed(_building: PlacedBuilding) -> void:
	belts.invalidate()


func _on_health_changed(_building: PlacedBuilding, was_switched: bool) -> void:
	if was_switched:
		_power.invalidate()


## Without broken ones.
func _get_working_poles() -> Array[PlacedBuilding]:
	if not combat.damaged.keys().any(func(id: int) -> bool: return _poles.has(id)):
		return _poles.values()
	return _poles.values().filter(func(pole: PlacedBuilding) -> bool: return not pole.is_broken())


func _on_building_upgraded(building: PlacedBuilding) -> void:
	_power.invalidate()
	belts.invalidate()
	if machines.has(building.id):
		machines[building.id].update_duration()


func _on_gear_changed() -> void:
	progress.has_wear = gear.has_wear
	_update_warmth_time()


func _update_warmth_time() -> void:
	survival.warmth_time = research.warmth_time * gear.get_warmth_time()


func _on_research_changed() -> void:
	gathering.speed = research.hand_speed
	_update_warmth_time()
	for machine: MachineState in machines.values():
		if machine.research != null:
			machine.follow_research()
		else:
			_apply_effects_to(machine)


func _apply_effects_to(machine: MachineState) -> void:
	if machine.research == null and not machine.is_storage():
		var speed: float = research.machine_speed * workers.get_speed(machine.building.id)
		if machine.definition.collects_rain:
			speed *= weather.get_rain_rate()
		machine.set_effects(research.get_output_factor(machine.definition.id), speed)


func _on_weather_changed() -> void:
	_power.solar_share = weather.get_solar_share()
	for machine: MachineState in machines.values():
		if machine.definition.collects_rain:
			_apply_effects_to(machine)


func _on_workers_changed() -> void:
	progress.has_workers = workers.is_on
	progress.set_count(ObjectiveProgress.WORKERS_WITH_JOBS, workers.count_jobs())
	story.staff = 1 + workers.get_all().size()


func _on_worker_speed_changed(building_id: int) -> void:
	# Not after it was removed.
	if machines.has(building_id):
		_apply_effects_to(machines[building_id])


func _on_research_finished(technology: TechnologyDefinition) -> void:
	progress.add(ObjectiveProgress.RESEARCHED)
	progress.add(ObjectiveProgress.get_researched_key(technology.id))
	story.happen(ObjectiveProgress.get_researched_key(technology.id))
