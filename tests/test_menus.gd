extends SceneTree
## Checks save slots, the import of the old save, playtime and position in saves,
## autosaves, settings, and both menus with simulated keys and mouse. Uses its
## own folder, never the player's saves.

const FOLDER := "user://test_menus"
const OLD_SAVE := "res://tests/data/save_v9.json"

var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	SaveSlots.folder = FOLDER
	GameSettings.path = FOLDER.path_join("settings.cfg")
	DirAccess.make_dir_absolute(FOLDER)
	_clear()
	_test_import()
	_test_summaries()
	_test_session_in_saves()
	_test_settings()
	(load("res://scenes/ui/theme.tres") as Theme).default_font_size = 9
	root.size = Vector2i(1152, 648)
	await _test_main_menu()
	await _test_pause_menu()
	await _test_autosave()
	await _test_direct_start()
	_clear()
	DirAccess.remove_absolute(FOLDER)
	print("%d failures" % _failures)
	quit(_failures)


func _test_import() -> void:
	var old_path: String = FOLDER.path_join("buildings.json")
	SaveSlots.import_old_save()
	_expect(not SaveSlots.is_used(1), "import: nothing without an old save")
	DirAccess.copy_absolute(OLD_SAVE, old_path)
	SaveSlots.import_old_save()
	var original: String = FileAccess.get_file_as_string(OLD_SAVE)
	_expect(FileAccess.get_file_as_string(SaveSlots.get_file_path(1)) == original, "import: old save is now in slot 1")
	_expect(not FileAccess.file_exists(old_path) and FileAccess.get_file_as_string(FOLDER.path_join("buildings_imported.json")) == original, "import: only once, with a copy left")
	var simulation := _create()
	_expect(SaveManager.load_game(simulation, SaveSlots.get_file_path(1)) == OK and simulation.buildings.get_all().size() > 0, "import: and it loads")
	SaveManager.save_game(_create(), SaveSlots.get_file_path(1))
	var used: String = FileAccess.get_file_as_string(SaveSlots.get_file_path(1))
	DirAccess.copy_absolute(OLD_SAVE, old_path)
	SaveSlots.import_old_save()
	_expect(FileAccess.get_file_as_string(SaveSlots.get_file_path(1)) == used and FileAccess.file_exists(old_path), "import: never over a used slot")
	_clear()
	_write(old_path, "broken")
	SaveSlots.import_old_save()
	_expect(not SaveSlots.is_used(1) and FileAccess.file_exists(old_path), "import: leaves a broken one alone")
	_clear()


func _test_summaries() -> void:
	_expect(SaveSlots.get_all() == [0, 1, 2, 3] and SaveSlots.get_newest() == -1 and SaveSlots.get_summary(1) == null, "3 slots and the autosave, all empty")
	var simulation := _create()
	for expected: Array in [[0, 0.0, "Day 1, 0 min"], [5999, 3599.9, "Day 1, 59 min"], [6000, 3600.0, "Day 2, 1 h 0 min"], [20000, 90000.0, "Day 4, 25 h 0 min"]]:
		simulation.clock.ticks = expected[0]
		simulation.playtime = expected[1]
		SaveManager.save_game(simulation, SaveSlots.get_file_path(2))
		_expect(SaveSlots.get_summary(2).get_text() == expected[2], "shows %s" % SaveSlots.get_summary(2).get_text())
	_write(SaveSlots.get_file_path(3), "{\"version\": 99}")
	_expect(SaveSlots.get_summary(3).get_text() == "Can't be read" and SaveSlots.get_newest() == 2, "unreadable ones are shown, but never continued")
	for version: int in range(4, 11):
		var summary: SaveSlots.Summary = SaveManager.read_summary("res://tests/data/save_v%d.json" % version)
		_expect(summary.is_readable, "version %d: %s" % [version, summary.get_text()])
	_clear()


