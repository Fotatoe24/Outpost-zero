extends SceneTree
## Checks rats, attacks, the threat, damage, defenses, repairs, the finale and
## saves. In a window, a folder after -- gets pictures.

const DAY := 6000
const NIGHT := 4200

var _save_path: String = "user://test_combat_%d.json" % OS.get_process_id()
var _failures: int = 0
var _main: Node
var _simulation: Simulation
var _settings: CombatSettings = load("res://data/combat.tres")


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	GameSettings.path = "user://test_combat_settings_%d.cfg" % OS.get_process_id()
	_run()


func _run() -> void:
	_test_peaceful()
	_test_threat()
	_test_attack_times()
	_test_mites()
	_test_walls_and_ways()
	_test_broken_buildings()
	_test_drones()
	_test_rats()
	_test_light()
	_test_workers()
	_test_far_away()
	_test_world_with_roads()
	_test_gun_turret()
	_test_shock_turret()
	_test_floodlight()
	_test_repair_station()
	_test_gates()
	_test_player()
	_test_ammo()
	_test_defended_factory()
	_test_beacon()
	_test_saves()
	_test_old_saves()
	_test_speed()
	await _test_in_game()
	await _test_defenses_in_game()
	DirAccess.remove_absolute(GameSettings.path)
	DirAccess.remove_absolute(_save_path)
	print("%d failures" % _failures)
	quit(_failures)


func _test_peaceful() -> void:
	var simulation := _create(&"peaceful")
	_expect(Simulation.new(WorldData.new()).combat.difficulty.id == &"peaceful", "games are peaceful unless asked")
	_build_factory(simulation)
	simulation.clock.ticks = 8 * DAY + NIGHT - 10
	_tick(simulation, 1500)
	_expect(simulation.combat.enemies.is_empty() and simulation.combat.attacks.is_empty() and simulation.combat.get_threat() == 0.0, "nobody comes to a peaceful game, whatever the smoke")


func _test_threat() -> void:
	# One minute of each, compared to normal.
	var amounts: Dictionary[StringName, float] = {}
	for id: StringName in [&"generator", &"advanced_generator", &"smelter", &"solar_panel", &"campfire", &"workbench"]:
		var simulation := _create()
		var machine: MachineState = _place(simulation, id, Vector2i(60, 60))
		_expect(machine.definition.threat_per_minute > 0.0 == (id in [&"generator", &"advanced_generator", &"smelter"]), "%s: %s" % [id, "smoke" if machine.definition.threat_per_minute > 0.0 else "no smoke"])
		for second: int in 60:
			machine.status = MachineState.Status.WORKING
			simulation.combat._update_threat()
		amounts[id] = simulation.combat.get_threat()
	_expect(is_equal_approx(amounts[&"advanced_generator"], 2.0 * amounts[&"generator"]) and amounts[&"solar_panel"] == 0.0, "threat after a minute: %s" % amounts)
	var hard := _create(&"hard")
	var smelter: MachineState = _place(hard, &"smelter", Vector2i(60, 60))
	for second: int in 60:
		smelter.status = MachineState.Status.WORKING
		hard.combat._update_threat()
	_expect(is_equal_approx(hard.combat.get_threat(), 2.0 * amounts[&"smelter"]), "twice as much in hard games")
	smelter.status = MachineState.Status.IDLE
	for second: int in 3600:
		hard.combat._update_threat()
	_expect(hard.combat.get_threat() < 0.01, "without smoke it goes away")
	hard.combat._threat = 1000 * Combat.THREAT_PARTS
	hard.combat._update_threat()
	_expect(hard.combat.get_threat_share() == 1.0, "it never goes above full")


func _test_attack_times() -> void:
	for share: float in [0.0, 1.0]:
		var simulation := _create()
		var starts: Array[float] = []
		var warnings: Array[int] = []
		var sides: Dictionary[String, bool] = {}
		var sizes: Dictionary[String, int] = {}
		var combat: Combat = simulation.combat
		combat.warned.connect(func(attack: Combat.Attack, _is_soon: bool) -> void:
			warnings.append(attack.start - simulation.clock.ticks))
		combat.attack_started.connect(func(attack: Combat.Attack) -> void:
			starts.append(float(simulation.clock.ticks) / DAY + 1.0)
			sides[attack.side] = true)
		_place(simulation, &"smelter", Vector2i(60, 60))
		# Only the calendar, so that months pass quickly.
		while starts.size() < 12:
			simulation.clock.ticks += 1
			combat._threat = roundi(share * _settings.full_threat * Combat.THREAT_PARTS)
			combat._tick_attacks()
			for enemy: Enemy in combat.enemies:
				sizes[enemy.definition.id] = sizes.get(enemy.definition.id, 0) + 1
			combat.enemies.clear()
		_expect(starts[0] >= 6.0 and starts[0] < 7.0, "the first attack is on day 6: %.2f" % starts[0])
		var gaps: Array[float] = []
		for index: int in 11:
			gaps.append(snappedf(starts[index + 1] - starts[index], 0.01))
		_expect(gaps.all(func(gap: float) -> bool: return gap == lerpf(4.0, 2.0, share)), "threat %d%%: then every %s days" % [share * 100, gaps[0]])
		_expect(warnings.size() >= 24 and warnings.all(func(ticks: int) -> bool: return ticks in [DAY, 600]) and warnings.count(600) == 12, "a warning one day and one minute before")
		_expect(sides.size() == 4, "from every side: %s" % [sides.keys()])
		_expect(sizes == ({&"mite": 120, &"drone": 36} if share == 1.0 else {&"mite": 48}), "%s in 12 attacks" % sizes)
	# Turned on late, there is still time to prepare.
	var late := _create(&"peaceful")
	late.clock.ticks = 20 * DAY
	late.combat.set_difficulty(&"normal")
	_expect(late.combat.attacks[0].start >= 21.4 * DAY and late.combat.attacks[0].start <= 22.1 * DAY, "turned on on day 21, the first attack is on day %.1f" % (late.combat.attacks[0].start / 6000.0 + 1.0))
	late.combat.set_difficulty(&"peaceful")
	_expect(late.combat.attacks.is_empty(), "and none comes once it is off again")


