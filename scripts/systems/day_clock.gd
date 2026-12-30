class_name DayClock
extends RefCounted
## Counts game time as days, each with a day and then a night.

const HOURS_PER_DAY := 24
## Hour at which each day starts.
const FIRST_HOUR := 6

## Ticks since the start of day 1.
var ticks: int = 0

var _day_ticks: int
var _night_ticks: int
var _fade_ticks: int


func _init(settings: SurvivalSettings) -> void:
	_day_ticks = roundi(settings.day_seconds * Simulation.TICKS_PER_SECOND)
	_night_ticks = roundi(settings.night_seconds * Simulation.TICKS_PER_SECOND)
	_fade_ticks = maxi(1, roundi(settings.fade_seconds * Simulation.TICKS_PER_SECOND))


## Starts at 1.
func get_day() -> int:
	return get_day_at(ticks)


func get_day_at(tick: int) -> int:
	return tick / get_day_ticks() + 1


## The length of a day and its night.
func get_day_ticks() -> int:
	return _day_ticks + _night_ticks


func is_night() -> bool:
	return _get_time() >= _day_ticks


## Whether the night or the morning began with this tick.
func is_nightfall() -> bool:
	return _get_time() == _day_ticks


func is_morning() -> bool:
	return _get_time() == 0


func get_ticks_until_night() -> int:
	return maxi(_day_ticks - _get_time(), 0)


## 0 by day, 1 at night, and in between while the light changes.
func get_darkness() -> float:
	var time: int = _get_time()
	if is_night():
		return smoothstep(0.0, 1.0, float(get_day_ticks() - time) / _fade_ticks)
	return smoothstep(0.0, 1.0, 1.0 - float(_day_ticks - time) / _fade_ticks)


## Time of day such as "06:00".
func get_time_text() -> String:
	return get_time_text_at(ticks)


func get_time_text_at(tick: int) -> String:
	var minutes: int = tick % get_day_ticks() * HOURS_PER_DAY * 60 / get_day_ticks() + FIRST_HOUR * 60
	return "%02d:%02d" % [minutes / 60 % HOURS_PER_DAY, minutes % 60]


func _get_time() -> int:
	return ticks % get_day_ticks()
