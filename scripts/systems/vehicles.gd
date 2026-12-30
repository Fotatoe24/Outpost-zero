class_name Vehicles
extends RefCounted
## Every vehicle and wreck, and the one the player drives. Nothing is stopped by
## a parked one, so nobody can be trapped, but nothing can be built on it either.
## Vehicles never disappear.

## There are others than before.
signal changed
## It can't drive now. Emitted at most once per `start_seconds`.
signal refused(problem: Problem)

enum Problem { NO_FUEL, COLD_BATTERY }

## Longest way checked at once, in tiles.
const STEP := 0.2
const TRIES := 4000
const SMALLEST_GAP := 2.0
## Around the place the player gets out, in tiles.
const PLAYER_RADIUS := 0.35
const NO_PLACE := Vector2i(-1, -1)

var settings: VehicleSettings = load("res://data/vehicles.tres")
## Null while the player walks.
var driven: Vehicle

var _all: Array[Vehicle] = []
var _buildings: BuildingData
var _path_finder: PathFinder
var _combat: Combat
var _clock: DayClock
var _is_running: bool = false
## Seconds until it tries to start again.
var _start_wait: float = 0.0
## Enemies it hit that are still in the way.
var _hit: Dictionary[Enemy, bool] = {}
## Tiles driven that aren't counted yet.
var _uncounted: float = 0.0


func _init(buildings: BuildingData, path_finder: PathFinder, combat: Combat, clock: DayClock) -> void:
	_buildings = buildings
	_path_finder = path_finder
	_combat = combat
	_clock = clock


func get_all() -> Array[Vehicle]:
	return _all


## With all parts as new. Remove some with Vehicle.set_part().
func add(definition: VehicleDefinition, position: Vector2) -> Vehicle:
	var vehicle := Vehicle.new(definition, settings)
	vehicle.position = position
	vehicle.last_position = position
	_all.append(vehicle)
	changed.emit()
	return vehicle


func clear() -> void:
	leave()
	_all.clear()
	changed.emit()


## Whether one stands on a part of an area.
func is_on(area: Rect2i) -> bool:
	return _all.any(func(vehicle: Vehicle) -> bool: return vehicle.covers(area))


## The nearest one at most `reach` tiles from a grid position, or null.
func find_near(position: Vector2, reach: float) -> Vehicle:
	var nearest: Vehicle = null
	var nearest_distance: float = reach
	for vehicle: Vehicle in _all:
		var distance: float = vehicle.get_distance(position)
		if distance <= nearest_distance:
			nearest = vehicle
			nearest_distance = distance
	return nearest


## Returns false for wrecks and automatic ones.
func enter(vehicle: Vehicle) -> bool:
	if vehicle.is_wreck() or vehicle.route != null:
		return false
	leave()
	driven = vehicle
	return true


## Stops it at once. Call get_exit() before.
func leave() -> void:
	if driven != null:
		driven.speed = 0.0
	driven = null
	_is_running = false
	_start_wait = 0.0
	_hit.clear()


## Where the player gets out: beside it, or else behind or in front, or else in
## the middle of it, where nothing solid can be. Never behind a wall.
func get_exit() -> Vector2:
	var ahead: Vector2 = driven.get_direction()
	for direction: Vector2 in [ahead.orthogonal(), -ahead.orthogonal(), -ahead, ahead]:
		var place: Vector2 = driven.position + direction * (driven.definition.radius + PLAYER_RADIUS)
		if _is_free_for_player(place) and _is_free_for_player((place + driven.position) / 2.0):
			return place
	if _is_free_for_player(driven.position):
		return driven.position
	return Vector2(_path_finder.find_free_tile(driven.position)) + Vector2(0.5, 0.5)