func _test_mites() -> void:
	for side: String in Combat.SIDES:
		var simulation := _create()
		var smelter: MachineState = _place(simulation, &"smelter", Vector2i(60, 60))
		simulation.combat.send_group(side, smelter.building, 0.0)
		var enemies: Array[Enemy] = simulation.combat.enemies.duplicate()
		var middle := Vector2.ZERO
		for enemy: Enemy in enemies:
			middle += (enemy.position - Vector2(61.0, 61.0)) / enemies.size()
		_expect(enemies.size() == 4 and middle.length() > 20.0 and middle.normalized().dot(Combat.SIDES[side].normalized()) > 0.9, "4 mites, %d tiles to the %s" % [middle.length(), side])
		_expect(_run_until(simulation, func() -> bool: return smelter.building.damage > 0, 400), "they reach the smelter")
		_expect(enemies.all(func(enemy: Enemy) -> bool: return not simulation.path_finder.is_closed(enemy.get_tile())), "without walking into anything")
		_expect(_run_until(simulation, func() -> bool: return smelter.building.is_broken(), 400), "and break it")
		_expect(_run_until(simulation, func() -> bool: return simulation.combat.enemies.is_empty(), 600), "then they leave, because nothing else is there")
		_expect(simulation.buildings.get_all().size() == 1 and smelter.building.damage == 200, "a broken building stays")
	# They give up after a while.
	var tough := _create()
	for x: int in 8:
		_place(tough, &"smelter", Vector2i(52 + x * 3, 60))
	tough.combat.send_group("north", tough.buildings.get_all()[0], 0.0)
	_tick(tough, 1201)
	_expect(tough.combat.enemies.all(func(enemy: Enemy) -> bool: return enemy.state == Enemy.State.LEAVING), "after 2 minutes they leave")
	_expect(_run_until(tough, func() -> bool: return tough.combat.enemies.is_empty(), 600), "and are gone soon")


## Walls are only attacked if there is no other way.
func _test_walls_and_ways() -> void:
	for has_gap: bool in [true, false]:
		var simulation := _create()
		var smelter: MachineState = _place(simulation, &"smelter", Vector2i(60, 60))
		var ring: Array[PlacedBuilding] = []
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(57, 57, 8, 8)):
			var is_edge: bool = not Rect2i(58, 58, 6, 6).has_point(tile)
			if is_edge and not (has_gap and tile == Vector2i(64, 61)):
				ring.append(_place(simulation, &"storage", tile).building)
		# From the side without the gap.
		simulation.combat.send_group("west", smelter.building, 0.0)
		_expect(_run_until(simulation, func() -> bool: return smelter.building.is_broken(), 1100), "%s: they get to the smelter" % ("a gap" if has_gap else "no gap"))
		var broken: int = ring.filter(func(building: PlacedBuilding) -> bool: return building.damage > 0).size()
		_expect(broken == 0 if has_gap else broken > 0 and broken <= 4, "%s: %d of %d walls attacked" % ["a gap" if has_gap else "no gap", broken, ring.size()])
	# Something is built in their way while they walk.
	var simulation := _create()
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(60, 60))
	simulation.combat.send_group("east", smelter.building, 0.0)
	_tick(simulation, 60)
	for y: int in range(50, 70):
		for x: int in range(66, 68):
			if simulation.buildings.can_place(BuildingCatalog.find(&"storage"), Vector2i(x, y)):
				_place(simulation, &"storage", Vector2i(x, y))
	_expect(_run_until(simulation, func() -> bool: return smelter.building.damage > 0, 600), "they find a way around new buildings")
	_expect(simulation.buildings.get_all().all(func(building: PlacedBuilding) -> bool: return building.definition.id == &"smelter" or building.damage == 0), "and leave those alone")


## What is broken does nothing until it is repaired.
func _test_broken_buildings() -> void:
	var simulation := _create()
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(60, 60))
	var generator: MachineState = _place(simulation, &"generator", Vector2i(63, 60))
	generator.input.add(&"coal", 10)
	smelter.input.add(&"iron_ore", 10)
	smelter.input.add(&"coal", 10)
	_tick(simulation, 50)
	var progress: int = smelter.progress
	simulation.combat.damage_building(smelter.building, 199)
	_tick(simulation, 1)
	_expect(smelter.status == MachineState.Status.WORKING and smelter.progress == progress + 1, "with 1 health left it works")
	simulation.combat.damage_building(smelter.building, 50)
	_tick(simulation, 30)
	_expect(smelter.status == MachineState.Status.DAMAGED and smelter.progress == progress + 1 and smelter.input.get_count(&"iron_ore") == 10, "with none it stops, and keeps what is inside")
	_expect(not smelter.accepts(&"iron_ore") and generator.status == MachineState.Status.IDLE, "it takes nothing and needs no power")
	_expect(Diagnostics.explain(simulation, smelter).begins_with("Damaged") and not Diagnostics.get_tip(simulation, smelter).is_empty() and Diagnostics.get_stopped_machines(simulation) == [smelter], "it says why, and is in the list of stopped machines")
	_expect(simulation.combat.damaged.values() == [smelter.building], "and is known as damaged")
	simulation.combat.repair_building(smelter.building, 50)
	_tick(simulation, 1)
	_expect(smelter.status == MachineState.Status.WORKING and smelter.building.damage == 150, "repaired a little, it works again")
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(60, 70))
	shelter.input.add(&"food", 5)
	simulation.player_position = Vector2(60.5, 72.5)
	simulation.clock.ticks = 2 * DAY + NIGHT + 10
	_expect(simulation.can_sleep(), "a shelter is there to sleep")
	simulation.combat.damage_building(shelter.building, 1000)
	simulation.survival.set_all(40)
	_tick(simulation, 1)
	_expect(not simulation.can_sleep() and not shelter.is_running() and shelter.input.get_count(&"food") == 5, "a broken one gives no bed, warmth or food")
	simulation.clock.ticks = 2 * DAY + 100
	simulation.combat.repair_building(smelter.building, 500)
	_expect(smelter.building.damage == 0 and simulation.combat.damaged.values() == [shelter.building], "never above full health")
	# Power.
	simulation.combat.damage_building(generator.building, 1000)
	_tick(simulation, 1)
	_expect(smelter.status == MachineState.Status.NO_POWER, "a broken generator gives no power")
	generator.input.clear()
	simulation.combat.repair_building(generator.building, 1000)
	var pole: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"power_pole"), Vector2i(63, 62), 0, true)
	var far: MachineState = _place(simulation, &"generator", Vector2i(70, 62))
	far.input.add(&"coal", 10)
	_tick(simulation, 1)
	_expect(smelter.status == MachineState.Status.WORKING, "a pole brings power")
	simulation.combat.damage_building(pole, 1000)
	_tick(simulation, 1)
	_expect(smelter.status == MachineState.Status.NO_POWER, "a broken one doesn't")
	# Removing and undoing doesn't repair.
	simulation.combat.damage_building(smelter.building, 60)
	var history := BuildHistory.new()
	history.add_removed(simulation, smelter.building)
	simulation.remove_building(smelter.building.id)
	history.undo(simulation)
	_expect(simulation.buildings.get_at(Vector2i(60, 60)).damage == 60, "undoing a removal keeps the damage")


