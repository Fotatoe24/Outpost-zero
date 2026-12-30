extends PlayerBot
## Checks the visual effects: smoke, glow, floating texts, the pop and the screen
## shake, and that the simulation is exactly the same without any of them.

const FOLDER := "user://test_effects"
## Game ticks of each run that is compared.
const RUN_TICKS := 3000
const SMELTER := Vector2i(61, 59)
const GENERATOR := Vector2i(63, 62)

var _smoke: SmokeView
var _glow: GlowView
var _texts: FloatingTextView
var _camera: Camera2D


func _initialize() -> void:
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	GameSettings.path = FOLDER.path_join("settings.cfg")
	GameSettings.load_and_apply()
	_test_data()
	var with_effects: String = await _play(true)
	var without_effects: String = await _play(false)
	_expect(with_effects.length() > 5000 and with_effects == without_effects, "the same game with and without effects")
	await _start()
	await _test_smoke()
	await _test_glow()
	await _test_texts()
	await _test_placing()
	DirAccess.remove_absolute(GameSettings.path)
	DirAccess.remove_absolute(FOLDER)
	print("%d failures" % _failures)
	quit(_failures)


func _test_data() -> void:
	for definition: BuildingDefinition in BuildingCatalog.get_all():
		var looks: Array[Array] = [[definition.sprites, definition.frame_count, definition.smoke_points]]
		for upgrade: UpgradeDefinition in definition.upgrades:
			if not upgrade.sprites.is_empty():
				looks.append([upgrade.sprites, definition.frame_count, upgrade.smoke_points])
				_expect(definition.smoke_points.is_empty() == upgrade.smoke_points.is_empty(), "%s: upgraded chimneys, too" % definition.id)
		for look: Array in looks:
			var image: Image = (look[0][0] as Texture2D).get_image()
			for point: Vector2 in look[2]:
				var is_on_chimney: bool = image.get_pixelv(Vector2i(point)).a > 0.0
				# Nothing but sky above the rim, which is up to 14 pixels high.
				var above := Vector2i(point) - Vector2i(0, 14)
				_expect(is_on_chimney and (above.y < 0 or image.get_pixelv(above).a == 0.0), "%s: smoke at %s comes from the top of a chimney" % [definition.id, point])


func _start() -> void:
	if _main != null:
		_main.queue_free()
		await _wait(2)
	await _start_game()
	_smoke = _main.get_node("SmokeView")
	_glow = _main.get_node("GlowView")
	_texts = _main.get_node("FloatingTexts")
	_camera = _player.get_node("Camera2D")
	_simulation.exploration.reveal(WorldData.START_TILE, 200)
	_simulation.free_building = true


func _place(id: StringName, tile: Vector2i, rotation: int = 0) -> PlacedBuilding:
	return _simulation.place_building(BuildingCatalog.find(id), tile, rotation)


func _build_factory() -> void:
	_place(&"generator", GENERATOR)
	_place(&"smelter", SMELTER)
	_place(&"drill", Vector2i(58, 61))
	for step: Array in [[Vector2i(60, 61), 0], [Vector2i(61, 61), 3], [Vector2i(63, 60), 0]]:
		_place(&"conveyor", step[0], step[1])
	_place(&"storage", Vector2i(64, 60))
	_machine(GENERATOR).input.add(&"coal", 20)


## The whole state after some production, building, gathering and a night's glow.
func _play(has_effects: bool) -> String:
	await _start()
	GameSettings.set_screen_shake(has_effects)
	if not has_effects:
		for view: Node in [_smoke, _glow, _texts]:
			view.free()
	_build_factory()
	var placer: BuildingPlacer = _main.get_node("BuildingPlacer")
	var runner: SimulationRunner = _main.get_node("SimulationRunner")
	runner.speed = SimulationRunner.FAST_SPEED
	var end: int = _simulation.clock.ticks + RUN_TICKS
	placer.placed.emit(_place(&"warehouse", Vector2i(68, 60)))
	_set_key(KEY_E, true)
	while _simulation.clock.ticks < end:
		if _simulation.clock.ticks > end - RUN_TICKS / 2 and not _simulation.clock.is_night():
			_simulation.clock.ticks += _simulation.clock.get_ticks_until_night()
			end = _simulation.clock.ticks + RUN_TICKS / 2
		await _wait(1)
	_set_key(KEY_E, false)
	_expect(_machine(Vector2i(64, 60)).input.get_total() > 5, "%d ingots made" % _machine(Vector2i(64, 60)).input.get_total())
	var state: Dictionary = _simulation.to_dictionary()
	runner.speed = SimulationRunner.NORMAL_SPEED
	return JSON.stringify(state)


