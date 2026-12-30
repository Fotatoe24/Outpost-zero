extends PlayerBot
## Checks when weather comes, its warnings, every effect, saves, that a prepared
## factory never stops in a dust storm, and what the player sees. In a window, a
## folder after -- gets pictures. Run with --fixed-fps 60.

const FOLDER := "user://test_weather"
const SEEDS := 100
const EVENTS := 20

var _warnings: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	GameSettings.path = FOLDER.path_join("settings.cfg")
	_test_schedule()
	_test_warnings()
	_test_solar()
	_test_needs()
	_test_rain()
	_test_regions()
	_test_saves()
	_test_prepared_factory()
	await _test_in_game()
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)
	print("%d failures" % _failures)
	quit(_failures)


func _test_schedule() -> void:
	var dirt: RegionDefinition = load("res://data/regions/dirt.tres")
	var kinds: Dictionary[StringName, int] = {}
	var gaps: int = 0
	var is_valid: bool = true
	var first_starts: Array[int] = []
	for world_seed: int in SEEDS:
		var weather := Weather.new()
		weather.turn_on(world_seed, 6000)
		var first: int = weather.next.start
		first_starts.append(first)
		is_valid = is_valid and first >= 12000 and first <= 18000
		var event: Weather.Event = weather.next
		for index: int in EVENTS:
			kinds[event.definition.id] = kinds.get(event.definition.id, 0) + 1
			is_valid = is_valid and event.length >= 1800 and event.length <= 3000
			weather.tick(event.start, dirt)
			is_valid = is_valid and weather.current == event and weather.next.definition != event.definition
			var gap: int = weather.next.start - event.start
			is_valid = is_valid and gap >= 9000 and gap <= 15000
			gaps += gap
			event = weather.next
	_expect(is_valid, "none before day 3, 3 to 5 minutes long, 1.5 to 2.5 days apart, never twice the same")
	var days: float = gaps / 6000.0 / (SEEDS * EVENTS)
	_expect(absf(days - 2.0) < 0.05, "one every %.2f days" % days)
	_expect(kinds.size() == 4 and kinds.values().min() > SEEDS * EVENTS / 5, "all four about as often: %s" % kinds)
	_expect(first_starts.max() - first_starts.min() > 5000, "seeds differ")
	var weather := Weather.new()
	weather.turn_on(7, 6000)
	_expect(weather.next.start == first_starts[7], "the same seed gives the same weather")
	var settings: WeatherSettings = weather.settings
	_expect(settings.shortest_gap > settings.longest_event * 1.5 and settings.shortest_gap > settings.forecast_seconds, "events never overlap, and are known a day ahead")

	var off := _create()
	off.clock.ticks = 11000
	for index: int in 20000:
		off.weather.tick(11000 + index, dirt)
	_expect(not off.weather.is_on and off.weather.current == null and off.weather.get_forecast(30000) == null, "without weather nothing comes")


func _test_warnings() -> void:
	var simulation := _create()
	_plan(simulation, &"rain", 7000, 2000)
	var warned: Array[Array] = []
	simulation.weather.warned.connect(func(event: Weather.Event, is_soon: bool) -> void:
		warned.append([event.definition.id, event.start - simulation.clock.ticks, is_soon]))
	_run_ticks(simulation, 999)
	_expect(warned.is_empty() and simulation.weather.get_forecast(simulation.clock.ticks) == null, "nothing known before")
	_run_ticks(simulation, 1)
	_expect(simulation.weather.get_forecast(simulation.clock.ticks) != null, "in the forecast one day ahead")
	_run_ticks(simulation, 5999)
	_expect(warned == [[&"rain", 6000, false], [&"rain", 600, true]] and simulation.weather.current == null, "warned one day and one minute ahead: %s" % [warned])
	_run_ticks(simulation, 1)
	_expect(simulation.weather.current != null, "then it starts on time")
	_run_ticks(simulation, 1999)
	_expect(simulation.weather.current != null, "lasts as long as planned")
	_run_ticks(simulation, 1)
	_expect(simulation.weather.current == null and simulation.weather.next != null, "and ends")
	for definition: WeatherDefinition in WeatherCatalog.get_all():
		_expect(not definition.tip.is_empty() and definition.particle_count > 0, "%s: has a tip and a look" % definition.id)