func _test_drones() -> void:
	var simulation := _create()
	var generator: MachineState = _place(simulation, &"generator", Vector2i(60, 60))
	var battery: MachineState = _place(simulation, &"battery", Vector2i(62, 60))
	battery.charge = battery.get_charge_capacity()
	battery.is_recovering = false
	# Closed in, which doesn't matter to them.
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(58, 58, 6, 6)):
		if simulation.buildings.can_place(BuildingCatalog.find(&"storage"), tile):
			_place(simulation, &"storage", tile)
	simulation.combat.send_group("south", generator.building, 1.0)
	simulation.combat.enemies.assign(simulation.combat.enemies.filter(func(enemy: Enemy) -> bool: return enemy.definition.flies()))
	_expect(simulation.combat.enemies.size() == 3, "3 drones")
	simulation.combat.enemies.resize(1)
	_expect(_run_until(simulation, func() -> bool: return battery.charge < battery.get_charge_capacity(), 150), "one flies straight over everything to the battery")
	var start: int = simulation.clock.ticks
	_expect(_run_until(simulation, func() -> bool: return battery.charge == 0, 200), "and empties it")
	_expect(absi(simulation.clock.ticks - start - 149) <= 2, "in %.1f seconds" % ((simulation.clock.ticks - start) / 10.0))
	_expect(_run_until(simulation, func() -> bool: return simulation.combat.enemies.is_empty(), 200), "then it leaves, without a turret to attack")
	_expect(simulation.buildings.get_all().all(func(building: PlacedBuilding) -> bool: return building.damage == 0), "nothing was damaged")


func _test_rats() -> void:
	# When and how many.
	var simulation := _create()
	var counts: Dictionary[int, int] = {}
	for day: int in range(1, 60):
		simulation.combat._rat_ticks.clear()
		simulation.clock.ticks = (day - 1) * DAY + NIGHT
		simulation.combat._tick_rats()
		var count: int = simulation.combat._rat_ticks.size()
		counts[count] = counts.get(count, 0) + 1
		if day < 4 and count > 0:
			_expect(false, "rats on day %d" % day)
	_expect(counts[0] == 3 and counts.size() == 4 and counts.has(1) and counts.has(3), "none in the first 3 nights, then 1 to 3: %s" % counts)

	simulation = _create()
	var belts: Array[BeltState] = _build_line(simulation)
	var before: int = _count_everywhere(simulation)
	simulation.clock.ticks = 3 * DAY + NIGHT + 10
	simulation.combat._send_rat()
	_expect(simulation.combat.enemies.size() == 1, "a rat comes at night")
	var rat: Enemy = simulation.combat.enemies[0]
	_expect(_run_until(simulation, func() -> bool: return rat.state == Enemy.State.LEAVING, 400), "it finds the belt")
	var stolen: int = rat.carried.values().reduce(func(sum: int, amount: int) -> int: return sum + amount, 0)
	_expect(stolen == 5 and _count_everywhere(simulation) == before, "takes %d items, and runs" % stolen)
	simulation.combat.hurt_enemy(rat, 1)
	_expect(rat.carried.is_empty() and simulation.combat.drops.size() == 1 and simulation.combat.enemies.has(rat), "hit, it drops them and runs on")
	_expect(_count_everywhere(simulation) == before, "nothing is lost")
	var tile: Vector2i = simulation.combat.drops[0].tile
	simulation.player_position = Vector2(tile) + Vector2(0.5, 0.5)
	_tick(simulation, 1)
	_expect(simulation.combat.drops.is_empty() and simulation.player_inventory.get_count(&"iron_ore") >= 5, "the player picks them up")
	_expect(_run_until(simulation, func() -> bool: return simulation.combat.enemies.is_empty(), 400), "and the rat is gone")
	# One that gets away keeps them.
	before = _count_everywhere(simulation)
	simulation.combat._send_rat()
	rat = simulation.combat.enemies[0]
	_expect(_run_until(simulation, func() -> bool: return simulation.combat.enemies.is_empty(), 800), "one that isn't hit gets away")
	stolen = rat.carried[&"iron_ore"]
	_expect(stolen >= 1 and stolen <= 5 and _count_everywhere(simulation) == before - stolen, "with %d items" % stolen)
	# Daylight.
	simulation.clock.ticks = 5 * DAY - 40
	simulation.combat._send_rat()
	rat = simulation.combat.enemies[0]
	_tick(simulation, 45)
	_expect(rat.state == Enemy.State.LEAVING, "in the morning they run")
	belts.clear()


func _test_light() -> void:
	var simulation := _create()
	_build_line(simulation)
	simulation.clock.ticks = 3 * DAY + NIGHT + 10
	for x: int in [54, 60, 66]:
		var fire: MachineState = _place(simulation, &"campfire", Vector2i(x, 59))
		fire.input.add(&"wood", 10)
	_tick(simulation, 1)
	simulation.combat._send_rat()
	_expect(simulation.combat.enemies.is_empty(), "no rat comes to a belt in the light")
	var fires: Array[MachineState] = []
	for machine: MachineState in simulation.machines.values():
		if machine.definition.id == &"campfire":
			fires.append(machine)
	fires[1].input.clear()
	fires[2].input.clear()
	_run_until(simulation, func() -> bool: return fires[1].status != MachineState.Status.WORKING, 700)
	var visited_light: bool = false
	var came: int = 0
	for attempt: int in 8:
		simulation.combat._send_rat()
		if simulation.combat.enemies.is_empty():
			continue
		came += 1
		while not simulation.combat.enemies.is_empty():
			visited_light = visited_light or simulation.combat._brain.is_lit(simulation.combat.enemies[0].get_tile())
			_tick(simulation, 1)
			simulation.clock.ticks = 3 * DAY + NIGHT + 10
			simulation.combat._rat_ticks.clear()
	_expect(came > 0 and not visited_light, "%d came where it is dark, and none stepped into the light" % came)
	# The light goes on where it is.
	for belt: BeltState in simulation.belts.belts.values():
		if belt.items.is_empty():
			belt.items.append(BeltState.Item.new(&"iron_ore", 400, 0))
	for attempt: int in 8:
		if simulation.combat.enemies.is_empty():
			simulation.combat._send_rat()
	var rat: Enemy = simulation.combat.enemies[0]
	_run_until(simulation, func() -> bool: return rat.state == Enemy.State.TAKING, 400)
	for fire: MachineState in fires:
		fire.input.add(&"wood", 10)
	_tick(simulation, 15)
	_expect(rat.state == Enemy.State.LEAVING, "light on it makes it run")


func _test_workers() -> void:
	var simulation := _create()
	simulation.workers.turn_on()
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(50, 60))
	shelter.input.add(&"food", 10)
	shelter.input.add(&"clean_water", 10)
	simulation.clock.ticks = 2 * DAY
	simulation.workers._next_arrival = 0
	_tick(simulation, 1)
	var worker: Worker = simulation.workers.get_all()[0]
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(64, 60))
	simulation.workers.assign(worker, simulation.workers.settings.jobs[0], [smelter.building.id])
	_run_until(simulation, func() -> bool: return worker.is_on_duty, 200)
	simulation.combat.send_group("east", smelter.building, 0.0)
	_expect(_run_until(simulation, func() -> bool: return worker.flee_ticks > 0, 300), "a worker notices the mites")
	_expect(smelter.building.damage == 0, "before they are there")
	_expect(_run_until(simulation, func() -> bool: return worker.status == Worker.HIDING, 150), "runs to the shelter")
	_expect(not worker.is_on_duty and simulation.workers.describe_status(worker) == "Hiding in the shelter", "and hides")
	simulation.combat.enemies.clear()
	_expect(_run_until(simulation, func() -> bool: return worker.is_on_duty, 500), "and goes back to work afterwards")