func _test_session_in_saves() -> void:
	var simulation := _create()
	simulation.playtime = 125.7
	simulation.player_position = Vector2(70.3, 61.87)
	var path: String = SaveSlots.get_file_path(1)
	SaveManager.save_game(simulation, path)
	var loaded := _create()
	_expect(SaveManager.load_game(loaded, path) == OK and loaded.playtime == 125.0 and loaded.player_position == simulation.player_position, "playtime and position are saved exactly")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var before: String = JSON.stringify(loaded.to_dictionary())
	for damage: Array in [["playtime", -1.0], ["playtime", "long"], ["player_position", [1.0]], ["player_position", ["a", 2.0]], ["player_position", [500.0, 2.0]]]:
		var contents: Dictionary = saved.duplicate(true)
		contents[damage[0]] = damage[1]
		_write(path, JSON.stringify(contents))
		_expect(SaveManager.load_game(loaded, path) == ERR_FILE_CORRUPT and JSON.stringify(loaded.to_dictionary()) == before, "rejects %s %s" % damage)
	loaded = _create()
	loaded.player_position = Vector2(20.5, 20.5)
	_expect(SaveManager.load_game(loaded, OLD_SAVE) == OK and loaded.player_position == Vector2(20.5, 20.5), "older saves leave the player where they are")
	_expect(loaded.playtime == floorf(loaded.clock.ticks / 10.0) and loaded.playtime > 0.0, "and estimate the playtime")
	_clear()


func _test_settings() -> void:
	GameSettings.load_and_apply()
	var usual: Dictionary[StringName, float] = (load("res://data/audio.tres") as AudioSettings).default_volumes
	_expect(GameSettings.BUS_NAMES.keys().all(func(bus: StringName) -> bool: return GameSettings.get_volume(bus) == usual[bus]), "settings: volumes from the data at first")
	GameSettings.set_volume(&"Effects", 0.5)
	GameSettings.set_volume(&"Ambient", 0.0)
	var effects: int = AudioServer.get_bus_index(&"Effects")
	var ambient: int = AudioServer.get_bus_index(&"Ambient")
	_expect(absf(AudioServer.get_bus_volume_db(effects) - linear_to_db(0.5)) < 0.01 and AudioServer.is_bus_mute(ambient), "settings: change the buses, 0 is silent")
	AudioServer.set_bus_volume_db(effects, 0.0)
	AudioServer.set_bus_mute(ambient, false)
	GameSettings.load_and_apply()
	_expect(GameSettings.get_volume(&"Effects") == 0.5 and AudioServer.is_bus_mute(ambient), "settings: kept for the next start")
	GameSettings.set_fullscreen(true)
	GameSettings.load_and_apply()
	_expect(GameSettings.is_fullscreen(), "settings: so is fullscreen")
	GameSettings.set_fullscreen(false)
	GameSettings.set_story(false)
	GameSettings.load_and_apply()
	_expect(not GameSettings.has_story(), "settings: so is the story")
	_write(GameSettings.path, "[volumes]\nMaster=\"loud\"\nEffects=7.0\n[display]\nfullscreen=3")
	GameSettings.load_and_apply()
	_expect(GameSettings.get_volume(&"Master") == usual[&"Master"] and GameSettings.get_volume(&"Effects") == 1.0 and not GameSettings.is_fullscreen(), "settings: nonsense in the file does no harm")
	_clear()
	GameSettings.load_and_apply()


