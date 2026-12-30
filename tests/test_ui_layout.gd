extends SceneTree
## Checks at two window sizes that no panels overlap or leave the screen and that
## no text is cut off, for every objective and with every panel at its fullest.
## Needs a window, so run it without --headless. Pass a folder after -- to also
## save screenshots there, and then a width to check only that size, so that both
## can run at once.

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]

static var SAVE_FOLDER: String = "user://test_ui_layout_%d" % OS.get_process_id()

var _failures: int = 0
var _main: Node
var _simulation: Simulation
var _panel: MachinePanel
var _overview: FactoryOverview
var _objectives: ObjectivePanel


func _initialize() -> void:
	_run()


func _run() -> void:
	_main = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.borderless = true
	var runner: SimulationRunner = _main.get_node("SimulationRunner")
	_simulation = runner.simulation
	_panel = _main.get_node("Interface/MachinePanel")
	_overview = _main.get_node("Interface/FactoryOverview")
	_objectives = _main.get_node("Interface/Hud/%ObjectivePanel")
	await process_frame
	runner.set_physics_process(false)
	runner.speed = SimulationRunner.FAST_SPEED
	runner.speed_changed.emit(runner.speed)
	# So that every panel stays open.
	_simulation.player_settings.reach = 100.0
	_simulation.free_building = true
	runner.free_building_changed.emit(true)
	for item: ItemDefinition in ItemCatalog.get_all():
		_simulation.player_inventory.add(item.id, 9999)
	_build_factory()
	for index: int in 700:
		_simulation.tick()
	_simulation.turn_on_weather()
	# The longest warning, below which the build bar shows a message too.
	_simulation.survival.change(Survival.Need.WATER, -100.0)
	(_main.get_node("Interface/BuildBar") as BuildBar)._status_timer.paused = true
	(_main.get_node("Interface/BuildBar") as BuildBar).show_missing({&"mechanical_component": 3, &"stone": 5})
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for size: Vector2i in SIZES:
		if args.size() < 2 or args[1] == str(size.x):
			await _check_size(size)
	print("%d failures" % _failures)
	quit(_failures)


func _check_size(size: Vector2i) -> void:
	root.position = Vector2i.ZERO
	root.size = size
	await _wait(5)
	_expect(root.size == size, "%s: window has that size" % size)
	var progress := ObjectiveProgress.new()
	_simulation.progress.copy_from(progress)
	_simulation.progress.has_workers = true
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		_simulation.player_inventory.add(&"wood", 1)
		await _check("%s: objective %s" % [size, objective.id])
		_expect(_objectives._hint.get_line_count() == 1, "%s: one-line hint for %s" % [size, objective.id])
		_simulation.progress._done[objective.id] = true
		_objectives._messages = [objective.title]
		await _check("%s: message for %s" % [size, objective.id])
		_panel._open(_simulation.machines[2])
		await _check("%s: message for %s with storage" % [size, objective.id])
		_objectives._messages.clear()
		_simulation.progress._done.erase(objective.id)
		await _check("%s: objective %s with storage" % [size, objective.id])
		_panel.close()
		_simulation.progress._done[objective.id] = true
	await _check("%s: all objectives done" % size)
	_simulation.progress._done.clear()
	for id: int in _simulation.machines:
		_panel._open(_simulation.machines[id])
		var machine_name: String = "%s %d" % [_simulation.machines[id].definition.id, id]
		await _check("%s: %s panel with objectives" % [size, machine_name])
		if not _simulation.machines[id].is_storage():
			_panel._settings_button.button_pressed = true
			await _check("%s: %s settings" % [size, machine_name])
			await _save_screenshot("%d_settings_%s" % [size.x, machine_name])
			_panel._settings_button.button_pressed = false
		_overview.show()
		_overview._refresh()
		await _check("%s: %s panel with overview" % [size, machine_name])
		await _save_screenshot("%d_overview_%s" % [size.x, machine_name])
		_overview.hide()
		if _simulation.machines[id].is_storage():
			_simulation.progress._done = {&"gather_wood": true, &"build_workbench": true}
			await _wait(3)
			await _save_screenshot("%d_objectives" % size.x)
	_panel.close()
	await _check_categories(size)
	await _check_survival(size)
	var controls: ControlsPanel = _main.get_node("Interface/ControlsPanel")
	await _check_research(size)
	await _check_map(size)
	var ending: EndingScreen = _main.get_node("EndingScreen")
	_simulation.help_called.emit()
	await _wait(3)
	ending._time = ending._settings.results_at
	ending._refresh()
	await _wait(3)
	var message: Control = ending._results
	_expect(ending.visible and root.get_visible_rect().encloses(message.get_global_rect()), "%s: the results of the ending fit" % size)
	await _save_screenshot("%d_ending" % size.x)
	ending._close()
	_simulation.story.is_over = false
	controls.show()
	await _wait(3)
	var list: Rect2 = (controls.get_node("Panel") as Control).get_global_rect()
	_expect(root.get_visible_rect().encloses(list), "%s: controls list fits: %s" % [size, list])
	await _save_screenshot("%d_controls" % size.x)
	controls.hide()
	await _check_menus(size)


