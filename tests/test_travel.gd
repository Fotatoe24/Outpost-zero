extends SceneTree
## Checks trips between shelters, markers on the map and in saves, and the map
## with simulated mouse and keys. With a window, a folder after -- gets pictures.

const SAVE_PATH := "user://test_travel.json"
const FAR := Vector2i(456, 256)

var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	_test_trips()
	_test_dying()
	_test_markers()
	_test_saves()
	await _wait(1)
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_trips() -> void:
	var simulation := Simulation.new(GeneratedWorld.create(1))
	var home: PlacedBuilding = _place_shelter(simulation, Vector2i(256, 256))
	var far: PlacedBuilding = _place_shelter(simulation, FAR)
	_expect(simulation.get_travel_problem(far) == Simulation.TravelProblem.NO_SHELTER, "no trip without a shelter near")
	_expect(not simulation.start_travel(far), "it doesn't start either")
	_stand_beside(simulation, home, 3.0)
	_expect(simulation.get_travel_problem(far) == Simulation.TravelProblem.NONE, "3 tiles from a shelter is near enough")
	_expect(simulation.get_travel_problem(home) == Simulation.TravelProblem.ALREADY_THERE, "the same shelter is no destination")
	_stand_beside(simulation, home, 3.1)
	_expect(simulation.get_travel_problem(far) == Simulation.TravelProblem.NO_SHELTER, "3.1 tiles is too far")
	_stand_beside(simulation, home, 1.0)
	var ticks: int = simulation.get_travel_ticks(far)
	var distance: float = simulation.player_position.distance_to(far.get_footprint().get_center())
	_expect(absf(ticks - distance * 6.0) <= 1.0, "%d tiles take %.2f minutes, 1 per 100 tiles" % [distance, ticks / 600.0])

	var arrivals: Array[int] = []
	simulation.travel_finished.connect(func() -> void: arrivals.append(simulation.clock.ticks))
	var other := Simulation.new(GeneratedWorld.create(1))
	_place_shelter(other, Vector2i(256, 256))
	_place_shelter(other, FAR)
	_stand_beside(other, home, 1.0)
	var start: Vector2 = simulation.player_position
	simulation.is_gathering = true
	_expect(simulation.start_travel(far) and simulation.is_travelling() and not simulation.is_gathering, "the trip starts")
	_expect(not simulation.start_travel(far), "but only once")
	_run_ticks(simulation, ticks - 1)
	_expect(simulation.is_travelling() and simulation.player_position == start, "the player is on the way until the last tick")
	_run_ticks(simulation, 1)
	_run_ticks(other, ticks)
	_expect(arrivals == [ticks] and not simulation.is_travelling(), "and arrives with it")
	_expect(Grid.get_distance(simulation.player_position, far.get_footprint()) <= 1.0, "beside the shelter: %s" % simulation.player_position)
	_expect(not simulation.is_solid(Vector2i(simulation.player_position.floor())) and simulation.exploration.is_explored(FAR), "on a free tile that can be seen")
	_expect(simulation.survival.to_dictionary() == other.survival.to_dictionary() and simulation.clock.ticks == other.clock.ticks, "needs and time went on as usual")
	_expect(simulation.get_travel_problem(home) == Simulation.TravelProblem.NONE, "and it goes back, too")

	# 200 tiles take 2 of the 7 minutes of a day.
	simulation.clock.ticks = 4200 - simulation.get_travel_ticks(home)
	_expect(simulation.get_travel_problem(home) == Simulation.TravelProblem.TOO_FAR_TODAY, "not if it gets dark on the way")
	simulation.clock.ticks -= 1
	_expect(simulation.start_travel(home), "one tick earlier it works")
	_run_ticks(simulation, simulation._travel_ticks)
	_expect(not simulation.clock.is_night() and not simulation.is_travelling(), "and ends by day")
	for time: int in [4200, 5999]:
		simulation.clock.ticks = time
		_expect(simulation.get_travel_problem(far) == Simulation.TravelProblem.NIGHT, "not at night")
	simulation.clock.ticks = 6000
	_expect(simulation.get_travel_problem(far) == Simulation.TravelProblem.NONE, "again in the morning")