func _test_main_menu() -> void:
	var menu: MainMenu = await _open_main_menu()
	_expect((menu.get_node("%Version") as Label).text == "Version %s" % ProjectSettings.get_setting("application/config/version"), "the menu shows the version")
	await _click(menu.get_node("%Credits"))
	var credits: CreditsPanel = menu.get_node("%CreditsPanel")
	var text: String = (credits.get_node("%Text") as RichTextLabel).get_parsed_text()
	_expect(credits.visible and text.contains(Engine.get_license_text().strip_edges().left(200)), "Credits have the license of Godot")
	_expect(text.contains("Pixelify Sans Project Authors") and text.contains("The Barlow Project Authors"), "and those of both fonts")
	credits.hide()
	_expect(menu._continue.disabled and menu._load.disabled, "main menu: nothing to continue or load at first")
	await _click(menu.get_node("%Settings"))
	_expect(menu._settings.visible, "main menu: opens the settings")
	_expect(not menu._settings._enemies.visible and not menu._settings._gear.visible, "main menu: enemies and gear are up to each game")
	menu._settings._sliders[&"Master"].value = 35.0
	_expect(GameSettings.get_volume(&"Master") == 0.35, "main menu: sliders set the volume")
	await _press(KEY_ESCAPE)
	_expect(not menu._settings.visible, "main menu: Esc closes them")
	await _click(menu.get_node("%NewGame"))
	var panel: NewGamePanel = menu._new_game
	var first: String = panel._seed.text
	_expect(panel.visible and first.is_valid_int(), "New Game shows a seed: %s" % first)
	await _click(panel.get_node("%Random"))
	_expect(panel._seed.text != first and panel._seed.text.is_valid_int(), "Random picks another one")
	_expect(panel._weather.text == "Weather: On", "weather is on at first")
	await _press(KEY_ESCAPE)
	_expect(not panel.visible and current_scene == menu, "Esc closes it")
	await _click(menu.get_node("%NewGame"))
	await _click(panel._seed)
	panel._seed.select_all()
	await _type("-4a")
	_expect(panel._seed.text == "4" and panel._seed.caret_column == 1, "only digits can be typed: %s" % panel._seed.text)
	await _press(KEY_BACKSPACE)
	_expect(panel._seed.text.is_empty() and panel._start.disabled, "without a seed it can't start")
	await _press(KEY_ENTER)
	_expect(panel.visible and current_scene == menu, "also not with Enter")
	await _click(panel._seed)
	await _type("4711")
	await _click(panel._weather)
	_expect(panel._weather.text == "Weather: Off", "and can be turned off")
	await _click(panel._weather)
	_expect(panel._workers.text == "Workers: On", "workers are on at first")
	await _click(panel._workers)
	_expect(panel._workers.text == "Workers: Off", "and can be turned off")
	_expect(panel._enemies._buttons[&"normal"].button_pressed and panel._enemies._buttons.keys() == [&"peaceful", &"normal", &"hard"], "enemies are Normal at first")
	await _click(panel._enemies._buttons[&"hard"])
	_expect(panel._enemies._buttons[&"hard"].button_pressed and not panel._enemies._buttons[&"normal"].button_pressed, "and can be Hard")
	_expect(panel._gear.has_weight and panel._gear.has_wear, "weight and wear are on at first")
	await _click(panel._gear._wear)
	_expect(panel._gear._wear.text == "Gear wear: Off" and panel._gear._weight.text == "Weight: On", "and can be turned off")
	await _save_picture("new_game")
	await _click(panel._start)
	var game: Node = current_scene
	var opening: OpeningScreen = game.get_node("OpeningScreen")
	_expect(opening.visible and paused and opening._text.text == opening._settings.opening[0], "a new game starts with the opening")
	await _press(KEY_SPACE)
	_expect(not paused, "any key skips it")
	await _wait(70)
	_expect(not opening.visible, "and the game appears")
	_expect(not _get_simulation().workers.is_on and _get_simulation().weather.is_on, "with weather, but without workers")
	_expect(game.name == "Main" and _get_simulation().buildings.get_all().is_empty(), "starts at once without an autosave")
	var world: WorldData = _get_simulation().world_data
	_expect(world.is_generated() and world.world_seed == 4711 and world.size == Vector2i(512, 512), "in the world of the typed seed")
	_expect((game.get_node("Entities/Player") as Player).global_position.distance_to(Grid.grid_to_screen(Vector2(256.5, 256.5))) < 2.0, "with the player at its start")
	_expect((game.get_node("Autosaver") as Autosaver).is_enabled, "with autosaves")
	_expect(_get_simulation().weather.is_on, "and with weather")
	_expect(_get_simulation().combat.difficulty.id == &"hard" and _get_simulation().combat.attacks.size() == 1, "and Hard enemies")
	_expect(_get_simulation().gear.has_weight and not _get_simulation().gear.has_wear, "with weight, but without wear")
	var simulation: Simulation = _get_simulation()
	simulation.clock.ticks = 7000
	simulation.free_building = true
	simulation.place_building(BuildingCatalog.find(&"storage"), Vector2i(258, 258), 0)
	var player: Player = game.get_node("Entities/Player")
	player.global_position = Grid.grid_to_screen(Vector2(262.5, 260.5))
	await _wait(3)

	# To the main menu, which autosaves, and back.
	await _press(KEY_ESCAPE)
	await _click(game.get_node("Interface/PauseMenu/%Settings"))
	var settings: SettingsPanel = game.get_node("Interface/PauseMenu/%SettingsPanel")
	_expect(settings._enemies.is_visible_in_tree() and settings._enemies._buttons[&"hard"].button_pressed, "the settings of a game show its enemies")
	await _save_picture("settings")
	await _click(settings._enemies._buttons[&"peaceful"])
	_expect(_get_simulation().combat.difficulty.id == &"peaceful" and _get_simulation().combat.attacks.is_empty(), "and can switch them off")
	await _click(settings._gear._weight)
	await _click(settings._gear._wear)
	_expect(not _get_simulation().gear.has_weight and _get_simulation().gear.has_wear, "and switch weight and wear")
	await _press(KEY_ESCAPE)
	await _click(game.get_node("Interface/PauseMenu/%MainMenu"))
	menu = current_scene
	_expect(not paused and SaveSlots.is_used(0) and menu._continue_text.text == "Autosave: Day 2, 0 min", "leaving autosaves: %s" % menu._continue_text.text)
	await _click(menu._continue)
	_expect(not (current_scene.get_node("OpeningScreen") as OpeningScreen).visible and not paused, "Continue: no opening")
	simulation = _get_simulation()
	player = current_scene.get_node("Entities/Player")
	_expect(simulation.weather.is_on, "Continue: still with weather")
	_expect(simulation.combat.difficulty.id == &"peaceful", "Continue: still Peaceful")
	_expect(not simulation.gear.has_weight and simulation.gear.has_wear, "Continue: still with wear, but no weight")
	_expect(simulation.buildings.get_all().size() == 1 and player.global_position.distance_to(Grid.grid_to_screen(Vector2(262.5, 260.5))) < 2.0, "Continue: same place, same buildings")
	_expect((current_scene.get_node("BuildingManager") as BuildingManager)._views.size() == 1, "Continue: buildings are shown")
	_expect((current_scene.get_node("BuildingManager") as BuildingManager)._views.values()[0]._sprite.texture != null, "with their sprites")

	menu = await _open_main_menu()
	await _click(menu.get_node("%NewGame"))
	await _click(menu._new_game._start)
	_expect(menu._confirm.visible and current_scene == menu, "New Game asks before replacing the autosave")
	await _click(menu._confirm.get_node("%No"))
	_expect(not menu._confirm.visible and current_scene == menu, "and can be cancelled")
	_write(SaveSlots.get_file_path(3), JSON.stringify({"version": 12, "clock": 0, "playtime": 0}))
	menu = await _open_main_menu()
	await _click(menu._load)
	_expect(menu._slots._buttons[1].disabled and not menu._slots._buttons[0].disabled, "Load: empty slots can't be chosen")
	await _click(menu._slots._buttons[3])
	_expect(current_scene == menu and menu._message.text.begins_with("Load failed"), "a damaged save says so: %s" % menu._message.text)
	await _click(menu._load)
	await _click(menu._slots._buttons[0])
	_expect(current_scene.name == "Main" and _get_simulation().buildings.get_all().size() == 1, "Load: starts from the chosen save")
	var loaded: Node = current_scene
	DirAccess.rename_absolute(SaveSlots.get_file_path(0), SaveSlots.get_file_path(0) + ".kept")
	menu = await _open_main_menu()
	await _click(menu.get_node("%NewGame"))
	GameSettings.set_story(false)
	await _click(menu._new_game._weather)
	await _click(menu._new_game._start)
	_expect(not (current_scene.get_node("OpeningScreen") as OpeningScreen).visible and not paused, "without the story there is no opening")
	GameSettings.set_story(true)
	_expect(current_scene != loaded and current_scene.name == "Main" and not _get_simulation().weather.is_on, "New Game without weather")
	DirAccess.rename_absolute(SaveSlots.get_file_path(0) + ".kept", SaveSlots.get_file_path(0))
	menu = await _open_main_menu()
	await _click(menu._load)
	await _click(menu._slots._buttons[0])