## The pause menu with everything it can open, and the main menu on top.
func _check_menus(size: Vector2i) -> void:
	SaveSlots.folder = SAVE_FOLDER
	GameSettings.path = SAVE_FOLDER.path_join("settings.cfg")
	DirAccess.make_dir_absolute(SAVE_FOLDER)
	for slot: int in [0, 1, 3]:
		_simulation.playtime = 360000.0
		SaveManager.save_game(_simulation, SaveSlots.get_file_path(slot))
	var main_menu: Control = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	var pause_menu: PauseMenu = _main.get_node("Interface/PauseMenu")
	for menu: Control in [pause_menu, main_menu]:
		if menu == pause_menu:
			pause_menu.pause()
		else:
			root.add_child(main_menu)
		var slots: SaveSlotsPanel = menu.get_node("%SaveSlotsPanel")
		var settings: SettingsPanel = menu.get_node("%SettingsPanel")
		var confirm: ConfirmPanel = menu.get_node("%ConfirmPanel")
		var menu_panel: String = "Menu" if menu == pause_menu else "Layout"
		await _check_menu(size, menu, menu_panel)
		for is_saving: bool in [true, false]:
			slots.open(is_saving)
			slots.refresh("Load failed: Unrecognized file format")
			await _check_menu(size, slots, "Panel")
		confirm.ask("The new game will replace the autosave (Day 100, 100 h 0 min).\nSaves in slots are kept.", "Start new game", func() -> void: pass)
		await _check_menu(size, confirm, "Panel")
		confirm.hide()
		slots.hide()
		if menu == main_menu:
			(main_menu as MainMenu)._new_game.open()
			await _check_menu(size, (main_menu as MainMenu)._new_game, "Panel")
			(main_menu as MainMenu)._new_game.hide()
		settings.open()
		await _check_menu(size, settings, "Panel")
	pause_menu.resume()
	root.remove_child(main_menu)
	main_menu.free()
	for file_name: String in DirAccess.get_files_at(SAVE_FOLDER):
		DirAccess.remove_absolute(SAVE_FOLDER.path_join(file_name))
	DirAccess.remove_absolute(SAVE_FOLDER)


func _check_menu(size: Vector2i, menu: Control, panel_name: String) -> void:
	await _wait(3)
	var problems: Array[String] = []
	var panel: Control = menu.get_node(panel_name)
	if not root.get_visible_rect().encloses(panel.get_global_rect()):
		problems.append("leaves the screen: %s" % panel.get_global_rect())
	_find_cut_off_text(panel, panel.get_global_rect(), problems)
	_expect(problems.is_empty(), "%s: %s %s" % [size, menu.name, problems if not problems.is_empty() else ""])
	await _save_screenshot("%d_menu_%s" % [size.x, menu.name])