func _test_solar() -> void:
	var simulation := _create()
	_place(simulation, &"power_pole", Vector2i(63, 72))
	var panels: Array[MachineState] = []
	for tile: Vector2i in [Vector2i(60, 70), Vector2i(60, 73), Vector2i(64, 74), Vector2i(66, 70)]:
		panels.append(_place(simulation, &"solar_panel", tile))
	_run_ticks(simulation, 2)
	_expect(simulation.get_power_networks()[0].capacity_kw == 100, "four solar panels: 100 kW")
	_begin(simulation, &"dust_storm")
	_run_ticks(simulation, 2)
	var network: PowerSolver.Network = simulation.get_power_networks()[0]
	_expect(network.capacity_kw == 30 and network.outputs.size() == 4, "exactly 30% in a dust storm")
	_expect(simulation.get_power_output(panels[0]) == 8, "a panel shows what it makes")
	_expect(Diagnostics.explain(simulation, panels[0]) == "Dust storm: solar panels make 30%" and not Diagnostics.get_tip(simulation, panels[0]).is_empty(), "and why")
	_expect(Diagnostics.explain(simulation, _place(simulation, &"battery", Vector2i(63, 76))) == "", "batteries have no problem")
	var generator: MachineState = _place(simulation, &"generator", Vector2i(66, 73))
	generator.input.add(&"coal", 20)
	_run_ticks(simulation, 1)
	_expect(simulation.get_power_networks()[0].capacity_kw == 90 and simulation.get_power_output(generator) == 60, "generators work as ever")
	_end(simulation)
	_run_ticks(simulation, 1)
	_expect(simulation.get_power_networks()[0].capacity_kw == 160 and Diagnostics.explain(simulation, panels[0]) == "", "all of it afterwards")


func _test_needs() -> void:
	var drops: Dictionary[String, Array] = {}
	for place: String in ["day", "night", "campfire"]:
		for id: StringName in [&"", &"cold_snap", &"heatwave", &"rain", &"dust_storm"]:
			var simulation := _create()
			if place == "night":
				simulation.clock.ticks = 4500
			elif place == "campfire":
				_place(simulation, &"campfire", Vector2i(66, 64)).input.add(&"wood", 5)
			if id != &"":
				_begin(simulation, id)
			var before: Array[float] = [simulation.survival.get_value(Survival.Need.WATER), simulation.survival.get_value(Survival.Need.WARMTH), simulation.survival.get_value(Survival.Need.FOOD)]
			_run_ticks(simulation, 100)
			drops["%s %s" % [place, id]] = [
				snappedf(before[0] - simulation.survival.get_value(Survival.Need.WATER), 0.01),
				snappedf(before[1] - simulation.survival.get_value(Survival.Need.WARMTH), 0.01),
				snappedf(before[2] - simulation.survival.get_value(Survival.Need.FOOD), 0.01),
			]
	_expect(drops["day "] == [1.67, 0.0, 1.11] and drops["night "] == [1.67, 8.33, 1.11], "normal: %s and %s" % [drops["day "], drops["night "]])
	_expect(drops["night cold_snap"] == [1.67, 16.67, 1.11], "cold snap: warmth drops 2x at night")
	_expect(drops["day cold_snap"] == [1.67, 16.67, 1.11], "cold snap: and by day")
	_expect(drops["campfire cold_snap"] == [1.67, 0.0, 1.11], "cold snap: not beside a lit campfire")
	_expect(drops["day heatwave"] == [3.33, 0.0, 1.11] and drops["night heatwave"] == [3.33, 8.33, 1.11], "heatwave: water drops 2x")
	for id: String in ["rain", "dust_storm"]:
		_expect(drops["day " + id] == drops["day "] and drops["night " + id] == drops["night "], "%s: changes no needs" % id)


func _test_rain() -> void:
	var simulation := _create()
	var collector: MachineState = _place(simulation, &"water_collector", Vector2i(62, 64))
	var farm: MachineState = _place(simulation, &"farm", Vector2i(60, 68))
	var farm_duration: int = farm.duration
	_run_ticks(simulation, 100)
	_expect(collector.duration == 200 and collector.progress == 100, "collector: half done after 10 s")
	_begin(simulation, &"rain")
	_run_ticks(simulation, 1)
	_expect(collector.duration == 100 and absi(collector.progress - 51) <= 1, "rain keeps what was done")
	collector.output.clear()
	collector.progress = 0
	_run_ticks(simulation, 600)
	_expect(collector.output.get_total() == 6 and farm.duration == farm_duration, "6 water in a minute instead of 3, and only from collectors")
	var other: MachineState = _place(simulation, &"water_collector", Vector2i(62, 62))
	_expect(other.duration == 100, "also from new ones")
	_end(simulation)
	_expect(collector.duration == 200 and other.duration == 200, "normal afterwards")


