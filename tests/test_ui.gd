extends PlayerBot
## Checks the build bar's keys and tooltip, eating and drinking, and every way to
## move items in a machine's window, with simulated keys and mouse.

const STORAGE := Vector2i(66, 63)
const SMELTER := Vector2i(62, 66)
const GENERATOR := Vector2i(66, 66)


func _initialize() -> void:
	_run()


func _run() -> void:
	_eats_by_hand = false
	await _start_game()
	for x: int in range(58, 72):
		for y: int in range(58, 72):
			_simulation.gatherables.clear(Vector2i(x, y))
	await _test_build_bar()
	await _test_eating()
	await _test_window()
	_test_tips()
	_test_kit()
	print("%d failures" % _failures)
	quit(_failures)


func _test_build_bar() -> void:
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var placer: BuildingPlacer = _main.get_node("BuildingPlacer")
	var items: Inventory = _simulation.player_inventory
	items.add(&"stone", 18)
	items.add(&"mechanical_component", 2)
	for category: BuildingDefinition.Category in BuildBar.CATEGORY_NAMES:
		await _click(bar._tabs[category].get_global_rect().get_center())
		_expect(bar._get_buildings(category).size() <= BuildBar.SLOTS_PER_CATEGORY, "%s fits" % BuildBar.CATEGORY_NAMES[category])
	await _click(bar._tabs[BuildingDefinition.Category.PRODUCTION].get_global_rect().get_center())
	var drill: BuildingDefinition = BuildingCatalog.find(&"drill")
	await _move_mouse(bar._slots[drill].get_global_rect().get_center())
	var tooltip: BuildTooltip = bar._tooltip
	_expect(tooltip.visible and tooltip._title.text == "Drill" and tooltip._power.text == "20 kW", "tooltip: name and power")
	_expect(tooltip._description.text == "Mines the deposit it stands on. 2/min", "tooltip: %s" % tooltip._description.text)
	_expect(tooltip._amounts[&"stone"].text == "18 / 5" and tooltip._amounts[&"stone"].modulate == UiColors.GREEN, "tooltip: enough stone")
	_expect(tooltip._amounts[&"mechanical_component"].text == "2 / 3" and tooltip._amounts[&"mechanical_component"].modulate == UiColors.RED, "tooltip: one component missing")
	items.add(&"mechanical_component", 1)
	_expect(tooltip._amounts[&"mechanical_component"].text == "3 / 3" and tooltip._amounts[&"mechanical_component"].modulate == UiColors.GREEN, "tooltip: follows the player's items")
	var woodcutter: BuildingDefinition = BuildingCatalog.find(&"woodcutter")
	await _move_mouse(bar._slots[woodcutter].get_global_rect().get_center())
	_expect(tooltip._lock.visible and tooltip._lock.text == "Needs Forestry (Y)", "tooltip: what a locked building needs")
	await _move_mouse(Vector2(576, 300))
	_expect(not tooltip.visible, "tooltip: gone with the mouse")

	var production: Array[BuildingDefinition] = bar._get_buildings(BuildingDefinition.Category.PRODUCTION)
	var number: int = production.find(drill)
	await _press((KEY_1 + number) as Key)
	_expect(placer._definition == drill and bar._slots[drill].button_pressed, "key %d picks the drill" % (number + 1))
	await _press((KEY_1 + production.find(woodcutter)) as Key)
	_expect(placer._definition != woodcutter and bar._status.text.begins_with("Needs Forestry"), "its key doesn't pick a locked building")
	await _cancel()
	await _press(KEY_9)
	_expect(not placer.is_active(), "9 does nothing with fewer buildings")
	await _click(bar._tabs[BuildingDefinition.Category.LOGISTICS].get_global_rect().get_center())
	await _press(KEY_1)
	_expect(placer._definition == bar._get_buildings(BuildingDefinition.Category.LOGISTICS)[0], "1 picks from the open tab")
	await _cancel()
	await _press(KEY_Y)
	await _press(KEY_1)
	_expect(not placer.is_active(), "1 does nothing while the research screen is open")
	await _press(KEY_ESCAPE)


func _test_eating() -> void:
	var items: Inventory = _simulation.player_inventory
	items.add(&"food", 2)
	items.add(&"clean_water", 2)
	_simulation.survival.set_all(50)
	await _press(KEY_1)
	await _press(KEY_2)
	_expect(items.get_count(&"food") == 2 and items.get_count(&"clean_water") == 2, "1 and 2 no longer eat or drink")
	await _cancel()
	await _press(KEY_F)
	_expect(items.get_count(&"food") == 1, "F eats")
	await _press(KEY_G)
	_expect(items.get_count(&"clean_water") == 1, "G drinks")
	_simulation.survival.set_all(100)


