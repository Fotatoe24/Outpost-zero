class_name EnemyBrain
extends RefCounted
## What enemies do in each tick. Works the same in unloaded chunks.

var _combat: WeakRef
var _settings: CombatSettings
var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
var _belts: BeltSystem
var _clock: DayClock
var _path_finder: PathFinder
var _field: FlowField
## Tiles lit now. Only kept up to date while there are rats.
var _lit: Dictionary[Vector2i, bool] = {}
## Looking for a way takes long, so only one enemy does so per tick.
var _has_searched: bool = false


func _init(
	combat: Combat, buildings: BuildingData, machines: Dictionary[int, MachineState], belts: BeltSystem,
	clock: DayClock, path_finder: PathFinder
) -> void:
	# Weak, because each would keep the other alive for good.
	_combat = weakref(combat)
	_settings = combat.settings
	_buildings = buildings
	_machines = machines
	_belts = belts
	_clock = clock
	_path_finder = path_finder
	_field = FlowField.new(buildings, machines, path_finder)


## Call when something is built, removed, broken or repaired, or someone comes.
func invalidate() -> void:
	_field.invalidate()


func clear() -> void:
	_field.clear()


func tick(enemies: Array[Enemy]) -> void:
	_has_searched = false
	var walkers: Array[Vector2i] = []
	var has_rats: bool = false
	for enemy: Enemy in enemies:
		enemy.last_position = enemy.position
		has_rats = has_rats or enemy.definition.kind == EnemyDefinition.Kind.RAT
		if enemy.definition.kind == EnemyDefinition.Kind.MITE and enemy.state == Enemy.State.COMING:
			walkers.append(enemy.get_tile())
	_field.tick(walkers, _settings)
	if has_rats and _clock.ticks % Simulation.TICKS_PER_SECOND == 0:
		update_light()
	for enemy: Enemy in enemies:
		enemy.wait_ticks = maxi(enemy.wait_ticks - 1, 0)
		if enemy.state == Enemy.State.LEAVING:
			_leave(enemy)
			continue
		match enemy.definition.kind:
			EnemyDefinition.Kind.RAT:
				_steal(enemy)
			EnemyDefinition.Kind.MITE:
				_attack(enemy)
			EnemyDefinition.Kind.DRONE:
				_fly(enemy)


## Finds the way of a new rat to its belt. Returns false if there is none in the
## dark.
func find_way_to_belt(rat: Enemy) -> bool:
	rat.has_path = _path_finder.find_for_enemy(
		rat.get_tile(), Rect2i(_buildings.get_by_id(rat.target).tile, Vector2i.ONE), _settings.most_rat_path_tiles, rat.path, _lit
	)
	return rat.has_path


func is_lit(tile: Vector2i) -> bool:
	return _lit.has(tile)


func update_light() -> void:
	_lit.clear()
	if not _clock.is_night():
		return
	for building: PlacedBuilding in _buildings.get_all():
		var radius: float = maxf(building.definition.light_radius, building.definition.glow_radius)
		if radius == 0.0 or building.is_broken():
			continue
		if _machines.has(building.id) and not _machines[building.id].is_running():
			continue
		var footprint: Rect2i = building.get_footprint()
		var center: Vector2 = Vector2(footprint.position) + Vector2(footprint.size) / 2.0
		for tile: Vector2i in Grid.get_footprint_tiles(footprint.grow(ceili(radius))):
			if center.distance_squared_to(Vector2(tile) + Vector2(0.5, 0.5)) <= radius * radius:
				_lit[tile] = true


func _steal(rat: Enemy) -> void:
	if not _clock.is_night() or not _belts.belts.has(rat.target):
		rat.leave()
		return
	if rat.state == Enemy.State.COMING:
		if not rat.has_path:
			# After loading a game.
			if _has_searched:
				return
			_has_searched = true
			if not find_way_to_belt(rat):
				rat.leave()
				return
		if not rat.path.is_empty() and is_lit(rat.path[0]):
			rat.leave()
		elif _follow_path(rat):
			rat.state = Enemy.State.TAKING
			rat.idle_ticks = 0
		return
	var belt: BeltState = _belts.belts[rat.target]
	_face(rat, belt.building.get_footprint())
	if is_lit(rat.get_tile()):
		rat.leave()
		return
	rat.idle_ticks += 1
	if rat.wait_ticks == 0 and not belt.items.is_empty():
		var item_id: StringName = belt.items.pop_back().id
		rat.carried[item_id] = rat.carried.get(item_id, 0) + 1
		rat.wait_ticks = _to_ticks(rat.definition.take_seconds)
	var count: int = rat.carried.values().reduce(func(sum: int, amount: int) -> int: return sum + amount, 0)
	if count >= rat.definition.most_items or rat.idle_ticks >= _to_ticks(rat.definition.patience_seconds):
		rat.leave()