## Every state a technology can have, with all costs partly delivered.
func _check_research(size: Vector2i) -> void:
	var research := Research.new()
	research.copy_from(_simulation.research)
	var screen: ResearchScreen = _main.get_node("Interface/ResearchScreen")
	for stage: int in 3:
		if stage == 1:
			_simulation.research.mark_researched(TechnologyCatalog.find(&"forestry"))
			_simulation.research.mark_researched(TechnologyCatalog.find(&"hand_tools"))
			_simulation.choose_technology(TechnologyCatalog.find(&"efficient_generators"))
			for technology: TechnologyDefinition in TechnologyCatalog.get_all():
				if not _simulation.research.is_done(technology):
					_simulation.research._ticks[technology.id] = Research.get_duration(technology) - 1
					for item_id: StringName in technology.cost:
						_simulation.research.get_items(technology).add(item_id, technology.cost[item_id] - 1)
		elif stage == 2:
			for technology: TechnologyDefinition in TechnologyCatalog.get_all():
				_simulation.research.mark_researched(technology)
		screen.open()
		await _wait(3)
		var problems: Array[String] = []
		var panel: Control = screen.get_node("Panel")
		if not root.get_visible_rect().encloses(panel.get_global_rect()):
			problems.append("leaves the screen: %s" % panel.get_global_rect())
		_find_cut_off_text(panel, panel.get_global_rect(), problems)
		for card: TechnologyCard in screen._tree._cards.values():
			if card.size != card.custom_minimum_size or card._layout.get_combined_minimum_size().x > card._layout.size.x:
				problems.append("card too small: %s" % card.technology.id)
			screen.get_node("%Scroll").ensure_control_visible(card)
			await _wait(2)
			if not (screen.get_node("%Scroll") as Control).get_global_rect().encloses(card.get_global_rect()):
				problems.append("card outside: %s" % card.technology.id)
		_expect(problems.is_empty(), "%s: research screen %d %s" % [size, stage, problems if not problems.is_empty() else ""])
		await _save_screenshot("%d_research_%d" % [size.x, stage])
		(screen.get_node("%Scroll") as ScrollContainer).scroll_vertical = 0
		await _wait(2)
		await _save_screenshot("%d_research_%d_top" % [size.x, stage])
		screen.hide()
	_simulation.research.copy_from(research)


func _check_map(size: Vector2i) -> void:
	var screen: MapScreen = _main.get_node("Interface/MapScreen")
	_simulation.exploration.reveal(WorldData.START_TILE, 100)
	screen.open()
	await _wait(3)
	var problems: Array[String] = []
	var panel: Control = screen.get_node("Panel")
	if not root.get_visible_rect().encloses(panel.get_global_rect()):
		problems.append("leaves the screen: %s" % panel.get_global_rect())
	_find_cut_off_text(panel, panel.get_global_rect(), problems)
	if screen._view.size.x > screen._view.custom_minimum_size.x + 1.0:
		problems.append("the legend is wider than the map")
	var view := Rect2(Vector2.ZERO, screen._view.size).grow(1.0)
	for corner: Vector2 in [Vector2.ZERO, Vector2(128.0, 0.0), Vector2(128.0, 128.0), Vector2(0.0, 128.0)]:
		if not view.has_point(screen._view.grid_to_view(corner)):
			problems.append("corner %s isn't on the map" % corner)
	_expect(problems.is_empty(), "%s: map %s" % [size, problems if not problems.is_empty() else ""])
	await _save_screenshot("%d_map" % size.x)
	screen._marker_panel.open(_simulation.markers.add(Vector2i(64, 64), "WWWWWWWWWWWWWWWWWWWW"))
	await _check_menu(size, screen._marker_panel, "Panel")
	screen._marker_panel._on_removed()
	screen.hide()


func _check_categories(size: Vector2i) -> void:
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var bar_size: Vector2 = (bar.get_node("Layout/Panel") as Control).size
	var shown: int = 0
	for category: BuildingDefinition.Category in BuildBar.CATEGORY_NAMES:
		bar.show_category(category)
		await _check("%s: category %s" % [size, BuildBar.CATEGORY_NAMES[category]])
		_expect((bar.get_node("Layout/Panel") as Control).size == bar_size, "%s: the bar keeps its size" % size)
		for button: BuildSlot in bar._slots.values():
			shown += int(button.is_visible_in_tree())
		await _save_screenshot("%d_category_%d" % [size.x, category])
		_simulation.free_building = false
		bar._update()
		await _check("%s: category %s with locks" % [size, BuildBar.CATEGORY_NAMES[category]])
		await _save_screenshot("%d_locks_%d" % [size.x, category])
		# Beside the widest neighbors there are.
		_panel._open(_simulation.machines[2])
		_overview.show()
		for definition: BuildingDefinition in bar._get_buildings(category):
			bar._open_tooltip(definition)
			await _check("%s: tooltip of %s" % [size, definition.id])
			await _save_screenshot("%d_tooltip_%s" % [size.x, definition.id])
		bar._tooltip.close()
		_overview.hide()
		_panel.close()
		_simulation.free_building = true
		bar._update()
	_expect(shown == BuildingCatalog.get_all().size(), "%s: every building is in one category" % size)