func _test_window() -> void:
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var items: Inventory = _simulation.player_inventory
	var smelter: MachineState = _place(&"smelter", SMELTER)
	items.add(&"iron_ore", 15)
	panel._open(smelter)
	await _wait(2)
	var ore: ItemSlot = panel.get_insert_slot(&"iron_ore")
	var ingots: ItemSlot = panel.get_take_slot(&"iron_ingot")
	await _click(ore.get_global_rect().get_center())
	_expect(smelter.input.get_count(&"iron_ore") == 1 and items.get_count(&"iron_ore") == 14, "a click puts in 1")
	_set_key(KEY_SHIFT, true)
	await _click(ore.get_global_rect().get_center())
	_expect(smelter.input.get_count(&"iron_ore") == 10 and items.get_count(&"iron_ore") == 5, "Shift+click puts in all that fit")
	_set_key(KEY_SHIFT, false)
	await _click(ore.get_global_rect().get_center())
	_expect(bar._status.text == "No room for more iron ore", "a full slot says so")
	await _right_click(ore.get_global_rect().get_center())
	_expect(panel.visible and smelter.input.get_count(&"iron_ore") == 9, "a right click takes 1 back")
	smelter.output.add(&"iron_ingot", 5)
	await _click(ingots.get_global_rect().get_center())
	_expect(smelter.output.get_count(&"iron_ingot") == 4 and items.get_count(&"iron_ingot") == 1, "a click takes 1 product")
	await _wait(2)
	_expect(ingots.get_count_text() == "4", "the slot shows what is left")
	await _click(panel._take_all_button.get_global_rect().get_center())
	_expect(items.get_count(&"iron_ingot") == 5 and smelter.input.get_count(&"iron_ore") == 9, "Take all takes the products")
	await _click(panel._fill_button.get_global_rect().get_center())
	_expect(smelter.input.get_count(&"iron_ore") == 10 and items.get_count(&"iron_ore") == 5, "Fill fills it up")
	await _click(panel._settings_button.get_global_rect().get_center())
	_expect(panel._settings_tab.visible and not panel._status_tab.visible, "Settings opens the settings")
	await _click(panel._settings_button.get_global_rect().get_center())
	_expect(panel._status_tab.visible and not panel._settings_tab.visible, "and closes them")

	var generator: MachineState = _place(&"generator", GENERATOR)
	items.add(&"coal", 5)
	var inserted: int = _simulation.progress._counts.get(ObjectiveProgress.get_inserted_key(&"coal", &"generator"), 0)
	panel._open(generator)
	await _wait(2)
	await _click(panel._fill_button.get_global_rect().get_center())
	_expect(_simulation.progress._counts.get(ObjectiveProgress.get_inserted_key(&"coal", &"generator"), 0) == inserted + 5, "filling counts for the objectives")
	await _click(panel._take_all_button.get_global_rect().get_center())
	_expect(items.get_count(&"coal") >= 4 and generator.input.get_total() == 0, "Take all empties a generator")

	var storage: MachineState = _place(&"storage", STORAGE)
	panel._open(storage)
	await _wait(2)
	await _click(panel.get_insert_slot(&"stone").get_global_rect().get_center())
	_expect(storage.input.get_count(&"stone") == 1, "storage: your slot puts in 1")
	await _click(panel.get_take_slot(&"stone").get_global_rect().get_center())
	_expect(storage.input.get_total() == 0, "storage: its slot takes 1")
	var total: int = items.get_total()
	await _click(panel._fill_button.get_global_rect().get_center())
	_expect(storage.input.get_total() == mini(100, total) and items.get_total() == total - storage.input.get_total(), "storage: Fill puts in everything that fits")
	await _click(panel._take_all_button.get_global_rect().get_center())
	_expect(items.get_total() == total and storage.input.get_total() == 0, "storage: Take all takes everything")
	await _click(panel._title._close.get_global_rect().get_center())
	_expect(not panel.visible, "X closes the window")


func _test_tips() -> void:
	var smelter: MachineState = _simulation.machines[_simulation.buildings.get_at(SMELTER).id]
	smelter.input.clear()
	smelter.status = MachineState.Status.NO_INPUT
	_expect(Diagnostics.get_tip(_simulation, smelter) == "click Fill, or bring iron ore with a conveyor", "tip: no ore at all")
	for second: int in RateHistory.WINDOW_SECONDS:
		if second % 30 == 0:
			smelter.history.record(MachineState.get_delivery_key(&"iron_ore"), 1)
		smelter.history.finish_second()
	_expect(Diagnostics.get_tip(_simulation, smelter) == "add 2 more drills", "tip: %s" % Diagnostics.get_tip(_simulation, smelter))
	smelter.status = MachineState.Status.OUTPUT_FULL
	_expect(Diagnostics.get_tip(_simulation, smelter) == "click Take all, or lead a conveyor away", "tip: output full")
	smelter.status = MachineState.Status.IDLE
	_expect(Diagnostics.get_tip(_simulation, smelter).is_empty(), "tip: none without a problem")


## The textures' margins, and Pixelify Sans only for large titles.
func _test_kit() -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	for type: StringName in theme.get_type_list():
		for style: StringName in theme.get_stylebox_list(type):
			var box := theme.get_stylebox(style, type) as StyleBoxTexture
			if box == null or box.texture.resource_path.ends_with("bar_fill.png"):
				continue
			var is_small: bool = box.texture.resource_path.get_file() in ["bar_frame.png", "key_badge.png"]
			_expect(box.texture_margin_left == (8.0 if is_small else 16.0) and box.texture_margin_bottom == box.texture_margin_left, "%s %s: margin" % [type, style])
		if theme.has_font("font", type) and theme.get_font("font", type).resource_path.contains("Pixelify"):
			_expect(theme.has_font_size("font_size", type) and theme.get_font_size("font_size", type) >= 20, "%s: large enough for Pixelify Sans" % type)


func _place(id: StringName, tile: Vector2i) -> MachineState:
	_simulation.free_building = true
	var building: PlacedBuilding = _simulation.place_building(BuildingCatalog.find(id), tile, 0)
	_simulation.free_building = false
	_player.global_position = Grid.tile_to_screen(Vector2i(64, 64))
	return _simulation.machines[building.id]


func _right_click(point: Vector2) -> void:
	await _move_mouse(point)
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = is_pressed
		event.position = root.get_final_transform() * point
		event.global_position = event.position
		Input.parse_input_event(event)
		await _wait(2)