## The same without any chunk loaded, which this never has, and far from the
## player in a big world.
func _test_far_away() -> void:
	var world := GeneratedWorld.create(4711)
	var simulation := Simulation.new(world)
	simulation.combat.set_difficulty(&"normal")
	var near: Vector2i = world.start_tile + Vector2i(120, -90)
	var smelter: MachineState = null
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(near, Vector2i(20, 20))):
		if smelter == null and simulation.path_finder.is_free(tile) and simulation.buildings.can_place(BuildingCatalog.find(&"smelter"), tile):
			smelter = _place(simulation, &"smelter", tile)
	simulation.combat.send_group("north", smelter.building, 1.0)
	_expect(_run_until(simulation, func() -> bool: return smelter.building.is_broken(), 900), "an attack 150 tiles from the player breaks a smelter")


## Props are in the way everywhere, but attacks still come from every side, and
## leave the props alone.
func _test_world_with_roads() -> void:
	for world_seed: int in [1, 2, 3]:
		var world: GeneratedWorld = GeneratedWorld.create(world_seed)
		# At the start, and in the middle of a yard.
		for place: Vector2i in [world.start_tile, world.dressing.yards[0].get_center()]:
			for side: String in Combat.SIDES:
				var simulation := Simulation.new(world)
				simulation.combat.set_difficulty(&"normal")
				simulation.free_building = true
				simulation.exploration.reveal(place, 60)
				var smelter: MachineState = null
				for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(place, Vector2i.ONE).grow(4)):
					if smelter == null and simulation.can_place(BuildingCatalog.find(&"smelter"), tile):
						smelter = _place(simulation, &"smelter", tile)
				simulation.combat.send_group(side, smelter.building, 0.3)
				var mites: Array[Enemy] = simulation.combat.enemies.duplicate()
				var is_free: Array[bool] = [true]
				var has_come: bool = _run_until(simulation, func() -> bool:
					for mite: Enemy in mites:
						is_free[0] = is_free[0] and simulation.props.get_at(mite.get_tile()) == null
					return smelter.building.is_broken(), 1100)
				_expect(has_come and is_free[0] and simulation.props._removed.is_empty(), "seed %d, %s, from the %s: %d mites walk around everything and break the smelter" % [world_seed, place, side, mites.size()])


func _test_gun_turret() -> void:
	var simulation := _create()
	var turret: MachineState = _place(simulation, &"gun_turret", Vector2i(60, 60))
	_tick(simulation, 1)
	_expect(turret.status == MachineState.Status.NO_INPUT, "a gun turret needs ammo")
	turret.input.add(&"ammo", 40)
	_expect(turret.accepts(&"iron_ingot") == false and not turret.accepts(&"ammo"), "it takes only ammo, 40 at most")
	_tick(simulation, 20)
	_expect(turret.status == MachineState.Status.IDLE and turret.input.get_count(&"ammo") == 40, "without enemies it uses none")
	var mite: Enemy = _add_enemy(simulation, _settings.mite, Vector2(60.5, 69.5))
	_tick(simulation, 2)
	_expect(mite.health == 40 and not turret.has_task, "out of range")
	mite.position = Vector2(60.5, 68.5)
	mite.next = Enemy.NOWHERE
	_tick(simulation, 6)
	_expect(mite.health == 30 and turret.input.get_count(&"ammo") == 39, "within 8 tiles, each shot takes 10 health and 1 ammo")
	_expect(_run_until(simulation, func() -> bool: return simulation.combat.enemies.is_empty(), 30) and turret.input.get_count(&"ammo") == 36, "4 shots for a mite")
	# Clockwise from right, as on the screen.
	var directions: Array[Vector2] = [Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1), Vector2(0, -1)]
	for index: int in 8:
		_expect(Defenses.get_direction(directions[index]) == index, "direction %d" % index)
	# The nearest first, and a rat drops what it has.
	var rat: Enemy = _add_enemy(simulation, _settings.rat, Vector2(63.5, 60.5))
	rat.carried = {&"iron_ore": 3}
	rat.leave()
	var other: Enemy = _add_enemy(simulation, _settings.mite, Vector2(55.5, 60.5))
	simulation.clock.ticks = 4 * DAY + NIGHT + 5
	_tick(simulation, 6)
	_expect(rat.health < 20 and other.health == 40 and simulation.combat.drops.size() == 1, "it shoots at the nearest, and a rat drops what it stole")
	simulation.combat.damage_building(turret.building, 1000)
	other.health = 40
	_tick(simulation, 20)
	_expect(other.health == 40, "a broken one doesn't shoot")
	# From a conveyor.
	var fed: MachineState = _place(simulation, &"gun_turret", Vector2i(70, 70))
	var building: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"conveyor"), Vector2i(69, 70), 0, true)
	simulation.belts.belts[building.id].items.append(BeltState.Item.new(&"ammo", 400, 0))
	_tick(simulation, 20)
	_expect(fed.input.get_count(&"ammo") == 1, "conveyors bring ammo")


func _test_shock_turret() -> void:
	var simulation := _create()
	var turret: MachineState = _place(simulation, &"shock_turret", Vector2i(60, 60))
	var mite: Enemy = _add_enemy(simulation, _settings.mite, Vector2(60.5, 63.5))
	_tick(simulation, 10)
	_expect(turret.status == MachineState.Status.NO_POWER and mite.health == 40, "a shock turret needs power")
	_place(simulation, &"generator", Vector2i(62, 60)).input.add(&"coal", 10)
	_tick(simulation, 5)
	_expect(turret.building.get_power_use() == 25 and mite.health == 30, "25 kW, and 10 health per shock")
	simulation.combat.enemies.clear()
	var drone: Enemy = _add_enemy(simulation, _settings.drone, Vector2(60.5, 63.5))
	_run_until(simulation, func() -> bool: return drone.hits == 1, 10)
	_expect(drone.health == 40, "twice as much for drones")
	simulation.combat.enemies.clear()
	mite = _add_enemy(simulation, _settings.mite, Vector2(60.5, 66.5))
	_tick(simulation, 1)
	_expect(not turret.has_task, "its range is 5 tiles")


func _test_floodlight() -> void:
	var simulation := _create()
	_build_line(simulation)
	var light: MachineState = _place(simulation, &"floodlight", Vector2i(60, 64))
	_place(simulation, &"generator", Vector2i(60, 66)).input.add(&"coal", 50)
	_tick(simulation, 1)
	_expect(light.status == MachineState.Status.IDLE and light.building.get_power_use() == 5, "off by day")
	simulation.clock.ticks = 4 * DAY + NIGHT + 10
	_tick(simulation, 1)
	_expect(light.is_running(), "on at night")
	simulation.combat._send_rat()
	_expect(simulation.combat.enemies.is_empty(), "one floodlight keeps rats off 12 conveyors")
	light.is_on = false
	_tick(simulation, 1)
	simulation.combat._send_rat()
	_expect(simulation.combat.enemies.size() == 1, "until it is off")