## Warnings, the night, and the message after dying.
func _check_survival(size: Vector2i) -> void:
	var survival := Survival.new(_simulation.survival_settings)
	survival.copy_from(_simulation.survival)
	for need: Survival.Need in [Survival.Need.FOOD, Survival.Need.WATER, Survival.Need.WARMTH, Survival.Need.HEALTH]:
		for value: float in [20.0, 0.0]:
			if need == Survival.Need.HEALTH and value == 0.0:
				continue
			_simulation.survival.set_all(100)
			_simulation.survival.change(need, value - 100.0)
			await _check("%s: %s at %d" % [size, Survival.NAMES[need], value])
			var warning: MessagePanel = _main.get_node("Interface/BuildBar/%WarningPanel")
			var is_about_health: bool = value == 0.0 or need == Survival.Need.HEALTH
			_expect(warning.icon.texture != null and warning.is_urgent() == is_about_health, "%s: with an icon, red border %s" % [size, is_about_health])
			await _save_screenshot("%d_warning_%s_%d" % [size.x, Survival.NAMES[need], value])
	_simulation.survival.set_all(100)
	for time: int in [3900, 5000]:
		_simulation.clock.ticks = time
		await _check("%s: at %s" % [size, _simulation.clock.get_time_text()])
		await _save_screenshot("%d_at_%d" % [size.x, time])
	_simulation.clock.ticks = 700
	var needs: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	for definition: WeatherDefinition in WeatherCatalog.get_all():
		var event := Weather.Event.new()
		event.definition = definition
		_simulation.weather.warned.emit(event, false)
		await _check("%s: %s warning" % [size, definition.id])
		_expect(bar._warning.text.ends_with(definition.tip), "%s: %s warning is shown" % [size, definition.id])
		_panel._open(_simulation.machines[2])
		_overview.show()
		for building: BuildingDefinition in bar._get_buildings(BuildingDefinition.Category.PRODUCTION):
			bar._open_tooltip(building)
			await _check("%s: %s warning with tooltip of %s" % [size, definition.id, building.id])
		await _save_screenshot("%d_warning_%s" % [size.x, definition.id])
		bar._tooltip.close()
		_overview.hide()
		_panel.close()
	needs._notice_timer.stop()
	var lost: Dictionary[StringName, int] = {}
	for item: ItemDefinition in ItemCatalog.get_all():
		lost[item.id] = 1999
	_simulation.player_died.emit(lost, false)
	var player: Player = _main.get_node("Entities/Player")
	while player.animator.is_collapsing():
		await process_frame
	_expect((_main.get_node("Interface/SurvivalPanel") as SurvivalPanel)._death.visible, "%s: the message is there" % size)
	await _check("%s: message after dying" % size)
	await _save_screenshot("%d_death" % size.x)
	(_main.get_node("Interface/SurvivalPanel") as SurvivalPanel)._death.hide()
	_simulation.survival.copy_from(survival)


## One machine of each kind, working and stopped for different reasons.
func _build_factory() -> void:
	_place(&"generator", Vector2i(62, 66)).input.add(&"coal", 20)
	_place(&"storage", Vector2i(62, 62)).input.add(&"mechanical_component", 100)
	_place(&"workbench", Vector2i(66, 63)).input.add(&"iron_ingot", 20)
	_place(&"smelter", Vector2i(60, 63)).input.add(&"iron_ore", 10)
	_place(&"smelter", Vector2i(64, 66))
	_place(&"drill", Vector2i(57, 61)).output.add(&"iron_ore", 10)
	_place(&"drill", Vector2i(57, 63))
	_place(&"drill", Vector2i(65, 55))
	_place(&"smelter", Vector2i(70, 70)).input.add(&"iron_ore", 10)
	_place(&"campfire", Vector2i(68, 62)).input.add(&"wood", 10)
	_place(&"water_collector", Vector2i(68, 64)).output.add(&"water", 10)
	var shelter: MachineState = _place(&"shelter", Vector2i(58, 66))
	shelter.input.add(&"food", 10)
	shelter.input.add(&"clean_water", 10)
	_place(&"farm", Vector2i(67, 66)).input.add(&"water", 10)
	_place(&"farm", Vector2i(70, 66)).output.add(&"food", 10)
	_place(&"water_purifier", Vector2i(64, 61)).input.add(&"water", 10)
	_place(&"water_purifier", Vector2i(66, 61))
	_place(&"woodcutter", Vector2i(58, 69))
	_place(&"research_station", Vector2i(61, 71))
	_simulation.choose_technology(TechnologyCatalog.find(&"efficient_generators"))
	var workbench: MachineState = _place(&"workbench", Vector2i(64, 69))
	_simulation.upgrade_building(workbench.building.id)
	workbench.output.add(&"mechanical_component", 2)
	_simulation.set_recipe(workbench, workbench.definition.other_recipes[0])
	_place(&"power_pole", Vector2i(63, 71))
	_place(&"splitter", Vector2i(69, 60))
	_place(&"solar_panel", Vector2i(64, 72))
	_place(&"battery", Vector2i(67, 72)).charge = 18000
	_place(&"battery", Vector2i(69, 73))
	var steel: MachineState = _place(&"smelter", Vector2i(55, 66))
	_simulation.set_recipe(steel, steel.definition.other_recipes[1])
	var assembler: MachineState = _place(&"assembler", Vector2i(58, 72))
	_simulation.set_recipe(assembler, assembler.definition.other_recipes[0])
	for item_id: StringName in assembler.consumes:
		assembler.input.add(item_id, 12)
	steel.input.add(&"coal", 10)
	_place(&"advanced_generator", Vector2i(73, 63)).input.add(&"coal", 50)
	_place(&"beacon", Vector2i(73, 66))
	_place(&"fast_conveyor", Vector2i(74, 60))
	_place(&"fast_splitter", Vector2i(73, 60))
	_place(&"warehouse", Vector2i(70, 62)).input.add(&"iron_ingot", 500)


