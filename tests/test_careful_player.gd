extends PlayerBot
## Plays five days with simulated keys and mouse. The player builds a campfire and
## a Water Collector and looks after themselves, and must never come close to
## dying. Then a careless player must see every warning in time. Run with
## --fixed-fps 60.

const HOME := Vector2i(64, 64)
const CAMPFIRE := Vector2i(66, 64)
const COLLECTOR := Vector2i(62, 64)
const DAYS := 5

var _lowest: Dictionary[Survival.Need, float] = {}
var _deaths: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 3000
	await _start_game()
	_simulation.player_died.connect(_count_death.unbind(2))
	physics_frame.connect(_measure)
	await _play_carefully()
	physics_frame.disconnect(_measure)
	print("      lowest in %d days: %s" % [DAYS, _lowest])
	_expect(_deaths == 0, "careful player: never dies")
	_expect(_lowest[Survival.Need.HEALTH] >= 75.0, "careful player: health stays above 75")
	for need: Survival.Need in [Survival.Need.FOOD, Survival.Need.WATER, Survival.Need.WARMTH]:
		_expect(_lowest[need] >= 20.0, "careful player: %s stays above 20" % Survival.NAMES[need])
	_main.free()
	await _start_game()
	await _play_carelessly()
	print("%d failures" % _failures)
	quit(_failures)


func _play_carefully(days: int = DAYS) -> void:
	await _gather(&"wood", 30)
	await _gather(&"stone", 5)
	await _gather(&"scrap", 5)
	await _gather(&"food", 6)
	await _walk_to(HOME)
	await _build(&"campfire", CAMPFIRE)
	await _build(&"water_collector", COLLECTOR)
	_report("campfire and Water Collector built")
	while _simulation.clock.get_day() <= days and _is_in_time():
		if not _simulation.clock.is_night() and not _is_cold_in(600) and _simulation.clock.get_ticks_until_night() > 1200:
			if _simulation.player_inventory.get_count(&"food") < 4:
				await _gather(&"food", 7)
			# Enough for the cold snap and the night after it.
			var wood: int = 15 if _is_cold_in(6000) else 5
			if _simulation.player_inventory.get_count(&"wood") < wood:
				await _gather(&"wood", wood + 5)
			await _walk_to(HOME)
		if _simulation.player_inventory.get_count(&"water") < 3 and _machine(COLLECTOR).output.get_total() > 0:
			await _take(COLLECTOR, &"water")
		# Four wood last through the night.
		var is_evening: bool = _simulation.clock.get_ticks_until_night() < 300
		if (is_evening or _is_cold_in(600)) and _machine(CAMPFIRE).input.get_total() < 4:
			await _insert(CAMPFIRE, &"wood")
		await _look_after_player()
		# Nothing to do for ten game seconds.
		await _press(KEY_T)
		await _wait(60)
		await _press(KEY_T)


## Whether a cold snap goes on, or the clock shows that one comes within this time.
func _is_cold_in(ticks: int) -> bool:
	var weather: Weather = _simulation.weather
	var forecast: Weather.Event = weather.get_forecast(_simulation.clock.ticks)
	return weather.is_cold() or (
		forecast != null and forecast.definition.is_cold and forecast.start - _simulation.clock.ticks <= ticks
	)


func _play_carelessly() -> void:
	_deaths = 0
	_simulation.player_died.connect(_count_death.unbind(2))
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var texts: Array[String] = []
	var harm_text_index: int = -1
	await _press(KEY_T)
	while _deaths == 0 and _is_in_time():
		await _wait(1)
		var text: String = bar._warning.text if bar._warning.visible else ""
		if not text.is_empty() and (texts.is_empty() or texts.back() != text):
			texts.append(text)
			_report(text)
		if harm_text_index < 0 and _simulation.survival.get_value(Survival.Need.HEALTH) < 100.0:
			harm_text_index = texts.size()
	await _press(KEY_T)
	_expect(texts.size() >= 4 and texts[0] == SurvivalPanel.NIGHT_NOTICE, "careless player: first told about the night")
	_expect(texts.has(SurvivalPanel.WARNINGS[Survival.Need.WATER]), "careless player: warned about water")
	_expect(texts.has(SurvivalPanel.WARNINGS[Survival.Need.WARMTH]), "careless player: warned about cold")
	_expect(harm_text_index >= 3, "careless player: all before losing any health")
	_expect(texts.back().begins_with(SurvivalPanel.LOSING_HEALTH), "careless player: told about losing health")
	while _player.animator.is_collapsing():
		await _wait(1)
	var panel: SurvivalPanel = _main.get_node("Interface/SurvivalPanel")
	_expect(panel._death.visible, "careless player: sees that they died")
	var distance: float = Grid.screen_to_grid(_player.global_position).distance_to(_simulation.player_position)
	_expect(distance < 0.1, "careless player: is back at the start")


func _count_death() -> void:
	_deaths += 1


func _measure() -> void:
	for need: Survival.Need in Survival.NAMES:
		_lowest[need] = minf(_lowest.get(need, 100.0), _simulation.survival.get_value(need))