func _test_pause_menu() -> void:
	DirAccess.remove_absolute(SaveSlots.get_file_path(3))
	var game: Node = current_scene
	var menu: PauseMenu = game.get_node("Interface/PauseMenu")
	var simulation: Simulation = _get_simulation()
	var overview: Control = game.get_node("Interface/FactoryOverview")
	await _press(KEY_TAB)
	await _press(KEY_ESCAPE)
	_expect(not overview.visible and not menu.visible, "Esc first closes what is open")
	menu.placer._select(BuildingCatalog.find(&"storage"))
	await _press(KEY_ESCAPE)
	_expect(not menu.placer.is_active() and not menu.visible, "or leaves build mode")
	await _press(KEY_ESCAPE)
	_expect(menu.visible and paused, "then it pauses")
	var before: int = simulation.clock.ticks
	var playtime: float = simulation.playtime
	await _press(KEY_Y)
	await _wait(30)
	_expect(simulation.clock.ticks == before and simulation.playtime == playtime and not (game.get_node("Interface/ResearchScreen") as Control).visible, "time stands still, other keys do nothing")
	await _press(KEY_ESCAPE)
	await _wait(30)
	_expect(not menu.visible and not paused and simulation.clock.ticks > before and simulation.playtime > playtime + 0.4, "Esc resumes")

	await _press(KEY_ESCAPE)
	await _click(menu.get_node("%Save"))
	_expect(not menu._slots._buttons[0].visible, "Save: the autosave can't be chosen")
	await _click(menu._slots._buttons[2])
	_expect(SaveSlots.is_used(2) and menu._slots._message.text == "Saved to slot 2", "Save: into an empty slot at once")
	var saved: String = FileAccess.get_file_as_string(SaveSlots.get_file_path(2))
	simulation.player_inventory.add(&"wood", 7)
	await _click(menu._slots._buttons[2])
	_expect(menu._confirm.visible and FileAccess.get_file_as_string(SaveSlots.get_file_path(2)) == saved, "Save: asks before overwriting")
	await _press(KEY_ESCAPE)
	_expect(not menu._confirm.visible and menu._slots.visible and FileAccess.get_file_as_string(SaveSlots.get_file_path(2)) == saved, "Esc says no")
	await _click(menu._slots._buttons[2])
	await _click(menu._confirm.get_node("%Yes"))
	_expect(FileAccess.get_file_as_string(SaveSlots.get_file_path(2)) != saved, "yes overwrites")
	await _press(KEY_ESCAPE)
	_expect(menu.visible and not menu._slots.visible, "Esc goes back one step at a time")
	await _press(KEY_ESCAPE)

	simulation.player_inventory.add(&"wood", 100)
	await _press(KEY_F9)
	_expect(paused and menu._slots.visible and not menu._slots.is_saving and not menu._menu.visible, "F9 opens the list to load")
	await _click(menu._slots._buttons[2])
	await _click(menu._confirm.get_node("%Yes"))
	_expect(not paused and not menu.visible and simulation.player_inventory.get_count(&"wood") == 7, "and loads after asking")
	await _press(KEY_F6)
	_expect(paused and menu._slots.is_saving, "F6 opens the list to save")
	await _press(KEY_ESCAPE)
	_expect(not paused and not menu.visible, "Esc then returns to the game")

	var runner: SimulationRunner = game.get_node("SimulationRunner")
	runner.allows_testing = false
	await _press(KEY_T)
	_expect(runner.speed == 1, "T does nothing in a release build")
	runner.allows_testing = true
	await _press(KEY_T)
	_expect(runner.speed == 10, "T works in a debug build")
	await _press(KEY_T)