## Null for buildings that aren't machines.
func _place(id: StringName, tile: Vector2i) -> MachineState:
	var building: PlacedBuilding = _simulation.place_building(BuildingCatalog.find(id), tile, 0)
	if building == null:
		_expect(false, "%s fits at %s" % [id, tile])
		return null
	return _simulation.machines.get(building.id)


func _check(situation: String) -> void:
	# Always the widest forecast, so that the clock is as wide as it gets.
	_simulation.weather.next.definition = WeatherCatalog.find(&"dust_storm")
	_simulation.weather.next.start = _simulation.clock.ticks + 5000
	await _wait(3)
	var areas: Dictionary[String, Control] = {
		"items": _main.get_node("Interface/Hud/%Items"),
		"objectives": _objectives,
		"speed, free building and keys": _main.get_node("Interface/Hud/Bottom"),
		"machine panel": _main.get_node("Interface/MachinePanel/Panel"),
		"overview": _main.get_node("Interface/FactoryOverview/Panel"),
		"build bar": _main.get_node("Interface/BuildBar/Layout/Panel"),
		"tabs": _main.get_node("Interface/BuildBar/%Tabs"),
		"tooltip": _main.get_node("Interface/BuildBar/%Tooltip"),
		"status message": _main.get_node("Interface/BuildBar/%StatusPanel"),
		"warning": _main.get_node("Interface/BuildBar/%WarningPanel"),
		"needs": _main.get_node("Interface/SurvivalPanel/Panel"),
		"minimap": _main.get_node("Interface/Minimap/Panel"),
		"death message": _main.get_node("Interface/SurvivalPanel/%Death"),
	}
	var problems: Array[String] = []
	var rects: Dictionary[String, Rect2] = {}
	for area: String in areas:
		if areas[area].is_visible_in_tree():
			var rect: Rect2 = areas[area].get_global_rect()
			if not root.get_visible_rect().encloses(rect):
				problems.append("%s leaves the screen %s" % [area, rect])
			for other: String in rects:
				# Text heights are rounded, so neighbors can share a part of a pixel.
				if rects[other].grow(-0.5).intersects(rect):
					problems.append("%s %s overlaps %s %s" % [area, rect, other, rects[other]])
			rects[area] = rect
			_find_cut_off_text(areas[area], rect, problems)
	_expect(problems.is_empty(), "%s %s" % [situation, problems if not problems.is_empty() else ""])


## Text inside scrolling lists may continue below their edge.
func _find_cut_off_text(control: Node, area: Rect2, problems: Array[String]) -> void:
	for child: Node in control.get_children():
		if child is ScrollContainer or (child is Control and not (child as Control).visible):
			continue
		if child is Label and not area.grow(1.0).encloses((child as Label).get_global_rect()):
			problems.append("text cut off: %s" % (child as Label).text)
		if child is Button and (child as Button).get_minimum_size().x > (child as Button).size.x + 1.0:
			problems.append("button too narrow: %s" % (child as Button).text)
		# What a cost row holds must stay on its own button.
		_find_cut_off_text(child, (child as Button).get_global_rect() if child is Button else area, problems)


func _save_screenshot(file_name: String) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], file_name])


func _wait(frames: int) -> void:
	for index: int in frames:
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
