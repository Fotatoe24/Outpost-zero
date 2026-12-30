extends SceneTree
## Checks the texts of the story against docs/STORY.md, when each is found, saves
## of every version, the journal, the opening and the setting. In a window, a
## folder after -- gets pictures.

## Of its own, because this may run twice at once.
var _save_path: String = "user://test_story_%d.json" % OS.get_process_id()
var _failures: int = 0
var _main: Node
var _simulation: Simulation
var _settings: StorySettings = load("res://data/story.tres")


func _initialize() -> void:
	_run()


func _run() -> void:
	_test_texts()
	_test_ruins()
	_test_entries()
	_test_radio()
	_test_saves()
	_test_old_saves()
	await _wait(1)
	await _test_in_game()
	await _test_opening()
	await _test_radio_in_game()
	print("%d failures" % _failures)
	quit(_failures)


## Every text must be in the document word for word, and none may be missing.
func _test_texts() -> void:
	var document: String = FileAccess.get_file_as_string("res://docs/STORY.md").replace("\r\n", "\n")
	# Places of notes are in italics there.
	var plain: String = document.replace("*", "")
	for line: String in _settings.opening:
		_expect(document.contains("> %s\n" % line), "opening: %s" % line)
	for index: int in _settings.logs.size():
		_expect_log(document, _settings.logs[index], index + 1)
	_expect_log(document, _settings.last_log, 13)
	for note: StoryText in _settings.notes:
		_expect(plain.contains(". %s\n" % note.text), "note: %s" % note.text)
	for entry: StoryText in _settings.entries:
		_expect(document.contains("| %s |\n" % entry.text) or document.contains("\"%s\"" % entry.text), "entry: %s" % entry.text)
	for line: StoryText in _settings.radio_lines:
		_expect(document.contains("| %s |\n" % line.text), "radio: %s" % line.text)
	_expect(_settings.radio_lines.size() == 12, "12 lines on the radio")
	_expect(document.contains("\"%s\"" % _settings.note_message), "the message for notes")
	_expect(_settings.opening.size() == 3 and _settings.logs.size() == 12 and _settings.entries.size() == 10, "3 lines, 12 logs and 10 entries")
	var counts: Array[int] = [0, 0, 0]
	var ids: Dictionary[StringName, bool] = {}
	for note: StoryText in _settings.notes:
		counts[note.ruin_kind] += 1
	_expect(counts == [5, 6, 4], "notes for trucks, factories and towers: %s" % [counts])
	var all: Array[StoryText] = _settings.logs + _settings.notes + _settings.entries
	for text: StoryText in all:
		ids[text.id] = true
		_expect(_settings.authors.has(text.author), "%s has an author with a heading: %s" % [text.id, text.author])
	_expect(ids.size() == all.size(), "every text has an ID of its own")


func _expect_log(document: String, log: StoryText, number: int) -> void:
	_expect(document.contains("**%d. %s** (%s)\n%s\n" % [number, log.title, log.author, log.text]), "log %d: %s" % [number, log.title])


func _test_ruins() -> void:
	# 12 ruins are enough in a new world, and 6 in a small one.
	for world: WorldData in [GeneratedWorld.create(1), WorldData.new()]:
		var per_ruin: int = 1 if world.is_generated() else 2
		var simulation := Simulation.new(world)
		var logs: Array[StoryText] = []
		var notes: Array[StoryText] = []
		simulation.story.log_found.connect(func(log: StoryText) -> void: logs.append(log))
		simulation.story.note_found.connect(func(note: StoryText) -> void: notes.append(note))
		var searched: Array[int] = [0, 0, 0]
		var ruins: Array[RuinData.Ruin] = simulation.ruins.get_all().duplicate()
		ruins.reverse()
		var is_right: bool = true
		for index: int in ruins.size():
			simulation._on_ruin_searched(ruins[index])
			searched[ruins[index].definition.kind] += 1
			is_right = is_right and logs == _settings.logs.slice(0, mini((index + 1) * per_ruin, 12))
			var expected: int = mini(searched[0], 5) + mini(searched[1], 6) + mini(searched[2], 4)
			is_right = is_right and notes.size() == expected
			if notes.size() == expected and is_right and searched[ruins[index].definition.kind] <= 4:
				is_right = notes.back().ruin_kind == ruins[index].definition.kind
		_expect(is_right, "%d ruins of a world with %s: %d logs in order, %d per ruin" % [ruins.size(), world.size, logs.size(), per_ruin])
		var ids: Dictionary[StringName, bool] = {}
		for note: StoryText in notes:
			ids[note.id] = true
		_expect(ids.size() == notes.size() and logs.size() == 12, "%d notes, none twice" % notes.size())
		_expect(simulation.story.has_happened(&"found_log_9") and simulation.story.has_happened(&"found_log_12") and not simulation.story.is_found(_settings.last_log), "the survivor writes about two of the logs")