func _test_repair_station() -> void:
	var simulation := _create()
	var station: MachineState = _place(simulation, &"repair_station", Vector2i(60, 60))
	var near: MachineState = _place(simulation, &"smelter", Vector2i(67, 60))
	var far: MachineState = _place(simulation, &"smelter", Vector2i(69, 64))
	var wall: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"wall"), Vector2i(60, 65), 0, true)
	_tick(simulation, 1)
	_expect(station.status == MachineState.Status.IDLE, "with nothing damaged it needs no components")
	simulation.combat.damage_building(near.building, 70)
	simulation.combat.damage_building(far.building, 70)
	simulation.combat.damage_building(wall, 300)
	_tick(simulation, 1)
	_expect(station.status == MachineState.Status.NO_INPUT, "then it does")
	station.input.add(&"mechanical_component", 10)
	_tick(simulation, 50)
	_expect(wall.damage == 250 and station.input.get_count(&"mechanical_component") == 9, "1 component for 50 health in 5 seconds, broken ones first")
	_run_until(simulation, func() -> bool: return near.building.damage == 0, 200)
	_tick(simulation, 260)
	_expect(near.building.damage == 0 and wall.damage == 0 and station.input.get_count(&"mechanical_component") == 2, "then the others")
	_expect(far.building.damage == 70 and station.status == MachineState.Status.IDLE, "but only within 8 tiles")


func _test_gates() -> void:
	var simulation := _create()
	var gate: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"gate"), Vector2i(60, 60), 1, true)
	simulation.player_position = Vector2(65.0, 65.0)
	_tick(simulation, 1)
	_expect(not gate.is_open and simulation.path_finder.is_closed(gate.tile) and not simulation.path_finder.is_solid(gate.tile), "a gate is closed, but no obstacle for workers")
	simulation.player_position = Vector2(60.5, 61.8)
	_tick(simulation, 1)
	_expect(gate.is_open and simulation.path_finder.is_closed(gate.tile), "it opens for the player, but not for enemies")
	# A worker behind walls, with one gate.
	simulation = _create()
	simulation.workers.turn_on()
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(50, 60))
	shelter.input.add(&"food", 10)
	shelter.input.add(&"clean_water", 10)
	simulation.clock.ticks = 2 * DAY
	simulation.workers._next_arrival = 0
	_tick(simulation, 1)
	var worker: Worker = simulation.workers.get_all()[0]
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(64, 60))
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(61, 57, 8, 8)):
		if not Rect2i(62, 58, 6, 6).has_point(tile):
			var id: StringName = &"gate" if tile == Vector2i(68, 60) else &"wall"
			simulation.buildings.place(BuildingCatalog.find(id), tile, 0, true)
	gate = simulation.buildings.get_at(Vector2i(68, 60))
	simulation.workers.assign(worker, simulation.workers.settings.jobs[0], [smelter.building.id])
	_expect(_run_until(simulation, func() -> bool: return worker.get_tile() == gate.tile, 300) and gate.is_open, "a worker goes through a gate")
	_expect(_run_until(simulation, func() -> bool: return worker.is_on_duty, 100), "to work behind walls")
	_tick(simulation, 1)
	_expect(not gate.is_open, "and it closes again")


func _test_player() -> void:
	var simulation := _create(&"peaceful")
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(60, 60))
	simulation.combat.damage_building(smelter.building, 1000)
	simulation.player_position = Vector2(61.0, 62.5)
	simulation.is_gathering = true
	_tick(simulation, 30)
	_expect(smelter.building.is_broken(), "no repair without components")
	simulation.player_inventory.add(&"mechanical_component", 5)
	_tick(simulation, 10)
	_expect(smelter.building.damage == 150 and simulation.player_inventory.get_count(&"mechanical_component") == 4, "E repairs 50 health with 1 component in a second")
	_tick(simulation, 100)
	_expect(smelter.building.damage == 0 and simulation.player_inventory.get_count(&"mechanical_component") == 1, "and stops when it is done")
	var enemy: Enemy = _add_enemy(simulation, _settings.mite, Vector2(61.0, 63.5))
	simulation.combat.damage_building(smelter.building, 10)
	simulation.combat.difficulty = _settings.difficulties[1]
	_tick(simulation, 1)
	_expect(enemy.health == 15 and smelter.building.damage == 10, "enemies come before repairs: one hit takes 25 health")
	_tick(simulation, 6)
	_expect(simulation.combat.enemies.is_empty(), "two are enough for a mite")
	simulation.is_gathering = false
	enemy = _add_enemy(simulation, _settings.mite, Vector2(61.0, 63.5))
	_tick(simulation, 5)
	_expect(enemy.health == 40, "nothing happens without E")


func _test_ammo() -> void:
	var simulation := _create()
	for id: StringName in [&"workbench", &"assembler"]:
		var machine: MachineState = _place(simulation, id, Vector2i(60, 60) if id == &"workbench" else Vector2i(64, 60))
		var recipe: RecipeDefinition = machine.definition.get_recipes().filter(func(candidate: RecipeDefinition) -> bool: return candidate.outputs.has(&"ammo"))[0]
		_expect(recipe.inputs == {&"iron_ingot": 1} and recipe.outputs == {&"ammo": 4}, "%s: 1 ingot for 4 ammo" % id)
		simulation.free_building = false
		_expect(simulation.get_recipe_lock(recipe).id == &"defense", "once Defense is researched")
		simulation.free_building = true
		simulation.set_recipe(machine, recipe)
		machine.input.add(&"iron_ingot", 2)
		_place(simulation, &"generator", Vector2i(67, 60)).input.add(&"coal", 5) if id == &"assembler" else null
		_tick(simulation, 210)
		_expect(machine.output.get_count(&"ammo") == 8, "makes it")
	for id: StringName in [&"gun_turret", &"wall", &"gate", &"floodlight", &"repair_station", &"shock_turret"]:
		var definition: BuildingDefinition = BuildingCatalog.find(id)
		_expect(definition.category == BuildingDefinition.Category.DEFENSE and TechnologyCatalog.find_for_building(id) != null, "%s is in the Defense tab and has to be researched" % id)


## Two gun turrets hold the first attack, and a big one needs more.
func _test_defended_factory() -> void:
	for side: String in Combat.SIDES:
		var simulation := _create()
		var smelter: MachineState = _place(simulation, &"smelter", Vector2i(60, 60))
		for tile: Vector2i in [Vector2i(58, 58), Vector2i(63, 63)]:
			_place(simulation, &"gun_turret", tile).input.add(&"ammo", 40)
		simulation.combat.send_group(side, smelter.building, 0.0)
		_run_until(simulation, func() -> bool: return simulation.combat.enemies.is_empty(), 1500)
		var lost: int = 0
		for building: PlacedBuilding in simulation.buildings.get_all():
			lost += int(building.is_broken())
		_expect(lost == 0 and simulation.combat.enemies.is_empty(), "two turrets stop a small attack from the %s, %d damage" % [side, smelter.building.damage])