## Moves the one the player drives, and returns how many whole tiles further it is
## now. `throttle` is from -1 for braking and going back to 1, and `steering` from
## -1 for left to 1.
func drive(delta: float, throttle: float, steering: float, region: RegionDefinition, is_cold: bool) -> int:
	var vehicle: Vehicle = driven
	_start_wait = maxf(_start_wait - delta, 0.0)
	if not _is_running and throttle != 0.0 and _start_wait == 0.0:
		_start(is_cold)
	if not _is_running:
		throttle = 0.0
	var full: float = settings.walk_tiles_per_second * vehicle.definition.speed
	var top: float = vehicle.get_top_speed(region, _path_finder.is_on_road(vehicle.get_tile()))
	var wanted: float = 0.0
	var seconds: float = settings.coasting_seconds
	if throttle * vehicle.speed < 0.0:
		seconds = settings.braking_seconds
	elif throttle != 0.0:
		wanted = top * (throttle if throttle > 0.0 else throttle * settings.reverse_speed)
		# Faster than possible on this ground, it only gets slower by itself.
		if absf(vehicle.speed) < absf(wanted):
			seconds = vehicle.definition.acceleration_seconds
	vehicle.speed = move_toward(vehicle.speed, wanted, full / seconds * delta)
	var grip: float = clampf(vehicle.speed / (full * settings.turn_share), -1.0, 1.0)
	var turn: float = deg_to_rad(vehicle.definition.turn_degrees_per_second)
	vehicle.heading = wrapf(vehicle.heading + steering * turn * grip * delta, 0.0, TAU)
	var driven_tiles: float = _move(vehicle, delta)
	_hit_enemies(vehicle)
	if _is_running:
		vehicle.fuel = maxf(vehicle.fuel - driven_tiles * vehicle.get_fuel_use(), 0.0)
		if vehicle.fuel == 0.0:
			_is_running = false
			_refuse(Problem.NO_FUEL)
	_uncounted += driven_tiles
	var whole: int = floori(_uncounted)
	_uncounted -= whole
	return whole


## Moves up to `amount` Fuel from an inventory into the tank. Returns how many.
func refuel(vehicle: Vehicle, from: Inventory, amount: int) -> int:
	var added: int = from.remove(&"fuel", mini(amount, vehicle.get_fuel_room()))
	vehicle.fuel += added
	return added


## Puts wrecks beside the roads of a world, always the same ones for a seed. With
## `only`, just those of one kind.
func add_wrecks(world: GeneratedWorld, only: VehicleDefinition = null) -> void:
	if world.dressing == null:
		return
	var random: RandomNumberGenerator = _create_random(world)
	var start := Vector2(world.start_tile)
	for definition: VehicleDefinition in _get_kinds(only):
		for index: int in definition.wreck_count:
			var is_first: bool = _all.is_empty()
			var gap: float = settings.wreck_gap
			var place: Vector2i = NO_PLACE
			while place == NO_PLACE and gap >= SMALLEST_GAP:
				place = _find_roadside(world, random, func(tile: Vector2i) -> bool:
					var distance: float = start.distance_to(tile)
					if distance < maxf(settings.first_wreck_distance.x, definition.wreck_distance) or (is_first and distance > settings.first_wreck_distance.y):
						return false
					return _is_far_from_others(tile, gap)
				)
				gap /= 2.0
			if place != NO_PLACE:
				_add_wreck(definition, place, random)


## For older saves: where the player is about to go. With `only`, just those of one
## kind.
func add_wrecks_at_edge(world: WorldData, exploration: Exploration, only: VehicleDefinition = null) -> void:
	var random: RandomNumberGenerator = _create_random(world)
	var edge: Array[Vector2i] = []
	var others: Array[Vector2i] = []
	for tile: Vector2i in exploration.get_tiles():
		var is_at_edge: bool = Grid.DIRECTIONS.any(func(step: Vector2i) -> bool:
			var next: Vector2i = tile + 2 * step
			return world.has_tile(next) and not exploration.is_explored(next))
		(edge if is_at_edge else others).append(tile)
	for definition: VehicleDefinition in _get_kinds(only):
		for index: int in definition.wreck_count:
			var place: Vector2i = NO_PLACE
			for tiles: Array[Vector2i] in [edge, others]:
				var gap: float = settings.old_save_wreck_gap
				# As far from the start as there is room.
				var least: float = definition.wreck_distance
				while place == NO_PLACE and gap >= SMALLEST_GAP:
					for attempt: int in mini(tiles.size() * 4, TRIES):
						var tile: Vector2i = tiles[random.randi_range(0, tiles.size() - 1)]
						if tile.distance_to(world.start_tile) >= least and _is_far_from_others(tile, gap) and _is_free_around(world, tile):
							place = tile
							break
					gap /= 2.0
					least = least / 2.0 if gap >= 2.0 * SMALLEST_GAP else 0.0
			if place != NO_PLACE:
				_add_wreck(definition, place, random)