func _test_dying() -> void:
	var simulation := Simulation.new(GeneratedWorld.create(1))
	var home: PlacedBuilding = _place_shelter(simulation, Vector2i(256, 256))
	var far: PlacedBuilding = _place_shelter(simulation, FAR)
	_stand_beside(simulation, home, 1.0)
	var died_at := Vector2i(simulation.player_position.floor())
	simulation.markers.add(Vector2i(5, 6), "Mine")
	simulation.start_travel(far)
	_run_ticks(simulation, 10)
	_kill(simulation)
	_run_ticks(simulation, 1)
	_expect(not simulation.is_travelling(), "dying ends a trip")
	var markers: Array[MapMarkers.Marker] = simulation.markers.get_all()
	_expect(markers.size() == 2 and markers[1].is_death and markers[1].tile == died_at and markers[1].name == "Died on day 1", "and leaves a marker there")
	simulation.clock.ticks = 6100
	simulation.player_position = Vector2(300.5, 310.5)
	_kill(simulation)
	_run_ticks(simulation, 1)
	markers = simulation.markers.get_all()
	_expect(markers.size() == 2 and markers[1].tile == Vector2i(300, 310) and markers[1].name == "Died on day 2", "only the last death has one")
	_expect(simulation.markers.get_count() == 1 and markers[0].name == "Mine", "and it doesn't count as one of the player's")


func _test_markers() -> void:
	var markers := MapMarkers.new()
	var first: MapMarkers.Marker = markers.add(Vector2i(1, 2), "A")
	markers.add(Vector2i(3, 4), "B")
	markers.remove(first)
	_expect(markers.get_count() == 1 and markers.get_all()[0].name == "B", "markers can be removed")


