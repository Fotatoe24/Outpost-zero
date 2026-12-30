extends "res://tests/test_careful_player.gd"
## Plays nine days with weather, like a player who follows the warnings: at
## home by the campfire in a cold snap. Health must never drop below 40. Run with
## --fixed-fps 60.

## Every weather comes in these days with this seed.
const SEED := 1
const WEATHER_DAYS := 9

var _seen: Dictionary[StringName, bool] = {}


func _run() -> void:
	_time_limit_seconds = 8000
	await _start_game()
	_simulation.weather.turn_on(SEED, _simulation.clock.get_day_ticks())
	_simulation.weather.changed.connect(_note_weather)
	_simulation.player_died.connect(_count_death.unbind(2))
	physics_frame.connect(_measure)
	await _play_carefully(WEATHER_DAYS)
	print("      lowest in %d days: %s" % [WEATHER_DAYS, _lowest])
	_expect(_simulation.clock.get_day() > WEATHER_DAYS, "played %d days" % WEATHER_DAYS)
	_expect(_seen.size() == WeatherCatalog.get_all().size(), "saw every weather: %s" % [_seen.keys()])
	_expect(_deaths == 0, "never dies")
	_expect(_lowest[Survival.Need.HEALTH] >= 40.0, "health never drops below 40")
	print("%d failures" % _failures)
	quit(_failures)


func _note_weather() -> void:
	var current: Weather.Event = _simulation.weather.current
	if current != null:
		_seen[current.definition.id] = true
	_report(current.definition.display_name if current != null else "weather is over")