## Everywhere the same, but dust storms and cold snaps take longer for a player
## in the ash.
func _test_regions() -> void:
	var places: Dictionary[StringName, Vector2] = {}
	var simulation := _create()
	for y: int in range(4, 128, 4):
		var place := Vector2(64.5, y + 0.5)
		simulation.player_position = place
		places[simulation.get_region().id] = place
	_expect(places.size() == 3, "found all regions")
	for id: StringName in [&"dust_storm", &"cold_snap", &"heatwave", &"rain"]:
		for region: StringName in places:
			var weather := Weather.new()
			simulation.player_position = places[region]
			weather.turn_on(1, 6000)
			_set_next(weather, id, 1, 3000)
			var ticks: int = 0
			weather.tick(1, simulation.get_region())
			var seconds: float = weather.get_seconds_left(simulation.get_region())
			while weather.current != null:
				ticks += 1
				weather.tick(1 + ticks, simulation.get_region())
			var is_longer: bool = region == &"ash" and id in [&"dust_storm", &"cold_snap"]
			_expect(ticks == (4500 if is_longer else 3000) and is_equal_approx(seconds, ticks / 10.0), "%s in %s: %d s" % [id, region, ticks / 10])
	# Half of it in the ash.
	simulation = _create()
	_begin(simulation, &"cold_snap", 3000)
	_run_ticks(simulation, 1500)
	simulation.player_position = places[&"ash"]
	simulation.free_building = true
	_place(simulation, &"campfire", Vector2i(places[&"ash"]) + Vector2i(2, 0))
	var rest: int = 0
	while simulation.weather.current != null:
		simulation.survival.set_all(100)
		simulation.tick()
		rest += 1
	_expect(absi(rest - 2250) <= 1, "half in the ash: the rest takes 1.5x as long, %d ticks" % rest)


func _test_saves() -> void:
	var path: String = FOLDER.path_join("save.json")
	for id: StringName in [&"", &"rain", &"dust_storm"]:
		var simulation := _create()
		simulation.turn_on_weather()
		simulation.clock.ticks = 13000
		_place(simulation, &"water_collector", Vector2i(62, 64))
		_place(simulation, &"power_pole", Vector2i(63, 72))
		_place(simulation, &"solar_panel", Vector2i(60, 70))
		if id != &"":
			_begin(simulation, id)
		_run_ticks(simulation, 155)
		_expect(SaveManager.save_game(simulation, path) == OK, "saves")
		var loaded := _create()
		_expect(SaveManager.load_game(loaded, path) == OK and JSON.stringify(loaded.to_dictionary()) == JSON.stringify(simulation.to_dictionary()), "loads the same, weather: %s" % id)
		_run_ticks(simulation, 12000)
		_run_ticks(loaded, 12000)
		_expect(JSON.stringify(loaded.to_dictionary()) == JSON.stringify(simulation.to_dictionary()), "and goes on the same for two days")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for change: Array in [["seed", null], ["count", "x"], ["next", null], ["current", {"weather": "hail", "start": 1.0, "length": 5.0, "done": 0.0}], ["next", {"weather": "rain", "start": -1.0, "length": 5.0, "done": 0.0}]]:
		var damaged: Dictionary = saved.duplicate(true)
		damaged["weather"][change[0]] = change[1]
		_expect(not _create().load_dictionary(damaged), "damaged %s is rejected" % change[0])
	saved.erase("weather")
	_expect(not _create().load_dictionary(saved), "so is missing weather")
	var running := _create()
	running.turn_on_weather()
	_begin(running, &"dust_storm")
	_expect(SaveManager.load_game(running, "res://tests/data/save_v19.json") == OK and not running.weather.is_on and running.weather.current == null, "an older save has no weather")
	_expect(running.weather.get_solar_share() == 1.0, "and normal sunlight")


