class_name Survival
extends RefCounted
## The player's health and needs.

enum Need { HEALTH, FOOD, WATER, WARMTH }

const NAMES: Dictionary[Need, String] = {
	Need.HEALTH: "health", Need.FOOD: "food", Need.WATER: "water", Need.WARMTH: "warmth"
}
## Needs are whole numbers, so that saving never changes them. This many units
## are 100, which divides evenly by all the usual times.
const FULL := 36_000_000
const UNITS := FULL / 100

var settings: SurvivalSettings
## How long warmth lasts compared to normal.
var warmth_time: float = 1.0

var _values: Dictionary[Need, int] = {}
## Ticks for which the player is still well fed.
var _well_fed: int = 0


func _init(p_settings: SurvivalSettings) -> void:
	settings = p_settings
	set_all(100)


## From 0 to 100.
func get_value(need: Need) -> float:
	return float(_values[need]) / UNITS


func set_all(value: int) -> void:
	for need: Need in NAMES:
		_values[need] = value * UNITS


func change(need: Need, amount: float) -> void:
	_values[need] = clampi(_values[need] + roundi(amount * UNITS), 0, FULL)


## After a meal. A second one starts the time again, and doesn't add to it.
func feed_well(seconds: float) -> void:
	_well_fed = maxi(_well_fed, roundi(seconds * Simulation.TICKS_PER_SECOND))


## Game seconds left.
func get_well_fed_seconds() -> float:
	return float(_well_fed) / Simulation.TICKS_PER_SECOND


## How fast the player gathers and walks, compared to normal.
func get_speed() -> float:
	return settings.well_fed_speed if _well_fed > 0 else 1.0


## After dying.
func reset() -> void:
	set_all(settings.respawn_needs)
	_well_fed = 0


## Untreated water costs health, but is never what kills the player.
func change_health_by_item(amount: float) -> void:
	var lowest: int = mini(_values[Need.HEALTH], UNITS)
	change(Need.HEALTH, amount)
	_values[Need.HEALTH] = maxi(_values[Need.HEALTH], lowest)


## Warmth drops while it is cold. The rates are how fast needs drop, compared to
## normal. `harm` is the health lost per second to something near, which also
## stops it from recovering. `recovery_rate` is how fast it recovers otherwise,
## compared to normal.
func tick(
	is_cold: bool, is_warm: bool, is_sleeping: bool, water_rate: float = 1.0, warmth_rate: float = 1.0, harm: float = 0.0,
	recovery_rate: float = 1.0
) -> void:
	_well_fed = maxi(_well_fed - 1, 0)
	var rate: float = settings.sleep_need_rate if is_sleeping else 1.0
	_add_share(Need.FOOD, settings.food_seconds, -rate)
	_add_share(Need.WATER, settings.water_seconds, -rate * water_rate)
	if is_cold and not is_warm:
		_add_share(Need.WARMTH, settings.warmth_seconds * warmth_time, -rate * warmth_rate)
	else:
		_add_share(Need.WARMTH, settings.warmth_recovery_seconds, 1.0)
	if is_losing_health():
		_add_share(Need.HEALTH, settings.health_seconds, -1.0)
	if harm > 0.0:
		change(Need.HEALTH, -harm / Simulation.TICKS_PER_SECOND)
	elif not is_losing_health() and _get_lowest_need_value() > settings.recover_above * UNITS:
		_add_share(Need.HEALTH, settings.health_recovery_seconds, recovery_rate)


func is_dead() -> bool:
	return _values[Need.HEALTH] == 0


func is_losing_health() -> bool:
	return _get_lowest_need_value() == 0


func is_low(need: Need) -> bool:
	return _values[need] <= settings.warning_at * UNITS


## The need to warn about first, or -1 if all is well. Health comes last,
## because the other needs are what can be done about it.
func get_warning() -> int:
	var worst: int = -1
	for need: Need in [Need.FOOD, Need.WATER, Need.WARMTH]:
		if is_low(need) and (worst < 0 or _values[need] < _values[worst]):
			worst = need
	if worst < 0 and is_low(Need.HEALTH):
		return Need.HEALTH
	return worst


func copy_from(other: Survival) -> void:
	_values = other._values.duplicate()
	_well_fed = other._well_fed


func to_dictionary() -> Dictionary:
	var saved: Dictionary = {}
	for need: Need in NAMES:
		saved[NAMES[need]] = _values[need]
	saved["well_fed"] = _well_fed
	return saved


## Returns false if the saved values are invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	for need: Need in NAMES:
		var value: Variant = saved.get(NAMES[need])
		if not JsonValues.is_whole_number(value) or value < 0 or value > FULL:
			return false
		_values[need] = int(value)
	# Missing in saves from before version 29.
	var saved_well_fed: Variant = saved.get("well_fed", 0.0)
	if not JsonValues.is_whole_number(saved_well_fed) or saved_well_fed < 0:
		return false
	_well_fed = int(saved_well_fed)
	return not is_dead()


func _get_lowest_need_value() -> int:
	return mini(mini(_values[Need.FOOD], _values[Need.WATER]), _values[Need.WARMTH])


## Changes a need by one tick's share of a full change that takes `seconds`.
func _add_share(need: Need, seconds: float, rate: float) -> void:
	var units: int = roundi(FULL * rate / (seconds * Simulation.TICKS_PER_SECOND))
	_values[need] = clampi(_values[need] + units, 0, FULL)
