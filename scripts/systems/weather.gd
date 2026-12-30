class_name Weather
extends RefCounted
## The weather, which is the same everywhere, and the forecast. A seed decides
## what comes when. Nothing ever comes in games without weather.

## The next event is one day away, or about to start.
signal warned(event: Event, is_soon: bool)
## An event started or ended, or a game was loaded.
signal changed

## Parts of an event that pass per tick, or fewer where it takes longer.
const PARTS_PER_TICK := 60


class Event:
	var definition: WeatherDefinition
	## The tick of the clock at which it starts.
	var start: int
	## In ticks, where it takes its normal time.
	var length: int
	var parts_done: int = 0

	func get_parts_left() -> int:
		return length * PARTS_PER_TICK - parts_done


var settings: WeatherSettings = load("res://data/weather.tres")
var is_on: bool = false
## What is going on now, or null.
var current: Event = null
## Always known in games with weather, but only shown once it is in the forecast.
var next: Event = null

var _seed: int = 0
## How many events were planned so far.
var _count: int = 0


## `day_ticks` is the length of a whole day.
func turn_on(weather_seed: int, day_ticks: int) -> void:
	is_on = true
	_seed = weather_seed
	current = null
	_count = 0
	next = null
	next = _plan((settings.first_day - 1) * day_ticks, 0.0, float(day_ticks) / Simulation.TICKS_PER_SECOND)


## `now` is the tick of the clock, and `region` where the player is.
func tick(now: int, region: RegionDefinition) -> void:
	if not is_on:
		return
	if current != null:
		current.parts_done += get_parts_per_tick(region)
		if current.get_parts_left() <= 0:
			current = null
			changed.emit()
	var ticks_left: int = next.start - now
	if ticks_left == _to_ticks(settings.forecast_seconds):
		warned.emit(next, false)
	elif ticks_left == _to_ticks(settings.notice_seconds):
		warned.emit(next, true)
	elif ticks_left <= 0:
		current = next
		next = _plan(now, settings.shortest_gap, settings.longest_gap)
		changed.emit()


func get_parts_per_tick(region: RegionDefinition) -> int:
	return roundi(PARTS_PER_TICK / region.longer_weather.get(current.definition.id, 1.0))


## How long the current event still lasts if the player stays in a region.
func get_seconds_left(region: RegionDefinition) -> float:
	return float(current.get_parts_left()) / get_parts_per_tick(region) / Simulation.TICKS_PER_SECOND


## The next event if it is near enough to be known, or else null.
func get_forecast(now: int) -> Event:
	return next if is_on and next.start - now <= _to_ticks(settings.forecast_seconds) else null


func get_solar_share() -> float:
	return current.definition.solar_share if current != null else 1.0


func get_water_rate() -> float:
	return current.definition.water_rate if current != null else 1.0


func get_warmth_rate() -> float:
	return current.definition.warmth_rate if current != null else 1.0


func get_rain_rate() -> float:
	return current.definition.rain_rate if current != null else 1.0


func is_cold() -> bool:
	return current != null and current.definition.is_cold


func copy_from(other: Weather) -> void:
	is_on = other.is_on
	current = other.current
	next = other.next
	_seed = other._seed
	_count = other._count
	changed.emit()


## Null in games without weather.
func to_value() -> Variant:
	if not is_on:
		return null
	return {"seed": _seed, "count": _count, "current": _save(current), "next": _save(next)}


## Returns false if the saved weather is invalid.
func read(saved: Variant) -> bool:
	is_on = saved != null
	current = null
	next = null
	if is_on:
		if not saved is Dictionary or not saved.has("current"):
			return false
		if not JsonValues.is_whole_number(saved.get("seed")) or not JsonValues.is_whole_number(saved.get("count")):
			return false
		_seed = int(saved["seed"])
		_count = int(saved["count"])
		next = _read_event(saved.get("next"))
		if saved["current"] != null:
			current = _read_event(saved["current"])
		if next == null or (current == null and saved["current"] != null):
			return false
	changed.emit()
	return true


## An event of another kind than the one before, some seconds after `from`.
func _plan(from: int, shortest: float, longest: float) -> Event:
	var random := RandomNumberGenerator.new()
	random.seed = hash([_seed, _count])
	_count += 1
	var kinds: Array[WeatherDefinition] = WeatherCatalog.get_all().filter(
		func(kind: WeatherDefinition) -> bool: return next == null or kind != next.definition
	)
	var event := Event.new()
	event.definition = kinds[random.randi_range(0, kinds.size() - 1)]
	event.start = from + random.randi_range(_to_ticks(shortest), _to_ticks(longest))
	event.length = random.randi_range(_to_ticks(settings.shortest_event), _to_ticks(settings.longest_event))
	return event


static func _to_ticks(seconds: float) -> int:
	return roundi(seconds * Simulation.TICKS_PER_SECOND)


static func _save(event: Event) -> Variant:
	if event == null:
		return null
	return {
		"weather": String(event.definition.id), "start": event.start, "length": event.length, "done": event.parts_done
	}


## Null if the saved event is invalid.
static func _read_event(saved: Variant) -> Event:
	if not saved is Dictionary or not saved.get("weather") is String:
		return null
	for key: String in ["start", "length", "done"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0:
			return null
	var event := Event.new()
	event.definition = WeatherCatalog.find(StringName(saved["weather"]))
	event.start = int(saved["start"])
	event.length = int(saved["length"])
	event.parts_done = int(saved["done"])
	return event if event.definition != null and event.get_parts_left() > 0 else null