## Whether nothing solid is where a round vehicle would be.
func is_clear(position: Vector2, radius: float) -> bool:
	# Positions are rounded a little.
	radius -= 0.01
	var corner := Vector2(radius, radius)
	var from := Vector2i((position - corner).floor())
	var to := Vector2i((position + corner).floor())
	return Grid.get_footprint_tiles(Rect2i(from, to - from + Vector2i.ONE)).all(func(tile: Vector2i) -> bool:
		return not _touches(position, radius, tile) or not _path_finder.is_closed_to_vehicles(tile))


func copy_from(other: Vehicles) -> void:
	leave()
	_all = other._all
	driven = other.driven
	_uncounted = other._uncounted
	changed.emit()


func to_dictionary() -> Dictionary:
	return {
		"all": _all.map(func(vehicle: Vehicle) -> Dictionary: return vehicle.to_dictionary()),
		"driven": _all.find(driven),
	}


## Returns false if the saved value is invalid.
func read(saved: Variant, world: WorldData) -> bool:
	if not saved is Dictionary or not saved.get("all") is Array or not JsonValues.is_whole_number(saved.get("driven")):
		return false
	for entry: Variant in saved["all"]:
		var vehicle: Vehicle = Vehicle.read(entry, settings, world)
		if vehicle == null:
			return false
		_all.append(vehicle)
	var index := int(saved["driven"])
	if index < -1 or index >= _all.size() or (index >= 0 and (_all[index].is_wreck() or _all[index].route != null)):
		return false
	driven = _all[index] if index >= 0 else null
	return true


func _start(is_cold: bool) -> void:
	if driven.fuel <= 0.0:
		_refuse(Problem.NO_FUEL)
	# Another number for every try, without random numbers of its own to save.
	elif Grid.hash_tile(Vector2i(_clock.ticks, _all.find(driven))) % 1000 >= driven.get_start_chance(is_cold) * 1000.0:
		_refuse(Problem.COLD_BATTERY)
	else:
		_is_running = true


func _refuse(problem: Problem) -> void:
	_start_wait = settings.start_seconds
	refused.emit(problem)


## Returns the tiles it moved. Along something solid it slides, more slowly.
func _move(vehicle: Vehicle, delta: float) -> float:
	var whole: Vector2 = vehicle.get_direction() * vehicle.speed * delta
	var steps: int = maxi(ceili(whole.length() / STEP), 1)
	var moved: float = 0.0
	var is_blocked: bool = false
	for index: int in steps:
		var step: Vector2 = whole / steps
		if _is_blocked(vehicle, vehicle.position + step):
			is_blocked = true
			var sideways: Array[Vector2] = [Vector2(step.x, 0.0), Vector2(0.0, step.y)]
			step = Vector2.ZERO
			for part: Vector2 in sideways:
				if part.length() > step.length() and not _is_blocked(vehicle, vehicle.position + part):
					step = part
		vehicle.position += step
		moved += step.length()
	if is_blocked:
		var full: float = settings.walk_tiles_per_second * vehicle.definition.speed
		var slowest: float = moved / delta if delta > 0.0 else 0.0
		if absf(vehicle.speed) > slowest:
			vehicle.speed = move_toward(vehicle.speed, signf(vehicle.speed) * slowest, full / settings.blocked_seconds * delta)
	return moved


## Whether something is in the way. It can always leave what it already touches.
func _is_blocked(vehicle: Vehicle, position: Vector2) -> bool:
	var radius: float = vehicle.definition.radius
	var corner := Vector2(radius, radius)
	var from := Vector2i((position - corner).floor())
	var to := Vector2i((position + corner).floor())
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(from, to - from + Vector2i.ONE)):
		if _touches(position, radius, tile) and _path_finder.is_closed_to_vehicles(tile):
			var middle := Vector2(tile) + Vector2(0.5, 0.5)
			var is_leaving: bool = position.distance_to(middle) > vehicle.position.distance_to(middle)
			if not _touches(vehicle.position, radius, tile) or not is_leaving:
				return true
	for other: Vehicle in _all:
		if other != vehicle:
			var distance: float = position.distance_to(other.position)
			if distance < radius + other.definition.radius and distance < vehicle.position.distance_to(other.position):
				return true
	return false