func _test_entries() -> void:
	var simulation := Simulation.new(WorldData.new())
	simulation.free_building = true
	_expect(_get_entries(simulation).is_empty(), "nothing written at first")
	simulation.clock.ticks = 4190
	for index: int in 1900:
		simulation.survival.set_all(100)
		simulation.tick()
	_expect(_get_entries(simulation) == ["Still here. The fire helped."], "after the first night: %s" % [_get_entries(simulation)])
	simulation.exploration.reveal(Vector2i(60, 64), 20)
	var generator: MachineState = _place(simulation, &"generator", Vector2i(58, 60))
	generator.input.add(&"coal", 20)
	_place(simulation, &"drill", Vector2i(56, 62))
	simulation.is_gathering = false
	for index: int in 400:
		simulation.tick()
	_expect(_get_entries(simulation).back() == "It does in a minute what took me an hour. I sat and watched it for a while.", "after the first drill made something")
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(66, 60))
	simulation._on_item_delivered(shelter, &"food")
	_expect(_get_entries(simulation).back() == "Nobody carried that. It just arrived.", "after the first delivery")
	simulation._on_item_delivered(shelter, &"food")
	_expect(_get_entries(simulation).size() == 3, "food alone is not enough")
	simulation._on_item_delivered(shelter, &"clean_water")
	_expect(_get_entries(simulation).back() == "I ate today and didn't do anything for it.", "with clean water it is")
	simulation.player_position = Vector2(105.5, 104.5)
	simulation.tick()
	_expect(_get_entries(simulation).back() == "Nothing grows here. The ground is warm.", "in the ash")
	simulation._on_research_finished(TechnologyCatalog.find(&"autonomous_industry"))
	_expect(_get_entries(simulation).back() == "I walked the whole line this morning. It didn't need me.", "after Autonomous Industry")
	_place(simulation, &"beacon", Vector2i(62, 64))
	_expect(_get_entries(simulation).back() == "If anyone is out there, they'll hear this.", "after building the Beacon")
	_expect(_get_entries(simulation).size() == 7, "each only once")