func _attack(mite: Enemy) -> void:
	if _clock.ticks >= mite.leaves_at:
		mite.leave()
		return
	if mite.next == Enemy.NOWHERE:
		mite.next = _field.get_next(mite.get_tile())
		if mite.next == Enemy.NOWHERE:
			if _field.is_ready():
				# Nothing is left to attack.
				mite.leave()
			return
	var building: PlacedBuilding = _buildings.get_at(mite.next)
	if building != null and building.definition.solid and not building.is_broken():
		_face(mite, building.get_footprint())
		_bite(mite, building)
	elif building == null and not _path_finder.is_free(mite.next):
		# Something grew there.
		_field.invalidate()
		mite.next = Enemy.NOWHERE
	elif building != null and building.is_broken() and not _field.is_ready():
		# It is not worth climbing over before a better way is known.
		mite.next = Enemy.NOWHERE
	elif _walk(mite):
		mite.next = Enemy.NOWHERE


func _fly(drone: Enemy) -> void:
	var target: PlacedBuilding = _find_drone_target(drone)
	if target == null or _clock.ticks >= drone.leaves_at:
		drone.leave()
		return
	var center: Vector2 = Vector2(target.tile) + Vector2(target.definition.footprint) / 2.0
	var step: float = drone.definition.tiles_per_second / Simulation.TICKS_PER_SECOND
	drone.position = drone.position.move_toward(center, step)
	if drone.position != center:
		return
	if not target.definition.is_battery():
		_bite(drone, target)
		return
	var battery: MachineState = _machines[target.id]
	battery.drain(ceili(battery.get_charge_capacity() / drone.definition.drain_seconds / Simulation.TICKS_PER_SECOND))
	if battery.charge == 0:
		drone.emptied[target.id] = true


## The nearest battery with something in it, or else the nearest turret.
func _find_drone_target(drone: Enemy) -> PlacedBuilding:
	var best: PlacedBuilding = null
	var best_distance: float = INF
	for machine: MachineState in _machines.values():
		var is_battery: bool = machine.is_battery() and machine.charge > 0 and not drone.emptied.has(machine.building.id)
		if machine.building.is_broken() or not (is_battery or machine.definition.is_turret()):
			continue
		if best != null and best.definition.is_battery() and not is_battery:
			continue
		var distance: float = drone.position.distance_squared_to(machine.building.tile)
		if distance < best_distance or (is_battery and not best.definition.is_battery()):
			best = machine.building
			best_distance = distance
	return best


func _bite(enemy: Enemy, building: PlacedBuilding) -> void:
	if enemy.wait_ticks == 0:
		enemy.wait_ticks = _to_ticks(enemy.definition.bite_seconds)
		(_combat.get_ref() as Combat).damage_building(building, enemy.definition.damage)
	if building.is_broken():
		enemy.next = Enemy.NOWHERE


## Back to where it came from, and gone. Those that find no way disappear.
func _leave(enemy: Enemy) -> void:
	var combat: Combat = _combat.get_ref()
	if enemy.definition.flies():
		var home: Vector2 = Vector2(enemy.home) + Vector2(0.5, 0.5)
		enemy.position = enemy.position.move_toward(home, enemy.definition.tiles_per_second / Simulation.TICKS_PER_SECOND)
		if enemy.position == home:
			combat.remove_enemy(enemy)
		return
	if not enemy.has_path:
		if _has_searched:
			return
		_has_searched = true
		var goal := Rect2i(enemy.home, Vector2i.ONE)
		var most: int = _settings.most_rat_path_tiles
		# Rats stay in the dark if they can.
		if not enemy.is_attacker() and not is_lit(enemy.get_tile()):
			enemy.has_path = _path_finder.find_for_enemy(enemy.get_tile(), goal, most, enemy.path, _lit)
		if not enemy.has_path:
			enemy.has_path = _path_finder.find_for_enemy(enemy.get_tile(), goal, most, enemy.path, {})
		if not enemy.has_path:
			combat.remove_enemy(enemy)
			return
	if _follow_path(enemy):
		combat.remove_enemy(enemy)


## Returns whether the end was reached. Looks for another way if something is in
## this one.
func _follow_path(enemy: Enemy) -> bool:
	if enemy.path.is_empty():
		return true
	if _path_finder.is_closed(enemy.path[0]):
		enemy.has_path = false
		enemy.path.clear()
		return false
	enemy.next = enemy.path[0]
	if _walk(enemy):
		enemy.path.pop_front()
	return enemy.path.is_empty()


## Returns whether the next tile was reached.
func _walk(enemy: Enemy) -> bool:
	var center: Vector2 = Vector2(enemy.next) + Vector2(0.5, 0.5)
	enemy.position = enemy.position.move_toward(center, enemy.definition.tiles_per_second / Simulation.TICKS_PER_SECOND)
	return enemy.position == center


func _face(enemy: Enemy, footprint: Rect2i) -> void:
	enemy.facing = Vector2(footprint.get_center()) + Vector2(0.5, 0.5) - enemy.position


static func _to_ticks(seconds: float) -> int:
	return roundi(seconds * Simulation.TICKS_PER_SECOND)
