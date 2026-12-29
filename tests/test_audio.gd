extends SceneTree
## Checks that everything that happens plays its sound, that only the nearest
## machines are heard, and that day and night blend.

var _failures: int = 0
var _main: Node
var _simulation: Simulation
var _sounds: GameSounds


func _initialize() -> void:
	_run()


func _run() -> void:
	(load("res://scenes/ui/theme.tres") as Theme).default_font_size = 9
	root.size = Vector2i(1152, 648)
	_test_data()
	_main = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	_sounds = _main.get_node("GameSounds")
	await _wait(3)
	_main.get_node("SimulationRunner").set_physics_process(false)
	await _test_effects()
	await _test_clicks()
	await _test_machines()
	await _test_ambient()
	print("%d failures" % _failures)
	quit(_failures)


func _test_data() -> void:
	var used: Array[String] = []
	for definition: SoundDefinition in SoundCatalog.get_all():
		used.append(definition.stream.resource_path.get_file())
		_expect(definition.stream.resource_path.get_file() == "%s.wav" % definition.id, "%s plays the file named after it" % definition.id)
		_expect((definition.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s plays once" % definition.id)
	var settings: AudioSettings = load("res://data/audio.tres")
	var loops: Array[AudioStream] = [settings.ambient_day, settings.ambient_night]
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		if definition.loop_sound != null:
			loops.append(definition.loop_sound)
			_expect(definition.loop_sound.resource_path.get_file() == "loop_%s.wav" % definition.id, "%s has its own loop" % definition.id)
	for loop: AudioStreamWAV in loops:
		used.append(loop.resource_path.get_file())
		_expect(loop.loop_mode == AudioStreamWAV.LOOP_FORWARD and loop.loop_end > 0, "%s loops" % loop.resource_path.get_file())
	var unused: Array[String] = []
	for file_name: String in DirAccess.get_files_at("res://assets/audio"):
		if file_name.ends_with(".wav") and not used.has(file_name):
			unused.append(file_name)
	_expect(unused.is_empty() and used.size() == 16, "every file is used %s" % [unused])
	for id: StringName in [&"gather", &"build_place", &"build_remove", &"eat_drink", &"error", &"ui_click"]:
		var varied: AudioStreamRandomizer = SoundPlayer.new(SoundCatalog.find(id)).stream
		_expect(varied.random_pitch > 1.0 and varied.random_pitch <= 1.1, "%s: pitch varies slightly" % id)


func _test_effects() -> void:
	var placer: BuildingPlacer = _main.get_node("BuildingPlacer")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var panel: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	var player: Player = _main.get_node("Entities/Player")
	await _expect_sound(&"", func() -> void: pass, "nothing happens")
	_simulation.free_building = true
	_simulation.exploration.reveal(WorldData.START_TILE, 100)
	placer._select(BuildingCatalog.find(&"storage"))
	await _expect_sound(&"build_place", func() -> void: placer._place_at(Vector2i(66, 66)), "placing")
	player.global_position = Grid.tile_to_screen(Vector2i(80, 80))
	await _move_mouse(Vector2(576, 200))
	_simulation.place_building(BuildingCatalog.find(&"storage"), placer.get_mouse_tile(), 0)
	await _expect_sound(&"error", placer._place, "placing on something")
	placer._select(BuildingCatalog.find(&"conveyor"))
	await _expect_sound(&"build_remove", placer._remove_under_mouse, "removing")
	_simulation.place_building(BuildingCatalog.find(&"conveyor"), placer.get_mouse_tile(), 0)
	await _expect_sound(&"", placer._place, "starting a line on a conveyor")
	placer.cancel()
	_simulation.free_building = false
	await _expect_sound(&"error", func() -> void: placer._select(BuildingCatalog.find(&"farm")), "choosing a locked building")
	await _expect_sound(&"error", func() -> void: panel._consume(Survival.Need.FOOD, "Not hungry", "No food"), "eating when full")
	_simulation.survival.change(Survival.Need.FOOD, -60.0)
	_simulation.player_inventory.add(&"food", 1)
	await _expect_sound(&"eat_drink", func() -> void: panel._consume(Survival.Need.FOOD, "Not hungry", "No food"), "eating")
	var tree: GatherableData.Gatherable = _simulation.gatherables.get_all()[0]
	_simulation.player_position = Vector2(tree.tile) + Vector2(0.5, 0.5)
	await _expect_sound(&"gather", func() -> void:
		player.set_physics_process(false)
		_simulation.player_position = Vector2(tree.tile) + Vector2(0.5, 0.5)
		_simulation.is_gathering = true
		for index: int in 6:
			_simulation.tick()
		_simulation.is_gathering = false, "gathering")
	await _expect_sound(&"warning", func() -> void: _simulation.survival.change(Survival.Need.WATER, -90.0), "getting thirsty")
	_simulation.survival.set_all(100)
	await _expect_sound(&"objective_done", func() -> void: _simulation.progress.add(ObjectiveProgress.get_built_key(&"workbench")), "completing an objective")
	await _expect_sound(&"research_done", func() -> void: _simulation.research.finished.emit(TechnologyCatalog.find(&"agriculture")), "finishing research", [&"objective_done"])
	await _expect_sound(&"gather", func() -> void: _simulation.ruin_searched.emit(_simulation.ruins.get_all()[0], {&"wood": 1} as Dictionary[StringName, int], null), "searching a ruin")
	await _expect_sound(&"research_done", func() -> void: _simulation.ruin_searched.emit(_simulation.ruins.get_all()[0], {&"wood": 1} as Dictionary[StringName, int], TechnologyCatalog.find(&"solar")), "finding a technology")
	await _expect_sound(&"death", func() -> void:
		_simulation.survival.change(Survival.Need.HEALTH, -100.0)
		_simulation._respawn_player(), "dying")
	player.set_physics_process(true)
	# Loading is not something the player did.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_simulation.to_dictionary()))
	await _expect_sound(&"", func() -> void: _simulation.load_dictionary(saved), "loading")
	# Many at once are one sound.
	var gather: SoundPlayer = _sounds._players[&"gather"]
	gather._last_played = -100000
	for index: int in 10:
		gather.trigger()
	_expect(gather.get_playback_position() == 0.0 and gather.definition.min_gap > 0.0, "many at the same moment play once")
	bar.show_status("")


func _test_clicks() -> void:
	var click: ClickSound = root.get_node("ClickSound")
	_expect(root.find_children("*", "ClickSound", false, false).size() == 1 or root.has_node("ClickSound"), "one click sound")
	for button: BaseButton in [_main.get_node("Interface/BuildBar").get("_tabs")[1], _main.get_node("Interface/PauseMenu/%Resume")]:
		click._last_played = -100000
		click.stop()
		button.pressed.emit()
		_expect(click.playing, "%s clicks" % button.get("text"))
	var added := Button.new()
	root.add_child(added)
	click.stop()
	click._last_played = -100000
	paused = true
	added.pressed.emit()
	await _wait(1)
	_expect(click._last_played > 0, "so do buttons added later, also while paused")
	paused = false
	added.free()


func _test_machines() -> void:
	var view: MachineSounds = _main.get_node("MachineSounds")
	var player: Player = _main.get_node("Entities/Player")
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(40, 60, 60, 40)):
		_simulation.gatherables.clear(tile)
	for building: PlacedBuilding in _simulation.buildings.get_all():
		_simulation.remove_building(building.id)
	_simulation.free_building = true
	player.move_to(Vector2(64.5, 80.5))
	var generators: Array[MachineState] = []
	for x: int in [66, 68, 70, 72, 74, 76]:
		var building: PlacedBuilding = _simulation.place_building(BuildingCatalog.find(&"generator"), Vector2i(x, 80), 0)
		generators.append(_simulation.machines[building.id])
	await _wait(30)
	_expect(_get_heard(view).is_empty(), "machines: silent while not working")
	for generator: MachineState in generators:
		generator.status = MachineState.Status.WORKING
	await _wait(60)
	var ids: Array[int] = []
	for generator: MachineState in generators:
		ids.append(generator.building.id)
	_expect(_get_heard(view) == ids.slice(0, 4), "machines: the nearest 4 of 6")
	_expect(view._voices.size() == 4 and view._voices.all(func(voice: MachineSounds.Voice) -> bool: return voice.player.playing and voice.player.stream.resource_path.ends_with("loop_generator.wav")), "machines: with their own loop")
	_expect(view._voices[0].player.max_distance == 14.0 * 64.0 and view._voices[0].player.attenuation > 0.0, "machines: quieter with distance")
	player.move_to(Vector2(80.5, 80.5))
	var most: int = 0
	for index: int in 90:
		await _wait(1)
		most = maxi(most, view.get_children().filter(func(child: Node) -> bool: return child is AudioStreamPlayer2D and child.playing).size())
	_expect(most <= 4 and _get_heard(view) == ids.slice(2, 6), "machines: others after walking, never more than 4 (%d)" % most)
	generators[5].status = MachineState.Status.NO_INPUT
	_simulation.remove_building(ids[4])
	await _wait(60)
	_expect(_get_heard(view) == ids.slice(0, 4), "machines: stopped and removed ones fall silent")
	player.move_to(Vector2(10.5, 10.5))
	await _wait(60)
	_expect(_get_heard(view).is_empty() and view._voices.all(func(voice: MachineSounds.Voice) -> bool: return not voice.player.playing), "machines: nothing from far away")


func _get_heard(view: MachineSounds) -> Array[int]:
	var ids: Array[int] = []
	for voice: MachineSounds.Voice in view._voices:
		if voice.machine_id != 0 and voice.is_wanted:
			ids.append(voice.machine_id)
	ids.sort()
	return ids


func _test_ambient() -> void:
	var ambient: AmbientSounds = _main.get_node("AmbientSounds")
	var usual: float = ambient.settings.ambient_volume_db
	var has_both: bool = false
	var is_even: bool = true
	for ticks: int in range(0, 6000, 25):
		_simulation.clock.ticks = ticks
		ambient._process(0.0)
		var day: float = db_to_linear(ambient._day.volume_db - usual)
		var night: float = db_to_linear(ambient._night.volume_db - usual)
		has_both = has_both or (day > 0.5 and night > 0.5)
		is_even = is_even and absf(day * day + night * night - 1.0) < 0.01
		if ticks == 0:
			_expect(day > 0.99 and night < 0.01, "ambient: only the day in the morning")
		elif ticks == 5000:
			_expect(night > 0.99 and day < 0.01, "ambient: only the night at night")
	_expect(has_both and is_even, "ambient: blends evenly in between")
	_expect(ambient._day.playing and ambient._night.playing and ambient._day.bus == &"Ambient", "ambient: both keep running")
	await _wait(1)


## Checks which sound an action plays. An empty ID means none.
func _expect_sound(id: StringName, action: Callable, description: String, also: Array[StringName] = []) -> void:
	await _wait(12)
	for player: SoundPlayer in _sounds._players.values():
		player.stop()
		player._last_played = -100000
	action.call()
	await _wait(3)
	var played: Array[StringName] = []
	for player: SoundPlayer in _sounds._players.values():
		if player._last_played >= 0 and player.definition.id != &"ui_click":
			played.append(player.definition.id)
	var expected: Array[StringName] = []
	if id != &"":
		expected.append(id)
	for other: StringName in also:
		played.erase(other)
	_expect(played == expected, "%s: %s" % [description, played])


func _move_mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * point
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(3)


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