## Every event, in the order of the document.
func _test_radio() -> void:
	var simulation := Simulation.new(WorldData.new())
	simulation.free_building = true
	simulation.exploration.reveal(Vector2i(64, 64), 40)
	var spoken: Array[String] = []
	var clarities: Array[float] = []
	simulation.story.line_spoken.connect(func(text: String, clarity: float) -> void:
		spoken.append(text)
		clarities.append(clarity))
	var generators: Array[MachineState] = []
	var events: Array[Callable] = [
		func() -> void: simulation.clock.ticks = 4199,
		func() -> void:
			simulation.clock.ticks = 6100
			_place(simulation, &"drill", Vector2i(56, 62))
			generators.append(_place_near(simulation, &"generator", Vector2i(58, 60)))
			generators[0].input.add(&"coal", 50),
		func() -> void: simulation._on_item_delivered(generators[0], &"coal"),
		func() -> void: _place_near(simulation, &"research_station", Vector2i(70, 60)),
		func() -> void: simulation._on_ruin_searched(simulation.ruins.get_all()[6]),
		func() -> void: _place_near(simulation, &"warehouse", Vector2i(74, 60)),
		func() -> void:
			var smelter: MachineState = _place_near(simulation, &"smelter", Vector2i(60, 60))
			simulation.set_recipe(smelter, smelter.definition.get_recipes()[2])
			smelter.input.add(&"iron_ingot", 2)
			smelter.input.add(&"coal", 1),
		func() -> void: simulation.survival.set_all(0),
		func() -> void:
			simulation.exploration.reveal(Vector2i(64, 64), 60)
			# Too far apart to share a network, so each has to run.
			for index: int in 6:
				_place_near(simulation, &"smelter", Vector2i(30 + index * 14, 92)).input.add(&"iron_ore", 50)
				simulation.machines.values().back().input.add(&"coal", 50)
				generators.append(_place_near(simulation, &"generator", Vector2i(30 + index * 14, 89)))
				generators.back().input.add(&"coal", 50),
		func() -> void: simulation._on_research_finished(TechnologyCatalog.find(&"autonomous_industry")),
		func() -> void: simulation._on_research_finished(TechnologyCatalog.find(&"signaling")),
		func() -> void:
			_place_near(simulation, &"advanced_generator", Vector2i(60, 70)).input.add(&"coal", 50)
			_place_near(simulation, &"beacon", Vector2i(63, 70)),
	]
	for index: int in events.size():
		events[index].call()
		for tick: int in 700:
			if index != 7:
				simulation.survival.set_all(100)
			simulation.tick()
			if spoken.size() > index and index != 7:
				break
		_expect(spoken.size() == index + 1 and spoken.back() == _settings.radio_lines[index].text, "radio: %s" % [spoken.back() if not spoken.is_empty() else "nothing"])
	var is_clearer: bool = true
	for index: int in clarities.size() - 1:
		is_clearer = is_clearer and clarities[index + 1] > clarities[index]
	_expect(is_clearer and clarities.back() == 1.0, "clearer each time: %s" % [clarities])
	for tick: int in 100:
		simulation.tick()
	_expect(spoken.size() == 12, "and each only once")

	# Dying before there is steel says nothing.
	var early := Simulation.new(WorldData.new())
	early.story.line_spoken.connect(func(text: String, _clarity: float) -> void: _expect(false, "nothing should be said: %s" % text))
	early.survival.set_all(0)
	for tick: int in 700:
		early.tick()
	_expect(early.markers.get_all().size() > 0, "radio: silent after a death without steel")


func _test_radio_in_game() -> void:
	GameSettings.set_story(true)
	_main = MainMenu.create_game(WorldData.new())
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var line: StoryLine = bar._story_line
	var story: Story = _simulation.story
	await _wait(5)
	story.happen(Story.NIGHT_STARTED)
	story.happen(Story.DRILL_WORKED)
	await _wait(5)
	_expect(line.visible and line.text == "...sshh... anyone... sshh..." and line._static.playing and line._static.stream is AudioStreamWAV, "radio: the first line, with static")
	await _wait(60)
	var loud: float = line._static.volume_db
	_expect(absf(loud - linear_to_db(line._lines[0].static_share) - _settings.static_volume_db) < 0.1, "as loud as the data says: %.1f dB" % loud)
	await _save_picture("radio")
	await _wait(280)
	_expect(line.visible and line.text == "...sshh... anyone... sshh...", "still there after 5.8 s")
	await _wait(20)
	_expect(line.visible and line.text == "...sshh... output... detected...", "then the second one")
	await _wait(60)
	_expect(line._static.volume_db < loud, "with less static")
	# A need at 0 drains health.
	_simulation.survival.set_all(100)
	_simulation.survival.change(Survival.Need.WATER, -100)
	await _wait(3)
	_expect(bar.is_warning_urgent() and not line.visible, "a health warning takes its place")
	await _wait(40)
	_expect(not line._static.playing, "without static")
	await _save_picture("radio_warning")
	_simulation.survival.set_all(100)
	await _wait(5)
	_expect(not bar.is_warning_urgent() and line.visible and line.text == "...sshh... output... detected...", "then it is said again")
	await _press(KEY_J)
	await _wait(3)
	_expect(not line.visible, "it also waits behind a screen")
	await _press(KEY_J)
	await _wait(355)
	_expect(line.visible, "and gets its whole 6 seconds")
	await _wait(20)
	_expect(not line.visible and line._lines.is_empty(), "then nothing more")
	# The longest one.
	var longest: String = _settings.radio_lines[9].text
	story.line_spoken.emit(longest, 1.0)
	await _wait(5)
	var box: Rect2 = line.get_global_rect()
	_expect(line.visible and box.size.x <= StoryLine.MOST_WIDTH and box.end.y <= bar._tab_row.get_global_rect().position.y, "the longest fits: %s" % box)
	await _save_picture("radio_long")
	GameSettings.set_story(false)
	await _wait(370)
	story.happen(Story.CONVEYOR_DELIVERED)
	await _wait(5)
	_expect(not line.visible and story.has_happened(Story.CONVEYOR_DELIVERED), "without the story the radio is silent")
	GameSettings.set_story(true)
	await _wait(5)
	_expect(not line.visible, "also about what happened meanwhile")
	_main.free()
	DirAccess.remove_absolute(GameSettings.path)