func _test_autosave() -> void:
	var autosaver: Autosaver = current_scene.get_node("Autosaver")
	var path: String = SaveSlots.get_file_path(0)
	_expect(autosaver._timer.wait_time == 300.0 and not autosaver._timer.is_stopped() and not autosaver._timer.one_shot, "autosaves every 5 minutes")
	DirAccess.remove_absolute(path)
	autosaver._timer.start(0.1)
	await _wait(20)
	_expect(FileAccess.file_exists(path), "when the time has come")
	DirAccess.remove_absolute(path)
	paused = true
	await _wait(20)
	_expect(not FileAccess.file_exists(path), "but not while paused")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_expect(FileAccess.file_exists(path), "closing the window saves, even while paused")
	paused = false


## As all other tests do.
func _test_direct_start() -> void:
	DirAccess.remove_absolute(SaveSlots.get_file_path(0))
	var game: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	MainMenu.switch_scene(current_scene, game)
	await _wait(3)
	(game.get_node("Autosaver") as Autosaver)._on_timeout()
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_expect(not SaveSlots.is_used(0), "without the main menu nothing is autosaved")


func _open_main_menu() -> MainMenu:
	var menu: MainMenu = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	if current_scene != null:
		MainMenu.switch_scene(current_scene, menu)
	else:
		root.add_child(menu)
		current_scene = menu
	await _wait(3)
	return menu


func _type(text: String) -> void:
	for letter: String in text:
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		Input.parse_input_event(event)
		await _wait(2)


func _get_simulation() -> Simulation:
	return (current_scene.get_node("SimulationRunner") as SimulationRunner).simulation


func _create() -> Simulation:
	return Simulation.new(WorldData.new())


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _clear() -> void:
	for file_name: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file_name))


func _click(button: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * button.get_global_rect().get_center()
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(2)
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = is_pressed
		event.position = motion.position
		event.global_position = motion.position
		Input.parse_input_event(event)
		await _wait(2)
	await _wait(2)


func _press(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await _wait(2)


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1


## In a window, with a folder after --.
func _save_picture(picture: String) -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if not arguments.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [arguments[0], picture])