func _test_smoke() -> void:
	_build_factory()
	var smelter: PlacedBuilding = _simulation.buildings.get_at(SMELTER)
	await _wait(30)
	_expect(_smoke.get_puff_count(smelter.id) == 0, "smoke: none before it works")
	_machine(SMELTER).input.add(&"iron_ore", 10)
	await _wait(180)
	_expect(_smoke.get_puff_count(smelter.id) >= 3, "smoke: from a working smelter")
	_expect(_smoke.get_puff_count(_simulation.buildings.get_at(GENERATOR).id) >= 3, "smoke: from its generator")
	_machine(SMELTER).is_on = false
	await _wait(30)
	_expect(_smoke.get_puff_count(smelter.id) > 0, "smoke: the last puffs still rise")
	await _wait(180)
	_expect(_smoke.get_puff_count(smelter.id) == 0, "smoke: gone after it stopped")
	_machine(SMELTER).is_on = true
	await _wait(60)
	_simulation.remove_building(smelter.id)
	await _wait(5)
	_expect(_smoke.get_puff_count(smelter.id) == 0, "smoke: gone with the building")


func _test_glow() -> void:
	_place(&"assembler", Vector2i(61, 57))
	var assembler: MachineState = _machine(Vector2i(61, 57))
	assembler.input.add(&"copper_ingot", 10)
	await _wait(30)
	_expect(assembler.status == MachineState.Status.WORKING and _glow.get_glowing().is_empty() and not _glow.visible, "glow: none by day")
	_simulation.clock.ticks += _simulation.clock.get_ticks_until_night() + 600
	await _wait(10)
	_expect(_glow.visible and _glow.get_glowing().has(assembler), "glow: a working machine at night")
	assembler.is_on = false
	await _wait(10)
	_expect(not _glow.get_glowing().has(assembler), "glow: not when it is off")


func _test_texts() -> void:
	var shown: Array[String] = []
	_simulation.item_gathered.connect(func(_id: StringName) -> void: shown.append_array(_texts.get_contents()))
	await _gather(&"wood", _simulation.player_inventory.get_count(&"wood") + 1)
	_expect("+1 wood" in shown or "+1 wood" in _texts.get_contents(), "text: +1 wood")
	await _wait(90)
	_expect(_texts.get_contents().is_empty(), "text: fades out")


func _test_placing() -> void:
	await _walk_to(Vector2i(64, 63))
	var manager: BuildingManager = _main.get_node("BuildingManager")
	_expect((await _place_and_watch(&"storage", Vector2i(66, 63))) == 0.0, "shake: not for small buildings")
	var small: PlacedBuilding = _simulation.buildings.get_at(Vector2i(66, 63))
	_expect(manager._views[small.id]._sprite.scale == Vector2.ONE, "pop: ends at the normal size")
	GameSettings.set_screen_shake(true)
	var most: float = await _place_and_watch(&"warehouse", Vector2i(66, 65))
	_expect(most > 1.0 and most <= _simulation.player_settings.screen_shake_pixels, "shake: for 2x2 buildings, %.1f pixels" % most)
	_expect(_camera.offset == Vector2.ZERO, "shake: the camera comes to rest")
	GameSettings.set_screen_shake(false)
	_expect((await _place_and_watch(&"warehouse", Vector2i(61, 65))) == 0.0, "shake: none if turned off")
	GameSettings.load_and_apply()
	_expect(not GameSettings.has_screen_shake(), "shake: the setting is kept")


## Places a building with the mouse. Returns how far the camera was shaken.
func _place_and_watch(id: StringName, tile: Vector2i) -> float:
	await _choose(BuildingCatalog.find(id))
	await _move_mouse(root.get_canvas_transform() * Grid.tile_to_screen(tile))
	_set_mouse_button(true)
	var most: float = 0.0
	var smallest: float = 1.0
	for index: int in 40:
		await _wait(1)
		most = maxf(most, _camera.offset.length())
		var building: PlacedBuilding = _simulation.buildings.get_at(tile)
		if building != null:
			var view: Building = (_main.get_node("BuildingManager") as BuildingManager)._views[building.id]
			smallest = minf(smallest, view._sprite.scale.x)
	_set_mouse_button(false)
	await _cancel()
	_expect(smallest < 0.95, "%s pops, from %.2f of its size" % [id, smallest])
	return most