func _test_saves() -> void:
	for world: WorldData in [GeneratedWorld.create(3), WorldData.new()]:
		var simulation := Simulation.new(world)
		for index: int in 5:
			simulation._on_ruin_searched(simulation.ruins.get_all()[index])
		simulation.tick()
		_expect(SaveManager.save_game(simulation, _save_path) == OK, "saves")
		var loaded := Simulation.new(world)
		loaded.story.log_found.connect(func(_log: StoryText) -> void: _expect(false, "loading announces nothing"))
		loaded.story.line_spoken.connect(func(_text: String, _clarity: float) -> void: _expect(false, "nor says anything"))
		loaded.story.recall_ruin(RuinDefinition.Kind.TOWER, 9)
		_expect(SaveManager.load_game(loaded, _save_path) == OK and _to_text(loaded) == _to_text(simulation), "loading gives the same state, instead of the one before")
		_expect(loaded.story.get_found_logs() == simulation.story.get_found_logs() and loaded.story.get_found_logs().size() == mini(5 * simulation._get_logs_per_ruin(), 12), "with the same logs")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	var damages: Dictionary[String, Callable] = {
		"no story": func(contents: Dictionary) -> void: contents.erase("story"),
		"a number": func(contents: Dictionary) -> void: contents["story"] = 3.0,
		"no logs": func(contents: Dictionary) -> void: contents["story"].erase("found"),
		"a number as a log": func(contents: Dictionary) -> void: contents["story"]["found"] = [1.0],
		"no events": func(contents: Dictionary) -> void: contents["story"]["events"] = "none",
	}
	var running := Simulation.new(WorldData.new())
	running.story.find_next_log()
	var before: String = _to_text(running)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_expect(not running.load_dictionary(contents) and _to_text(running) == before, "rejects %s and changes nothing" % damage)
	saved["story"]["found"].append("log_of_a_later_version")
	_expect(running.load_dictionary(saved), "but not a log it doesn't know")
	DirAccess.remove_absolute(_save_path)


## Version 20 was written with a finished Beacon, 3 searched ruins and a death,
## and in a new world with 4 searched ruins.
func _test_old_saves() -> void:
	for version: int in [4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20]:
		var simulation := Simulation.new(WorldData.new())
		_expect(SaveManager.load_game(simulation, "res://tests/data/save_v%d.json" % version) == OK, "version %d loads" % version)
		var searched: int = simulation.ruins.get_searched_count()
		_expect(simulation.story.get_found_logs().size() == mini(2 * searched, 12) and simulation.story.get_found_notes().size() == searched, "version %d: 2 logs and a note for each of %d searched ruins" % [version, searched])
	var finished := Simulation.new(WorldData.new())
	SaveManager.load_game(finished, "res://tests/data/save_v20.json")
	_expect(finished.ruins.get_searched_count() == 3 and _get_entries(finished).has("If anyone is out there, they'll hear this."), "the finished one has entries, too: %s" % [_get_entries(finished)])
	for id: String in ["v18_generated", "v20_generated"]:
		var simulation := Simulation.new(WorldData.new())
		SaveManager.load_game(simulation, "res://tests/data/save_%s.json" % id)
		var searched: int = simulation.ruins.get_searched_count()
		_expect(searched > 0 and simulation.story.get_found_logs().size() == mini(searched, 12) and simulation.story.get_found_notes().size() == searched, "%s: 1 log and a note for each of %d" % [id, searched])