func _test_beacon() -> void:
	var simulation := _create()
	var generator: MachineState = _place(simulation, &"advanced_generator", Vector2i(56, 60))
	generator.input.add(&"coal", 50)
	var beacon: MachineState = _place(simulation, &"beacon", Vector2i(60, 60))
	simulation.combat.attacks.clear()
	var waves: Array[Combat.Attack] = []
	var warned_at: Array[int] = []
	var sizes: Array[int] = []
	simulation.combat.warned.connect(func(_attack: Combat.Attack, _is_soon: bool) -> void: warned_at.append(beacon.progress))
	simulation.combat.attack_started.connect(func(attack: Combat.Attack) -> void: waves.append(attack))
	_tick(simulation, 100)
	_expect(beacon.status == MachineState.Status.WORKING and beacon.progress == 100, "the Beacon calls")
	var saved: Array[String] = []
	while not beacon.has_called and simulation.clock.ticks < 2 * DAY:
		var count: int = waves.size()
		simulation.tick()
		generator.input.add(&"coal", 50)
		if waves.size() > count:
			sizes.append(simulation.combat.enemies.size())
			# Beaten at once, except for the damage that is tested below.
			simulation.combat.enemies.clear()
		if beacon.progress == 2200 and saved.is_empty():
			saved.append("done")
			SaveManager.save_game(simulation, _save_path)
			var loaded := Simulation.new(WorldData.new())
			_expect(SaveManager.load_game(loaded, _save_path) == OK and _to_text(loaded) == _to_text(simulation), "it can be saved in between")
	_expect(warned_at == [300, 2100, 3900], "3 warnings while it works: %s" % [warned_at])
	var sides: Dictionary[String, bool] = {}
	for attack: Combat.Attack in waves:
		sides[attack.side] = true
	_expect(waves.size() == 3 and sides.size() == 3, "3 waves from different sides: %s" % [sides.keys()])
	_expect(sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] == 13, "each larger: %s" % [sizes])
	_expect(beacon.has_called, "and then someone answers")

	# What damage does, and what else does.
	simulation = _create()
	generator = _place(simulation, &"advanced_generator", Vector2i(56, 60))
	beacon = _place(simulation, &"beacon", Vector2i(60, 60))
	generator.input.add(&"coal", 50)
	_tick(simulation, 1000)
	simulation.combat.enemies.clear()
	var progress: int = beacon.progress
	for building: PlacedBuilding in [beacon.building, generator.building]:
		simulation.combat.damage_building(building, 1000)
		_tick(simulation, 50)
		_expect(beacon.status != MachineState.Status.WORKING and beacon.progress == progress, "damage to the %s pauses it" % building.definition.display_name)
		simulation.combat.repair_building(building, 50)
		_tick(simulation, 1)
		progress += 1
		_expect(beacon.status == MachineState.Status.WORKING and beacon.progress == progress, "and it goes on where it was")
	simulation.combat.enemies.clear()
	generator.is_on = false
	_tick(simulation, 1)
	_expect(beacon.progress == 0, "without power for another reason it starts over")
	generator.is_on = true
	_tick(simulation, 301)
	_expect(simulation.combat._wave_sides.size() == 1 and simulation.combat.attacks.any(func(attack: Combat.Attack) -> bool: return attack.wave == 1), "and so do the waves")
	simulation.combat.damage_building(generator.building, 1000)
	beacon.is_on = false
	_tick(simulation, 2)
	_expect(beacon.progress == 0 and simulation.combat._wave_sides.is_empty() and simulation.combat.attacks.all(func(attack: Combat.Attack) -> bool: return attack.wave == 0), "switched off, it starts over in any case")
	# Peaceful.
	simulation = _create(&"peaceful")
	_place(simulation, &"advanced_generator", Vector2i(56, 60)).input.add(&"coal", 50)
	beacon = _place(simulation, &"beacon", Vector2i(60, 60))
	_tick(simulation, 1500)
	_expect(beacon.progress == 1500 and simulation.combat.attacks.is_empty(), "nobody comes to a peaceful one")


func _add_enemy(simulation: Simulation, definition: EnemyDefinition, position: Vector2) -> Enemy:
	var enemy: Enemy = simulation.combat._create_enemy(definition, Vector2i(position.floor()))
	enemy.position = position
	enemy.last_position = position
	enemy.home = Vector2i(40, 40)
	simulation.combat.enemies.append(enemy)
	simulation.combat.enemies_changed.emit()
	return enemy


func _test_saves() -> void:
	var simulation := _create()
	var belts: Array[BeltState] = _build_line(simulation)
	_place(simulation, &"smelter", Vector2i(60, 66))
	simulation.player_position = Vector2(30.0, 30.0)
	simulation.clock.ticks = 6 * DAY + NIGHT + 10
	simulation.combat._threat = 40 * Combat.THREAT_PARTS
	simulation.combat._send_rat()
	_run_until(simulation, func() -> bool: return simulation.combat.enemies[0].carried.size() > 0, 400)
	simulation.combat.hurt_enemy(simulation.combat.enemies[0], 1)
	simulation.combat._send_rat()
	simulation.combat.send_group("north", simulation.buildings.get_all()[-1], 1.0)
	_tick(simulation, 120)
	simulation.combat.damage_building(belts[0].building, 30)
	SaveManager.save_game(simulation, _save_path)
	var loaded := Simulation.new(WorldData.new())
	_expect(SaveManager.load_game(loaded, _save_path) == OK, "a game in the middle of an attack loads")
	_expect(_to_text(loaded) == _to_text(simulation), "exactly the same")
	_expect(loaded.combat.enemies.size() == simulation.combat.enemies.size() and loaded.combat.difficulty.id == &"normal" and loaded.combat.damaged.size() == simulation.combat.damaged.values().size(), "with %d enemies and the damage" % loaded.combat.enemies.size())
	var smelter: PlacedBuilding = loaded.buildings.get_all()[-1]
	_expect(_run_until(loaded, func() -> bool: return smelter.is_broken(), 600), "and the attack goes on")
	var before: String = _to_text(loaded)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	var damages: Dictionary[String, Callable] = {
		"nothing about combat": func(contents: Dictionary) -> void: contents.erase("combat"),
		"another difficulty": func(contents: Dictionary) -> void: contents["combat"]["difficulty"] = "impossible",
		"no threat": func(contents: Dictionary) -> void: contents["combat"].erase("threat"),
		"an unknown side": func(contents: Dictionary) -> void: contents["combat"]["attacks"][0]["side"] = "up",
		"an unknown wave": func(contents: Dictionary) -> void: contents["combat"]["attacks"][0]["wave"] = 9.0,
		"an unknown enemy": func(contents: Dictionary) -> void: contents["combat"]["enemies"][0]["type"] = "cat",
		"an enemy outside": func(contents: Dictionary) -> void: contents["combat"]["enemies"][0]["x"] = 4000.5,
		"unknown items": func(contents: Dictionary) -> void: contents["combat"]["drops"][0]["items"] = {"gold": 5.0},
		"peace with enemies": func(contents: Dictionary) -> void: contents["combat"]["difficulty"] = "peaceful",
		"negative damage": func(contents: Dictionary) -> void: contents["buildings"][0]["damage"] = -4.0,
	}
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		var file := FileAccess.open(_save_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(contents))
		file.close()
		_expect(SaveManager.load_game(loaded, _save_path) == ERR_FILE_CORRUPT and _to_text(loaded) == before, "rejects %s and changes nothing" % damage)