## Storms of the longest kind, with and without preparing for them.
func _test_prepared_factory() -> void:
	for preparation: String in ["nothing", "batteries", "generator"]:
		var simulation := _create()
		_place(simulation, &"power_pole", Vector2i(63, 72))
		_place(simulation, &"power_pole", Vector2i(63, 66))
		for tile: Vector2i in [Vector2i(60, 70), Vector2i(60, 73), Vector2i(64, 74), Vector2i(66, 70)]:
			_place(simulation, &"solar_panel", tile)
		var machines: Array[MachineState] = []
		for tile: Vector2i in [Vector2i(60, 67), Vector2i(65, 67)]:
			machines.append(_place(simulation, &"smelter", tile))
		if preparation == "batteries":
			for y: int in 6:
				var battery: MachineState = _place(simulation, &"battery", Vector2i(69, 66 + y))
				battery.charge = battery.get_charge_capacity()
				battery.is_recovering = false
		elif preparation == "generator":
			_place(simulation, &"generator", Vector2i(63, 63)).input.add(&"coal", 20)
		_run_ticks(simulation, 10)
		_begin(simulation, &"dust_storm", 3000)
		var stops: int = 0
		var ticks: int = 0
		while simulation.weather.current != null:
			for machine: MachineState in machines:
				machine.output.clear()
				machine.input.clear()
				for item_id: StringName in machine.consumes:
					machine.input.add(item_id, machine.consumes[item_id])
			simulation.tick()
			ticks += 1
			stops += int(machines.any(func(machine: MachineState) -> bool: return machine.status != MachineState.Status.WORKING))
		_expect(ticks >= 2999, "a storm of %d s" % (ticks / 10))
		if preparation == "nothing":
			_expect(stops > 2900, "on solar panels alone, a factory stops in it")
		else:
			_expect(stops == 0, "prepared with %s, it never stops" % preparation)


func _test_in_game() -> void:
	await _start_game()
	_simulation.free_building = true
	_simulation.turn_on_weather()
	var panel: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	var view: WeatherView = _main.get_node("WeatherView")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	panel.warned.connect(func() -> void: _warnings.append(bar._warning.text))
	await _wait(3)
	_expect(not panel._weather.visible and not view.visible, "no weather: nothing to see")
	var folder: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else ""
	for definition: WeatherDefinition in WeatherCatalog.get_all():
		var now: int = _simulation.clock.ticks
		_set_next(_simulation.weather, definition.id, now + 6002, 1200)
		_warnings.clear()
		await _wait(30)
		_expect(_warnings.size() == 1 and _warnings[0].begins_with("%s in 10 minutes. " % definition.display_name) and _warnings[0].ends_with(definition.tip), "%s: told a day ahead: %s" % [definition.id, _warnings])
		_expect(panel._weather.visible and panel._weather_name.text == definition.display_name and panel._weather_time.text in ["in 9:59", "in 10:00"], "%s: the box shows %s %s" % [definition.id, panel._weather_name.text, panel._weather_time.text])
		await _save_picture(folder, "%s_forecast" % definition.id)
		panel._notice_timer.stop()
		await _wait(3)
		_warnings.clear()
		_simulation.weather.next.start = _simulation.clock.ticks + 602
		await _wait(30)
		_expect(_warnings == ["%s in 1 minute. %s" % [definition.display_name, definition.tip]], "%s: told again: %s" % [definition.id, _warnings])
		panel._notice_timer.stop()
		_simulation.weather.next.start = _simulation.clock.ticks + 12
		await _wait(3)
		_expect(panel._weather_time.text in ["in 0:01", "in 0:02"], "%s: counts down to the start, %s" % [definition.id, panel._weather_time.text])
		var before: Image = await _get_picture()
		while _simulation.weather.current == null:
			await process_frame
		await _wait(150)
		_expect(absf(view._strength - 0.5) < 0.05, "%s: half there after 2.5 s: %.2f" % [definition.id, view._strength])
		await _wait(180)
		_check_look(definition, before, await _get_picture())
		_expect(view.visible and view.get_shown() == definition and view._strength == 1.0, "%s: can be seen" % definition.id)
		_expect(panel._weather_name.text == definition.display_name and panel._weather_time.text in ["1:53 left", "1:54 left", "1:55 left"], "%s: %s" % [definition.id, panel._weather_time.text])
		await _save_picture(folder, definition.id)
		_end(_simulation)
		await _wait(150)
		_expect(view.get_shown() == definition and absf(view._strength - 0.5) < 0.05, "%s: fades out" % definition.id)
		await _wait(160)
		_expect(not view.visible, "%s: gone afterwards" % definition.id)
		_simulation.survival.set_all(100)