func _test_in_game() -> void:
	GameSettings.path = _save_path.replace(".json", ".cfg")
	GameSettings.load_and_apply()
	(load("res://scenes/ui/theme.tres") as Theme).default_font_size = 9 if DisplayServer.get_name() == "headless" else 16
	root.size = Vector2i(1152, 648)
	_main = MainMenu.create_game(WorldData.new())
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	var panel: LogPanel = _main.get_node("Interface/LogPanel")
	var journal: JournalScreen = _main.get_node("Interface/JournalScreen")
	var pause_menu: PauseMenu = _main.get_node("Interface/PauseMenu")
	var line: StoryLine = _main.get_node("Interface/BuildBar/%StoryLine")
	await _wait(3)
	_expect(not panel.visible and not line.visible and not paused, "nothing to read at first")
	await _press(KEY_J)
	_expect(journal.visible and journal._list.get_child_count() == 1, "J opens an empty journal")
	await _press(KEY_M)
	_expect(not journal.visible and (_main.get_node("Interface/MapScreen") as Control).visible, "M replaces it")
	await _press(KEY_J)
	_expect(journal.visible and not (_main.get_node("Interface/MapScreen") as Control).visible, "and J the map")
	await _press(KEY_Y)
	_expect(not journal.visible and (_main.get_node("Interface/ResearchScreen") as Control).visible, "Y replaces it, too")
	await _press(KEY_J)
	_expect(journal.visible and not (_main.get_node("Interface/ResearchScreen") as Control).visible, "and J the research")
	await _press(KEY_ESCAPE)
	_expect(not journal.visible and not pause_menu.visible, "Esc closes it without pausing")

	_simulation._on_ruin_searched(_simulation.ruins.get_all()[0])
	var ticks: int = _simulation.clock.ticks
	await _wait(6)
	_expect(panel.visible and not paused and _simulation.clock.ticks > ticks, "a log opens while the game goes on")
	_expect(panel._title.title == "Gate log, night shift" and panel._author.text == "Tomas" and panel._text.text.begins_with("Everyone went home at six."), "with its title, author and text")
	_expect(line.visible and line.text == "Note added to the journal", "a small line tells of the note")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	_expect((bar._status as Label).text.begins_with("Old workshop: found "), "and another what else was found")
	var window: Rect2 = (panel.get_node("Panel") as Control).get_global_rect()
	var player: Player = _main.get_node("Entities/Player")
	var player_place: Vector2 = player.get_global_transform_with_canvas().origin
	_expect(root.get_visible_rect().encloses(window) and window.end.y < player_place.y - 40.0, "the window doesn't cover the player: %s, %s" % [window, player_place])
	for name: String in ["Hud/%ObjectivePanel", "Minimap/%View", "SurvivalPanel/%Needs"]:
		_expect(not window.intersects((_main.get_node("Interface/" + name) as Control).get_global_rect()), "or %s" % name)
	await _save_picture("log")
	await _press(KEY_D)
	_expect(panel._next.text == "Next", "there is a second one")
	panel._next.pressed.emit()
	_expect(panel.visible and panel._title.title == "Trial report" and panel._next.text == "Close", "which comes next")
	await _press(KEY_ESCAPE)
	_expect(not panel.visible and not pause_menu.visible, "Esc closes it without pausing")
	await _wait(200)
	_expect(not line.visible, "the line is gone after 3 seconds")

	for index: int in 11:
		await _press(KEY_F3)
	_expect(_simulation.story.get_found_logs().size() == 13 and panel._logs.size() == 11, "F3 finds the others, the last one after the 12")
	await _press(KEY_J)
	_expect(journal.visible and not panel.visible, "the journal replaces a log")
	var headings: Array[String] = []
	for child: Label in journal._list.get_children():
		if child.theme_type_variation == &"TitleLabel":
			headings.append(child.text)
	_expect(headings == ["Tomas", "Ines", "ZERO", "Workers", "You"], "sorted by who wrote it: %s" % [headings])
	_expect(journal._message.text == "Logs 13 / 13   Notes 1 / 15", journal._message.text)
	var box: Rect2 = (journal.get_node("Panel") as Control).get_global_rect()
	_expect(root.get_visible_rect().encloses(box), "it fits: %s" % box)
	await _save_picture("journal")
	await _press(KEY_J)
	_expect(not journal.visible, "J closes it")
	(_main.get_node("SimulationRunner") as SimulationRunner).allows_testing = false
	_simulation.story._found.clear()
	await _press(KEY_F3)
	_expect(_simulation.story.get_found_logs().is_empty(), "F3 does nothing in a release build")

	GameSettings.set_story(false)
	_simulation._on_ruin_searched(_simulation.ruins.get_all()[1])
	await _wait(5)
	_expect(not panel.visible and not line.visible and _simulation.story.get_found_logs().size() == 2, "without the story nothing appears, but the journal has it")
	GameSettings.set_story(true)
	await _wait(5)
	_expect(not panel.visible and not line.visible, "also not later")
	await _press(KEY_F1)
	await _wait(3)
	var controls: Rect2 = (_main.get_node("Interface/ControlsPanel/Panel") as Control).get_global_rect()
	_expect(root.get_visible_rect().encloses(controls), "the list of controls still fits: %s" % controls)
	await _save_picture("controls")
	_main.free()