func _test_old_saves() -> void:
	for save: String in ["save_v4", "save_v12", "save_v20_generated", "save_v22", "save_v22_generated", "save_v23", "save_v23_generated"]:
		var simulation := Simulation.new(WorldData.new())
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads" % save)
		if save.begins_with("save_v23"):
			_expect(simulation.combat.difficulty.id == &"normal" and simulation.combat.damaged.size() == 1 and simulation.combat.enemies.size() == 6, "with its attack and damage")
			continue
		_expect(simulation.combat.difficulty.id == &"peaceful" and simulation.combat.damaged.values().is_empty(), "peaceful, and nothing is damaged")
		if save.begins_with("save_v22"):
			_expect(simulation.workers.get_all().size() == 1 and simulation.workers.get_all()[0].job != null, "with its worker and their job")
		simulation.combat.set_difficulty(&"hard")
		_expect(simulation.combat.attacks.size() == 1, "it can be switched")
		var again := Simulation.new(WorldData.new())
		SaveManager.save_game(simulation, _save_path)
		_expect(SaveManager.load_game(again, _save_path) == OK and again.combat.difficulty.id == &"hard", "and stays so when saved")


func _test_in_game() -> void:
	_main = MainMenu.create_game(WorldData.new())
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	var player: Player = _main.get_node("Entities/Player")
	var manager: EnemyManager = _main.get_node("EnemyManager")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var overview: FactoryOverview = _main.get_node("Interface/FactoryOverview")
	await _wait(2)
	await _press(KEY_TAB)
	_expect(overview.visible and not overview._threat.visible, "a peaceful game shows no threat")
	await _press(KEY_TAB)
	_simulation.free_building = true
	_simulation.exploration.reveal(Vector2i(64, 64), 30)
	for gatherable: GatherableData.Gatherable in _simulation.gatherables.get_all():
		if Rect2i(50, 50, 26, 26).has_point(gatherable.tile):
			_simulation.gatherables.set_exists(gatherable.tile, false)
	_simulation.combat.set_difficulty(&"normal")
	var smelter: MachineState = _place(_simulation, &"smelter", Vector2i(60, 60))
	var other: MachineState = _place(_simulation, &"smelter", Vector2i(60, 65))
	var battery: MachineState = _place(_simulation, &"battery", Vector2i(66, 60))
	battery.charge = battery.get_charge_capacity()
	_build_line(_simulation)
	player.move_to(Vector2(64.5, 64.5))
	_simulation.combat._threat = 60 * Combat.THREAT_PARTS

	var attack: Combat.Attack = _simulation.combat.attacks[0]
	attack.start = _simulation.clock.ticks + DAY + 1
	await _wait(12)
	var text: String = "Attack from the %s in 1 day. Prepare your defenses." % attack.side
	_expect(bar._warning.text == text, bar._warning.text)
	await _press(KEY_TAB)
	_expect(overview._threat.visible, "the overview shows the threat")
	await _save_picture("overview")
	await _press(KEY_TAB)

	_simulation.combat.send_group("north", smelter.building, 0.6)
	_expect(manager._views.size() == _simulation.combat.enemies.size(), "each enemy has a picture")
	var index: int = 0
	for enemy: Enemy in _simulation.combat.enemies:
		enemy.position = Vector2(54.5 + index % 4 * 1.5, 55.5 + index / 4)
		enemy.last_position = enemy.position
		enemy.next = Enemy.NOWHERE
		index += 1
	_simulation.combat.damage_building(other.building, 80)
	var drop := Combat.Drop.new()
	drop.tile = Vector2i(67, 66)
	drop.items = {&"iron_ore": 3, &"coal": 2}
	_simulation.combat.drops.append(drop)
	await _wait(60)
	await _save_picture("coming")
	await _wait(150)
	await _save_picture("biting")
	_simulation.combat.damage_building(smelter.building, 1000)
	await _wait(20)
	await _save_picture("broken")
	_simulation.clock.ticks = 6 * DAY + NIGHT + 400
	_simulation.combat._rat_ticks.clear()
	_simulation.combat.attacks.clear()
	_simulation.combat.enemies.clear()
	_simulation.combat._send_rat()
	await _wait(1)
	var rat: Enemy = _simulation.combat.enemies[0]
	for frame: int in 900:
		if rat.state == Enemy.State.TAKING:
			break
		await _wait(1)
	await _save_picture("rat")
	_expect(rat.state == Enemy.State.TAKING and manager._views.size() == 1, "a rat at the belt")
	_simulation.combat.set_difficulty(&"peaceful")
	_expect(manager._views.is_empty(), "nobody is left in peace")
	_main.free()
	await _wait(1)