func _test_saves() -> void:
	var simulation := Simulation.new(GeneratedWorld.create(4))
	var home: PlacedBuilding = _place_shelter(simulation, Vector2i(256, 256))
	var far: PlacedBuilding = _place_shelter(simulation, FAR)
	for index: int in 20:
		simulation.markers.add(Vector2i(index * 7, 511 - index), "Iron \"%d\" äß" % index)
	simulation.markers.mark_death(Vector2i(9, 9), "Died on day 3")
	SaveManager.save_game(simulation, SAVE_PATH)
	for world: WorldData in [GeneratedWorld.create(4), WorldData.new()]:
		var loaded := Simulation.new(world)
		loaded.markers.add(Vector2i(1, 1), "Old")
		_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "20 markers and the death are saved")
		_expect(loaded.markers.get_all().size() == 21 and loaded.markers.get_all()[20].is_death and loaded.markers.get_all()[3].name == "Iron \"3\" äß", "with names and kinds, instead of older ones")

	# Saved on the way, the player is still at the first shelter.
	_stand_beside(simulation, home, 1.0)
	simulation.start_travel(far)
	_run_ticks(simulation, 100)
	SaveManager.save_game(simulation, SAVE_PATH)
	var there: Vector2 = simulation.player_position
	_expect(SaveManager.load_game(simulation, SAVE_PATH) == OK and not simulation.is_travelling() and simulation.player_position == there, "a game saved on the way goes on at the first shelter")
	_run_ticks(simulation, 2000)
	_expect(simulation.player_position == there, "and stays there")

	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var damages: Dictionary[String, Callable] = {
		"no markers": func(contents: Dictionary) -> void: contents.erase("markers"),
		"a marker outside the map": func(contents: Dictionary) -> void: contents["markers"][0]["x"] = 512.0,
		"half a tile": func(contents: Dictionary) -> void: contents["markers"][0]["y"] = 1.5,
		"a number as a name": func(contents: Dictionary) -> void: contents["markers"][0]["name"] = 5.0,
		"no kind": func(contents: Dictionary) -> void: contents["markers"][0].erase("death"),
		"a text as a marker": func(contents: Dictionary) -> void: contents["markers"][0] = "here",
	}
	var before: String = _to_text(simulation)
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(contents))
		file.close()
		_expect(SaveManager.load_game(simulation, SAVE_PATH) == ERR_FILE_CORRUPT and _to_text(simulation) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(SAVE_PATH)


func _test_in_game() -> void:
	root.size = Vector2i(1280, 720)
	var main: Node = MainMenu.create_game(GeneratedWorld.create(1))
	root.add_child(main)
	var runner: SimulationRunner = main.get_node("SimulationRunner")
	var simulation: Simulation = runner.simulation
	var player: Player = main.get_node("Entities/Player")
	var screen: MapScreen = main.get_node("Interface/MapScreen")
	var view: MapView = screen._view
	var panel: MarkerPanel = screen._marker_panel
	var fade: TravelFade = main.get_node("TravelFade")
	var status: Label = main.get_node("Interface/BuildBar/%Status")
	var pause_menu: PauseMenu = main.get_node("Interface/PauseMenu")
	var world_manager: WorldManager = main.get_node("WorldManager")
	var home: PlacedBuilding = _place_shelter(simulation, Vector2i(256, 256))
	var far: PlacedBuilding = _place_shelter(simulation, FAR)
	simulation.exploration.reveal(Vector2i(300, 270), 90)
	player.move_to(Vector2(240.5, 240.5))
	await _wait(3)
	await _press(KEY_M)

	# Hovering.
	var patch: Rect2i = simulation.world_data.patches.keys()[0]
	var spot_at: Vector2 = Vector2(patch.position) + Vector2(patch.size) / 2.0
	await _hover(view, spot_at)
	var deposit: DepositDefinition = DepositCatalog.get_all()[simulation.world_data.patches[patch]]
	var distance: int = roundi(simulation.player_position.distance_to(spot_at))
	_expect(screen._tip.visible and screen._tip_title.text == deposit.display_name and screen._tip_text.text == "%d tiles away" % distance, "hovering a patch: %s, %s" % [screen._tip_title.text, screen._tip_text.text])
	await _save_picture("patch")
	for ruin: RuinData.Ruin in simulation.ruins.get_all():
		if simulation.exploration.is_any_explored(ruin.get_footprint()):
			await _hover(view, Vector2(ruin.tile) + Vector2(ruin.definition.footprint) / 2.0)
			_expect(screen._tip_title.text == ruin.definition.display_name and screen._tip_text.text.ends_with(" tiles away"), "hovering a ruin: %s, %s" % [screen._tip_title.text, screen._tip_text.text])
			break
	for ruin: RuinData.Ruin in simulation.ruins.get_all():
		if not simulation.exploration.is_any_explored(ruin.get_footprint()):
			await _hover(view, Vector2(ruin.tile) + Vector2(ruin.definition.footprint) / 2.0)
			_expect(not screen._tip.visible, "an undiscovered ruin stays secret")
			break

	# Zooming keeps what is under the mouse there, and dragging moves it along.
	var target := Vector2(300.0, 280.0)
	await _hover(view, target)
	var point: Vector2 = view.grid_to_view(target)
	# Whole pixels.
	target = view.view_to_grid(point)
	for step: int in 6:
		await _click(view, point, MOUSE_BUTTON_WHEEL_UP)
	_expect(view._get_tile_width() > 6.0 and view._place(target).distance_to(point) < 1.0, "zooms to the mouse: %.1f px per tile" % view._get_tile_width())
	await _drag(view, point, point + Vector2(-120.0, 60.0))
	_expect(view._place(target).distance_to(point + Vector2(-120.0, 60.0)) < 1.5, "and can be dragged")
	_expect(not panel.visible and simulation.markers.get_all().is_empty() and not simulation.is_travelling(), "which isn't a click")
	_expect(view.view_to_grid(view._place(target)).distance_to(target) < 0.01, "points and tiles match")
	await _save_picture("zoomed")
	for drag: int in 12:
		await _drag(view, Vector2(100.0, 100.0), Vector2(700.0, 400.0))
	_expect(absf(view._place(Vector2(0.0, 512.0)).x) < 1.0 and absf(view._place(Vector2.ZERO).y) < 1.0, "not beyond the edges of the map")
	for step: int in 40:
		await _click(view, point, MOUSE_BUTTON_WHEEL_DOWN)
	_expect(view._zoom == 1.0 and view._shift.length() < 0.01, "back to the whole map")
	var world_zoom: int = player._zoom_index
	_expect(world_zoom == 1, "the game behind it didn't zoom")

	# Markers.
	await _click(view, view.grid_to_view(target), MOUSE_BUTTON_RIGHT)
	_expect(screen.visible and panel.visible and panel._name.text == "Marker 1", "a right click asks for a name")
	var stood: Vector2 = simulation.player_position
	await _type("Camp wasde m")
	_expect(panel._name.text == "Camp wasde m" and screen.visible and simulation.player_position == stood, "typing doesn't walk or close the map: %s" % panel._name.text)
	await _save_picture("marker")
	await _press(KEY_ENTER)
	var marker: MapMarkers.Marker = simulation.markers.get_all()[0]
	_expect(not panel.visible and marker.name == "Camp wasde m" and Vector2(marker.tile).distance_to(target) <= 2.0, "Enter places it at %s" % marker.tile)
	await _click(view, view.grid_to_view(Vector2(marker.tile) + Vector2(0.5, 0.5)))
	_expect(panel.visible and panel._remove.visible, "a click on it opens it again")
	await _press(KEY_ESCAPE)
	_expect(not panel.visible and screen.visible and not pause_menu.visible, "Esc only closes that")
	for index: int in 19:
		simulation.markers.add(Vector2i(20 + index * 20, 400), "Marker")
	await _click(view, view.grid_to_view(Vector2(250.0, 330.0)), MOUSE_BUTTON_RIGHT)
	_expect(not panel.visible and status.text.begins_with("There can't be more than 20"), "no more than 20: %s" % status.text)
	await _click(view, view.grid_to_view(Vector2(marker.tile) + Vector2(0.5, 0.5)))
	await _click_control(panel._remove)
	_expect(simulation.markers.get_count() == 19 and not simulation.markers.get_all().has(marker), "Remove removes it")
	await _click(view, view.grid_to_view(Vector2(250.0, 330.0)), MOUSE_BUTTON_RIGHT)
	_expect(panel.visible, "then there is space for another")
	await _click_control(panel.get_node("%Cancel"))
	_expect(not panel.visible and simulation.markers.get_count() == 19, "Cancel places nothing")

	# Travelling.
	var far_at: Vector2 = far.get_footprint().get_center()
	await _hover(view, far_at)
	_expect(screen._tip_text.text.ends_with("To travel, stand next to another shelter."), "hovering a shelter says what is missing")
	await _click(view, view.grid_to_view(far_at))
	_expect(screen.visible and not simulation.is_travelling() and status.text.begins_with("To travel"), "and a click says it, too")
	_stand_beside(simulation, home, 1.0)
	player.move_to(simulation.player_position)
	await _wait(2)
	await _hover(view, far_at)
	_expect(screen._tip_text.text.contains("Click to travel there (2.0 min)"), "now it says how long it takes: %s" % screen._tip_text.text.replace("\n", ", "))
	await _save_picture("shelter")
	var chunk: Vector2i = Grid.tile_to_chunk(FAR)
	_expect(not world_manager.is_chunk_loaded(chunk), "the other shelter isn't loaded")
	var ticks: int = simulation.clock.ticks
	var trip: int = simulation.get_travel_ticks(far)
	await _click(view, view.grid_to_view(far_at))
	_expect(simulation.is_travelling() and not screen.visible and fade.visible, "a click starts the trip and the screen turns black")
	await _press(KEY_ESCAPE)
	await _press(KEY_M)
	_expect(not pause_menu.visible and not screen.visible, "no key does anything meanwhile")
	var has_moved: bool = false
	var frames: int = 0
	while simulation.is_travelling() and frames < 600:
		has_moved = has_moved or (player.global_position.distance_to(Grid.grid_to_screen(simulation.player_position)) > 1.0)
		frames += 1
		await _wait(1)
	_expect(fade._black.modulate.a == 1.0 and not has_moved, "it is black when the player arrives, after %d frames" % frames)
	_expect(simulation.clock.ticks - ticks in range(trip, trip + 3), "exactly %d ticks passed" % (simulation.clock.ticks - ticks))
	await _wait(4)
	_expect(world_manager.is_chunk_loaded(chunk) and not world_manager.is_chunk_loaded(Vector2i(8, 8)), "the chunks there are loaded instead")
	_expect(main.get_node("BuildingManager")._views.has(far.id) and player.global_position.distance_to(Grid.grid_to_screen(simulation.player_position)) < 1.0, "with the shelter, and the player beside it")
	await _wait(60)
	_expect(not fade.visible and status.text.begins_with("You arrived after 2.0 min"), "then the screen clears: %s" % status.text)
	await _save_picture("arrived")
	Input.parse_input_event(_get_key(KEY_D, true))
	await _wait(20)
	Input.parse_input_event(_get_key(KEY_D, false))
	await _wait(2)
	_expect(player.global_position.distance_to(Grid.grid_to_screen(_get_front(simulation, far))) > 5.0, "and the player can walk")

	# Dying on the way.
	player.move_to(_get_front(simulation, far))
	await _wait(2)
	simulation.start_travel(home)
	await _wait(5)
	_kill(simulation)
	await _wait(200)
	_expect(not simulation.is_travelling() and not fade.visible and not runner.is_held and not player.animator.is_collapsing(), "after dying on the way, the game goes on")
	_expect(simulation.markers.get_all().any(func(other: MapMarkers.Marker) -> bool: return other.is_death), "with a marker")
	await _press(KEY_M)
	await _save_picture("death")
	await _press(KEY_M)

	# Loading on the way.
	player.move_to(_get_front(simulation, far))
	await _wait(2)
	simulation.start_travel(home)
	await _wait(3)
	_expect((main.get_node("BuildingManager") as BuildingManager).load_game("res://tests/data/save_v16.json") == OK, "a game loads on the way")
	await _wait(100)
	_expect(not fade.visible and not runner.is_held and simulation.markers.get_all().is_empty(), "and goes on without the trip and the markers")
	main.free()


func _place_shelter(simulation: Simulation, near: Vector2i) -> PlacedBuilding:
	simulation.free_building = true
	simulation.exploration.reveal(near, 14)
	var placed: PlacedBuilding = null
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(near, Vector2i.ONE).grow(8)):
		placed = simulation.place_building(BuildingCatalog.find(&"shelter"), tile, 0)
		if placed != null:
			break
	_expect(placed != null, "a shelter near %s" % near)
	simulation.free_building = false
	return placed