func _test_opening() -> void:
	for skips: bool in [false, true]:
		var game: Node = MainMenu.create_game(WorldData.new())
		var opening: OpeningScreen = game.get_node("OpeningScreen")
		opening.is_wanted = true
		root.add_child(game)
		var simulation: Simulation = (game.get_node("SimulationRunner") as SimulationRunner).simulation
		var seen: Array[String] = []
		var frames: int = 0
		while paused and frames < 1200:
			if opening._text.modulate.a == 1.0 and not seen.has(opening._text.text):
				seen.append(opening._text.text)
				await _save_picture("opening")
			if skips and frames == 30:
				await _press(KEY_W)
			await _wait(1)
			frames += 1
		if skips:
			_expect(frames < 60 and seen.is_empty(), "opening: any key skips all of it")
		else:
			_expect(seen == _settings.opening and simulation.clock.ticks == 0, "opening: three lines in %.1f s, while time stands still" % (frames / 60.0))
		await _wait(80)
		_expect(not opening.visible and simulation.clock.ticks > 0, "opening: then the game begins")
		game.free()
	DirAccess.remove_absolute(GameSettings.path)


func _get_entries(simulation: Simulation) -> Array[String]:
	var texts: Array[String] = []
	for entry: StoryText in simulation.story.get_journal("You"):
		texts.append(entry.text)
	return texts


func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, 0)
	_expect(building != null, "%s fits at %s" % [id, tile])
	return simulation.machines[building.id]


## On the nearest free place.
func _place_near(simulation: Simulation, id: StringName, near: Vector2i) -> MachineState:
	var definition: BuildingDefinition = BuildingCatalog.find(id)
	var best := Vector2i(-1, -1)
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(near, Vector2i.ONE).grow(6)):
		if simulation.can_place(definition, tile) and (best.x < 0 or tile.distance_squared_to(near) < best.distance_squared_to(near)):
			best = tile
	return _place(simulation, id, best)


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(simulation.to_dictionary())))


func _save_picture(picture: String) -> void:
	if not OS.get_cmdline_user_args().is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("%s.png" % picture))


func _press(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait(2)


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	if not condition or not description.is_empty():
		print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