func _test_defenses_in_game() -> void:
	_main = MainMenu.create_game(WorldData.new())
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	var player: Player = _main.get_node("Entities/Player")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	_simulation.exploration.reveal(Vector2i(64, 64), 30)
	for gatherable: GatherableData.Gatherable in _simulation.gatherables.get_all():
		if Rect2i(50, 50, 26, 26).has_point(gatherable.tile):
			_simulation.gatherables.set_exists(gatherable.tile, false)
	await _wait(2)
	bar.show_category(BuildingDefinition.Category.DEFENSE)
	_expect(bar._tabs.size() == 5 and bar._get_buildings(BuildingDefinition.Category.DEFENSE).size() == 6, "a tab with 6 defenses")
	await _wait(2)
	await _save_picture("locked")
	await _press(KEY_Y)
	var screen: ResearchScreen = _main.get_node("Interface/ResearchScreen")
	for scroll: Node in screen.find_children("*", "ScrollContainer", true, false):
		(scroll as ScrollContainer).scroll_vertical = 10000
	await _wait(3)
	await _save_picture("research")
	await _press(KEY_Y)

	_simulation.free_building = true
	_simulation.player_inventory.add(&"mechanical_component", 3)
	_simulation.combat.set_difficulty(&"normal")
	(_main.get_node("SimulationRunner") as SimulationRunner).free_building_changed.emit(true)
	_place(_simulation, &"generator", Vector2i(60, 58)).input.add(&"coal", 20)
	var smelter: MachineState = _place(_simulation, &"smelter", Vector2i(62, 58))
	var gun: MachineState = _place(_simulation, &"gun_turret", Vector2i(61, 63))
	gun.input.add(&"ammo", 30)
	var shock: MachineState = _place(_simulation, &"shock_turret", Vector2i(66, 60))
	var station: MachineState = _place(_simulation, &"repair_station", Vector2i(59, 61))
	_place(_simulation, &"floodlight", Vector2i(64, 62))
	var workbench: MachineState = _place(_simulation, &"workbench", Vector2i(57, 62))
	for x: int in range(58, 70):
		var id: StringName = &"gate" if x == 63 else &"wall"
		_simulation.buildings.place(BuildingCatalog.find(id), Vector2i(x, 66), 0, true)
	for y: int in range(63, 66):
		_simulation.buildings.place(BuildingCatalog.find(&"gate" if y == 64 else &"wall"), Vector2i(69, y), 1 if y == 64 else 0, true)
	var gate: PlacedBuilding = _simulation.buildings.get_at(Vector2i(63, 66))
	player.move_to(Vector2(63.5, 68.5))
	await _wait(10)
	_expect(not gate.is_open, "the gate is closed")
	await _save_picture("defenses")
	# Up on the screen is towards both lower X and lower Y.
	Input.action_press("move_up")
	Input.action_press("move_right")
	for frame: int in 200:
		await _wait(1)
		if _simulation.player_position.y < 65.0:
			break
	Input.action_release("move_up")
	Input.action_release("move_right")
	_expect(_simulation.player_position.y < 65.5, "the player walks through it: %s" % _simulation.player_position)

	player.move_to(Vector2(62.5, 64.5))
	await _wait(3)
	panel._open(gun)
	await _wait(3)
	_expect(panel._status.text == "Ready" and panel._input_slots.has(&"ammo") and not panel._rate.visible, "a turret's window: %s" % panel._status.text)
	await _save_picture("gun_window")
	panel.close()
	player.move_to(Vector2(59.5, 63.5))
	await _wait(3)
	panel._open(workbench)
	panel._show_settings(true)
	await _wait(3)
	await _save_picture("workbench")
	panel._open(station)
	await _wait(3)
	_expect(panel._status.text == "Idle, nothing to repair", panel._status.text)
	await _save_picture("station_window")
	panel.close()

	_simulation.combat.damage_building(smelter.building, 1000)
	player.move_to(Vector2(63.0, 60.7))
	await _wait(10)
	_expect(bar._warning.text == "Hold E to repair the Smelter.", bar._warning.text)
	await _save_picture("broken")
	Input.action_press("gather")
	await _wait(80)
	Input.action_release("gather")
	_expect(not smelter.building.is_broken(), "E repairs it")
	_simulation.clock.ticks = 6 * DAY + NIGHT + 300
	_simulation.combat.attacks.clear()
	for index: int in 6:
		_add_enemy(_simulation, _settings.mite, Vector2(57.5 + index * 1.6, 70.5))
	for index: int in 2:
		_add_enemy(_simulation, _settings.drone, Vector2(69.5 + index, 58.5))
	await _wait(1)
	var is_shown: bool = false
	for frame: int in 90:
		await _wait(1)
		if gun.shots > 1 and shock.shots > 1:
			is_shown = true
			await _save_picture("night")
			break
	_expect(is_shown, "both turrets shoot")
	for frame: int in 12:
		await _wait(1)
	await _save_picture("night_2")
	var mite: Enemy = _add_enemy(_simulation, _settings.mite, _simulation.player_position + Vector2(0.0, 1.0))
	Input.action_press("gather")
	await _wait(12)
	Input.action_release("gather")
	_expect(mite.health < 40, "E hits a mite")
	_main.free()
	await _wait(1)


## 40 enemies in a factory of 150 machines.
func _test_speed() -> void:
	var simulation := _create()
	for index: int in 150:
		_place(simulation, [&"smelter", &"generator", &"assembler"][index % 3], Vector2i(44 + index % 15 * 3, 48 + index / 15 * 4))
	var idle: float = _measure(simulation, 100)[0]
	for side: String in Combat.SIDES:
		simulation.combat.send_group(side, simulation.buildings.get_all()[0], 1.0)
	simulation.combat.enemies.resize(40)
	var times: Array[float] = _measure(simulation, 600)
	print("one tick: %.2f ms without enemies, %.2f ms with 40, at most %.1f ms" % [idle, times[0], times[1]])
	_expect(times[0] - idle < 5.0 and times[1] < 45.0, "40 enemies are cheap")


## Average and longest tick in milliseconds.
func _measure(simulation: Simulation, ticks: int) -> Array[float]:
	var total: int = 0
	var longest: int = 0
	for index: int in ticks:
		var start: int = Time.get_ticks_usec()
		simulation.tick()
		var time: int = Time.get_ticks_usec() - start
		total += time
		longest = maxi(longest, time)
	return [total / 1000.0 / ticks, longest / 1000.0]


## Normal, without anything growing on the ground near the start.
func _create(difficulty: StringName = &"normal") -> Simulation:
	var simulation := Simulation.new(WorldData.new())
	simulation.free_building = true
	simulation.exploration.reveal(Vector2i(64, 64), 40)
	simulation.combat.set_difficulty(difficulty)
	return simulation


func _build_factory(simulation: Simulation) -> void:
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(60, 60))
	smelter.input.add(&"iron_ore", 100)
	smelter.input.add(&"coal", 100)
	_place(simulation, &"generator", Vector2i(63, 60)).input.add(&"coal", 10)
	_build_line(simulation)


## 12 conveyors full of iron ore that lead nowhere.
func _build_line(simulation: Simulation) -> Array[BeltState]:
	var belts: Array[BeltState] = []
	for x: int in 12:
		var building: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(&"conveyor"), Vector2i(54 + x, 62), 0, true)
		var belt: BeltState = simulation.belts.belts[building.id]
		belt.items.append(BeltState.Item.new(&"iron_ore", 900, 0))
		belt.items.append(BeltState.Item.new(&"iron_ore", 400, 0))
		belts.append(belt)
	return belts


func _count_everywhere(simulation: Simulation) -> int:
	var count: int = simulation.player_inventory.get_total()
	for belt: BeltState in simulation.belts.belts.values():
		count += belt.items.size()
	for enemy: Enemy in simulation.combat.enemies:
		for amount: int in enemy.carried.values():
			count += amount
	for drop: Combat.Drop in simulation.combat.drops:
		for amount: int in drop.items.values():
			count += amount
	return count


func _place(simulation: Simulation, id: StringName, tile: Vector2i, rotation: int = 0) -> MachineState:
	var building: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(id), tile, rotation, true)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
	return simulation.machines.get(building.id)


func _tick(simulation: Simulation, ticks: int) -> void:
	for index: int in ticks:
		simulation.tick()


## Returns whether it came true in time.
func _run_until(simulation: Simulation, condition: Callable, most_ticks: int) -> bool:
	for index: int in most_ticks:
		if condition.call():
			return true
		simulation.tick()
	return condition.call()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _press(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await _wait(1)


func _save_picture(picture: String) -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if not arguments.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [arguments[0], picture])


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", what])
	_failures += int(not condition)
