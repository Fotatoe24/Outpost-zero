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
	_test_saves()
	_test_old_saves()
	_test_speed()
	await _test_in_game()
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
	_expect(simulation.get_damaged_buildings() == [smelter.building], "and is known as damaged")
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
	_expect(smelter.building.damage == 0 and simulation.get_damaged_buildings() == [shelter.building], "never above full health")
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
	_expect(loaded.combat.enemies.size() == simulation.combat.enemies.size() and loaded.combat.difficulty.id == &"normal" and loaded.get_damaged_buildings().size() == simulation.get_damaged_buildings().size(), "with %d enemies and the damage" % loaded.combat.enemies.size())
	var smelter: PlacedBuilding = loaded.buildings.get_all()[-1]
	_expect(_run_until(loaded, func() -> bool: return smelter.is_broken(), 600), "and the attack goes on")
	var before: String = _to_text(loaded)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	var damages: Dictionary[String, Callable] = {
		"nothing about combat": func(contents: Dictionary) -> void: contents.erase("combat"),
		"another difficulty": func(contents: Dictionary) -> void: contents["combat"]["difficulty"] = "impossible",
		"no threat": func(contents: Dictionary) -> void: contents["combat"].erase("threat"),
		"an unknown side": func(contents: Dictionary) -> void: contents["combat"]["attacks"][0]["side"] = "up",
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
	for save: String in ["save_v4", "save_v12", "save_v20_generated", "save_v22", "save_v22_generated"]:
		var simulation := Simulation.new(WorldData.new())
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads" % save)
		_expect(simulation.combat.difficulty.id == &"peaceful" and simulation.get_damaged_buildings().is_empty(), "peaceful, and nothing is damaged")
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
