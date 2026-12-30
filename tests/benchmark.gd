extends SceneTree
## Measures how fast a factory of 300 machines and 500 conveyors runs, all of it
## in loaded chunks and most of it on the screen, and then with 40 enemies. Not a test, because the numbers
## depend on the computer. Needs a window:
## godot --path . -s res://tests/benchmark.gd
## With a seed after --, it runs in that new world, with its roads and props.

const MACHINES := 300
const BELTS := 500
const ENEMIES := 40
const WARM_UP_SECONDS := 2.0
const MEASURE_SECONDS := 4.0
## Ten of these stand side by side in each row of the grid.
const COLUMN := 4
const ROW := 5

var _simulation: Simulation
var _runner: SimulationRunner
var _main: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		_main = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	else:
		_main = MainMenu.create_game(GeneratedWorld.create(int(args[0])))
	root.add_child(_main)
	_runner = _main.get_node("SimulationRunner")
	_simulation = _runner.simulation
	_build()
	await process_frame
	var player: Player = _main.get_node("Entities/Player")
	player._zoom_index = 0
	player._apply_zoom()
	var views: Dictionary = (_main.get_node("BuildingManager") as BuildingManager)._views
	print("%d machines, %d conveyors, %d of %d shown" % [
		_simulation.machines.size(), _simulation.belts.belts.size(), views.size(), _simulation.buildings.get_all().size()
	])
	for is_night: bool in [false, true]:
		for speed: int in [SimulationRunner.NORMAL_SPEED, SimulationRunner.FAST_SPEED]:
			if is_night:
				_simulation.clock.ticks += _simulation.clock.get_ticks_until_night() + 600
			else:
				_simulation.clock.ticks = 600
			await _measure("%s, %2dx" % ["night" if is_night else "day  ", speed], speed)
	_measure_ticks()
	_runner.set_physics_process(true)
	_simulation.combat.set_difficulty(&"normal")
	for is_night: bool in [false, true]:
		_simulation.clock.ticks = 600
		if is_night:
			_simulation.clock.ticks += _simulation.clock.get_ticks_until_night() + 600
		await _measure("%s, %d enemies" % ["night" if is_night else "day  ", ENEMIES], SimulationRunner.NORMAL_SPEED)
	_measure_ticks()
	quit()


## Woods, stones and deposits don't matter, so everything is placed directly.
func _build() -> void:
	var data: BuildingData = _simulation.buildings
	var center: Vector2i = _simulation.world_data.start_tile
	_simulation.exploration.reveal(center, 200)
	_simulation.free_building = true
	var ids: Array[StringName] = [&"smelter", &"assembler", &"generator", &"smelter", &"water_purifier", &"workbench", &"storage"]
	var machines: int = 0
	var belts: int = 0
	for ring: int in 40:
		for y: int in range(-ring, ring + 1):
			for x: int in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var tile: Vector2i = center + Vector2i(x * COLUMN, y * ROW)
				if ring == 0:
					continue
				if machines < MACHINES:
					var building: PlacedBuilding = data.place(BuildingCatalog.find(ids[machines % ids.size()]), tile, 0, true)
					if building != null:
						machines += 1
						_simulation.buildings.upgrade(building.id, true) if building.get_next_upgrade() != null else null
				for step: int in COLUMN:
					if belts < BELTS and data.place(BuildingCatalog.find(&"conveyor"), tile + Vector2i(step, 3), 0, true) != null:
						belts += 1
	_feed()


## Keeps everything busy. Items on the conveyors run in long lines.
func _feed() -> void:
	for machine: MachineState in _simulation.machines.values():
		for recipe: RecipeDefinition in machine.definition.get_recipes():
			for item_id: StringName in recipe.inputs:
				machine.input.add(item_id, 100)
		if not machine.is_storage():
			machine.output.clear()
	for belt: BeltState in _simulation.belts.belts.values():
		if belt.items.is_empty():
			belt.items.append(BeltState.Item.new(&"iron_ore", 0, belt.building.rotation))


## So that there are always 40, on their way or biting.
func _send_enemies() -> void:
	var combat: Combat = _simulation.combat
	combat.attacks.clear()
	for enemy: Enemy in combat.enemies.duplicate():
		if enemy.state == Enemy.State.LEAVING:
			combat.remove_enemy(enemy)
	while combat.enemies.size() < ENEMIES:
		var side: String = Combat.SIDES.keys()[combat.enemies.size() % 4]
		combat.send_group(side, _simulation.buildings.get_all()[0], 1.0)
		for enemy: Enemy in combat.enemies:
			enemy.leaves_at = _simulation.clock.ticks + 100_000
	combat.enemies.resize(ENEMIES)
	for building: PlacedBuilding in combat.damaged.values():
		combat.repair_building(building, 1000)


func _measure(what: String, speed: int) -> void:
	_runner.speed = speed
	var start: int = Time.get_ticks_usec()
	var last: int = start
	var ends: int = start + int((WARM_UP_SECONDS + MEASURE_SECONDS) * 1e6)
	var next_feed: int = start
	var frames := PackedFloat64Array()
	var first_tick: int = 0
	while last < ends:
		await process_frame
		var now: int = Time.get_ticks_usec()
		if now - start > WARM_UP_SECONDS * 1e6:
			if frames.is_empty():
				first_tick = _simulation.clock.ticks
			frames.append((now - last) / 1000.0)
		last = now
		if now > next_feed:
			next_feed = now + 1_000_000
			_feed()
			if _simulation.combat.difficulty.has_enemies:
				_send_enemies()
	var total: float = 0.0
	for frame: float in frames:
		total += frame
	frames.sort()
	print("%s: %5.1f FPS, slowest 1%% %5.1f ms, %.1fx the normal speed" % [
		what, 1000.0 * frames.size() / total, frames[int(frames.size() * 0.99)],
		(_simulation.clock.ticks - first_tick) * 1000.0 / Simulation.TICKS_PER_SECOND / total,
	])


func _measure_ticks() -> void:
	_runner.set_physics_process(false)
	var start: int = Time.get_ticks_usec()
	for index: int in 200:
		if index % 50 == 0:
			_feed()
		_simulation.tick()
	print("one tick: %.2f ms" % ((Time.get_ticks_usec() - start) / 200.0 / 1000.0))