## Null without a window.
func _get_picture() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## The weather must change the color of the ground, its particles must stand out
## from it, and land that isn't explored must stay as dark as before.
func _check_look(definition: WeatherDefinition, before: Image, after: Image) -> void:
	if after == null:
		return
	# Around the player, where there is only ground.
	var area := Rect2i(after.get_size() / 4, after.get_size() / 2)
	var changed: int = 0
	var bright: int = 0
	var middle: float = 0.0
	for y: int in range(area.position.y, area.end.y, 2):
		for x: int in range(area.position.x, area.end.x, 2):
			var color: Color = after.get_pixel(x, y)
			var old: Color = before.get_pixel(x, y)
			changed += int(absf(color.r - old.r) + absf(color.g - old.g) + absf(color.b - old.b) > 0.06)
			middle += color.get_luminance() - old.get_luminance()
	var count: int = (area.size.x / 2) * (area.size.y / 2)
	middle /= count
	for y: int in range(area.position.y, area.end.y, 2):
		for x: int in range(area.position.x, area.end.x, 2):
			bright += int(after.get_pixel(x, y).get_luminance() - before.get_pixel(x, y).get_luminance() - middle > 0.06)
	_expect(changed > count / 2, "%s: tints %d%% of the ground" % [definition.id, 100 * changed / count])
	# The few embers of a heatwave are faint.
	_expect(bright > (0 if definition.particles_glimmer else count / 1000), "%s: particles on %.2f%% of it" % [definition.id, 100.0 * bright / count])
	var dark: int = 0
	var covered: int = 0
	var to_world: Transform2D = (_player.get_canvas_transform().affine_inverse()
		* Transform2D().scaled(root.get_visible_rect().size / Vector2(after.get_size())))
	# Without the interface at the top and the bottom.
	for y: int in range(after.get_height() * 2 / 5, after.get_height() * 3 / 4, 2):
		for x: int in range(0, after.get_width(), 2):
			# Not the edge of a tile, which is rounded.
			var is_dark: bool = Grid.DIRECTIONS.all(func(side: Vector2i) -> bool:
				return not _simulation.exploration.is_explored(
					Vector2i((Grid.screen_to_grid(to_world * Vector2(x, y)) + Vector2(side) * 0.1).floor())))
			# Trees at the edge stand on explored land, but reach over it.
			if is_dark and before.get_pixel(x, y).is_equal_approx(FogView.COLOR):
				dark += 1
				covered += int(not after.get_pixel(x, y).is_equal_approx(FogView.COLOR))
	_expect(dark > 2000 and covered == 0, "%s: covers %d of %d pixels of unexplored land" % [definition.id, covered, dark])


func _save_picture(folder: String, picture: String) -> void:
	if not folder.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join("%s.png" % picture))


func _create() -> Simulation:
	var simulation := Simulation.new(WorldData.new())
	simulation.exploration.reveal(Vector2i(64, 64), 60)
	simulation.free_building = true
	return simulation


func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	for covered: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, BuildingCatalog.find(id).footprint)):
		simulation.gatherables.clear(covered)
	var building: PlacedBuilding = simulation.buildings.place(BuildingCatalog.find(id), tile, 0)
	return simulation.machines.get(building.id)


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _set_next(weather: Weather, id: StringName, start: int, length: int) -> void:
	weather.next.definition = WeatherCatalog.find(id)
	weather.next.start = start
	weather.next.length = length


func _plan(simulation: Simulation, id: StringName, start: int, length: int) -> void:
	if not simulation.weather.is_on:
		simulation.turn_on_weather()
	_set_next(simulation.weather, id, start, length)


## Starts it with the next tick, which is not run here.
func _begin(simulation: Simulation, id: StringName, length: int = 3000) -> void:
	_plan(simulation, id, simulation.clock.ticks, length)
	simulation.weather.tick(simulation.clock.ticks, simulation.get_region())


func _end(simulation: Simulation) -> void:
	simulation.weather.current = null
	simulation.weather.changed.emit()