## Straight to the right of it.
func _stand_beside(simulation: Simulation, shelter: PlacedBuilding, distance: float) -> void:
	var area: Rect2i = shelter.get_footprint()
	simulation.player_position = Vector2(area.end.x + distance, area.position.y + 0.5)


func _get_front(simulation: Simulation, shelter: PlacedBuilding) -> Vector2:
	return simulation._get_place_at(shelter)


## With the next tick.
func _kill(simulation: Simulation) -> void:
	simulation.survival.change(Survival.Need.FOOD, -100.0)
	simulation.survival.change(Survival.Need.HEALTH, -100.0)


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _hover(view: MapView, grid_position: Vector2) -> void:
	await _move_mouse(view.get_global_rect().position + view.grid_to_view(grid_position))


func _move_mouse(point: Vector2, relative := Vector2.ZERO) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * point
	motion.global_position = motion.position
	motion.relative = relative
	Input.parse_input_event(motion)
	await _wait(3)


func _click(view: MapView, point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await _click_at(view.get_global_rect().position + point, button)


func _click_control(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)


func _click_at(point: Vector2, button: MouseButton) -> void:
	await _move_mouse(point)
	for is_pressed: bool in [true, false]:
		_set_button(point, button, is_pressed)
		await _wait(2)


func _drag(view: MapView, from: Vector2, to: Vector2) -> void:
	var origin: Vector2 = view.get_global_rect().position
	await _move_mouse(origin + from)
	_set_button(origin + from, MOUSE_BUTTON_LEFT, true)
	await _wait(1)
	for step: int in range(1, 5):
		await _move_mouse(origin + from.lerp(to, step / 4.0), (to - from) / 4.0)
	_set_button(origin + to, MOUSE_BUTTON_LEFT, false)
	await _wait(2)


func _set_button(point: Vector2, button: MouseButton, is_pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = is_pressed
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	Input.parse_input_event(event)


func _get_key(key: Key, is_pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = is_pressed
	return event


func _press(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		Input.parse_input_event(_get_key(key, is_pressed))
		await _wait(2)


func _type(text: String) -> void:
	for letter: String in text:
		for is_pressed: bool in [true, false]:
			var event: InputEventKey = _get_key(OS.find_keycode_from_string(letter.to_upper()) if letter != " " else KEY_SPACE, is_pressed)
			event.unicode = letter.unicode_at(0) if is_pressed else 0
			Input.parse_input_event(event)
			await _wait(2)


func _save_picture(picture_name: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join("travel_%s.png" % picture_name))


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