static func _touches(position: Vector2, radius: float, tile: Vector2i) -> bool:
	return position.distance_to(position.clamp(Vector2(tile), Vector2(tile + Vector2i.ONE))) < radius


func _is_free_for_player(place: Vector2) -> bool:
	var corner := Vector2(PLAYER_RADIUS, PLAYER_RADIUS)
	var from := Vector2i((place - corner).floor())
	var to := Vector2i((place + corner).floor())
	return Grid.get_footprint_tiles(Rect2i(from, to - from + Vector2i.ONE)).all(func(tile: Vector2i) -> bool:
		return not _touches(place, PLAYER_RADIUS, tile) or _path_finder.is_free(tile))


## Everyone it touches once, until they are apart again.
func _hit_enemies(vehicle: Vehicle) -> void:
	var still: Dictionary[Enemy, bool] = {}
	for enemy: Enemy in _combat.enemies.duplicate():
		if enemy.definition.flies() or vehicle.get_distance(enemy.position) > settings.hit_reach:
			continue
		if _hit.has(enemy):
			still[enemy] = true
		elif absf(vehicle.speed) >= settings.hit_speed:
			still[enemy] = true
			_combat.hurt_enemy(enemy, settings.hit_damage)
			vehicle.damage_part(Vehicle.BODY, settings.body_loss)
			vehicle.speed *= settings.speed_after_hit
	_hit = still


func _add_wreck(definition: VehicleDefinition, tile: Vector2i, random: RandomNumberGenerator) -> void:
	var vehicle: Vehicle = add(definition, Vector2(tile) + Vector2(0.5, 0.5))
	vehicle.heading = random.randi_range(0, Vehicle.DIRECTIONS - 1) * TAU / Vehicle.DIRECTIONS
	var ids: Array[StringName] = vehicle.parts.keys()
	for id: StringName in ids:
		vehicle.set_part(id, random.randi_range(settings.wreck_condition.x, settings.wreck_condition.y))
	for index: int in random.randi_range(settings.missing_parts.x, settings.missing_parts.y):
		vehicle.set_part(ids.pop_at(random.randi_range(0, ids.size() - 1)), -1.0)


## A free tile beside a road, or NO_PLACE.
func _find_roadside(world: GeneratedWorld, random: RandomNumberGenerator, is_wanted: Callable) -> Vector2i:
	var roads: Array[WorldDressing.Road] = world.dressing.roads
	var length: int = 0
	for road: WorldDressing.Road in roads:
		length += road.to - road.from + 1
	for attempt: int in TRIES:
		var along: int = random.randi_range(0, maxi(length - 1, 0))
		var side: int = (WorldDressing.HALF_ROAD + 2) * (1 if random.randi() % 2 == 0 else -1)
		for road: WorldDressing.Road in roads:
			var road_length: int = road.to - road.from + 1
			if along < road_length:
				var tile := Vector2i(road.from + along, road.across + side)
				if not road.is_x:
					tile = Vector2i(tile.y, tile.x)
				if is_wanted.call(tile) and _is_free_around(world, tile):
					return tile
				break
			along -= road_length
	return NO_PLACE


func _is_far_from_others(tile: Vector2i, gap: float) -> bool:
	return _all.all(func(vehicle: Vehicle) -> bool: return vehicle.position.distance_to(tile) >= gap)


## Room for a vehicle and for the player beside it.
func _is_free_around(world: WorldData, tile: Vector2i) -> bool:
	for near: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, Vector2i.ONE).grow(1)):
		if not world.has_tile(near) or world.has_road(near) or world.has_railway(near) or world.get_deposit_index(near) >= 0:
			return false
		if _path_finder.is_solid(near) or _buildings.get_at(near) != null:
			return false
	return true


func _get_kinds(only: VehicleDefinition) -> Array[VehicleDefinition]:
	var kinds: Array[VehicleDefinition] = [only]
	return settings.vehicles if only == null else kinds


func _create_random(world: WorldData) -> RandomNumberGenerator:
	var random := RandomNumberGenerator.new()
	random.seed = world.world_seed * 40503 + 7919
	return random
