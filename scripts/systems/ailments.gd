class_name Ailments
extends RefCounted
## What is wrong with the player besides their needs: how much radiation they
## have taken, and whether they are injured.

## A big hit injured the player.
signal injured
## Radiation has gone above AilmentSettings.irradiated_above.
signal irradiated

## Whole numbers, so that saving never changes them, as in Survival.
const FULL := Survival.FULL
const UNITS := Survival.UNITS

var settings: AilmentSettings = load("res://data/ailments.tres")
## Whether the player has ever been in radiation.
var was_exposed: bool = false
var is_injured: bool = false

var _radiation: int = 0
## Health lost since the last pause, and ticks since the last hit.
var _recent_harm: int = 0
var _calm_ticks: int = 0


## `rate` is the radiation per second that gets through to the player, and `harm`
## the health they lose in this tick to something that hurts.
func tick(rate: float, harm: float) -> void:
	var was_irradiated: bool = is_irradiated()
	if rate > 0.0:
		was_exposed = true
		_change(roundi(rate * UNITS / Simulation.TICKS_PER_SECOND))
	else:
		_change(-roundi(FULL / (settings.fall_seconds * Simulation.TICKS_PER_SECOND)))
	if is_irradiated() and not was_irradiated:
		irradiated.emit()
	_count_harm(harm)


## From 0 to 100.
func get_radiation() -> float:
	return float(_radiation) / UNITS


func is_irradiated() -> bool:
	return _radiation > settings.irradiated_above * UNITS


## Whether radiation is draining health.
func is_critical() -> bool:
	return _radiation == FULL


## Health lost per second to radiation.
func get_harm() -> float:
	return 100.0 / settings.health_seconds if is_critical() else 0.0


## How fast health recovers, compared to normal.
func get_recovery_rate() -> float:
	return settings.irradiated_recovery if is_irradiated() else 1.0


func get_walk_share() -> float:
	return settings.injured_walk if is_injured else 1.0


## Whether an item would help now.
func can_treat(item: ItemDefinition) -> bool:
	if item.cures_injury and is_injured:
		return true
	return item.radiation_change < 0.0 and _radiation >= settings.treat_from * UNITS


func treat(item: ItemDefinition) -> void:
	if item.cures_injury:
		is_injured = false
		_recent_harm = 0
	_change(roundi(item.radiation_change * UNITS))


## After dying.
func clear() -> void:
	is_injured = false
	_radiation = 0
	_recent_harm = 0
	_calm_ticks = 0


func copy_from(other: Ailments) -> void:
	was_exposed = other.was_exposed
	is_injured = other.is_injured
	_radiation = other._radiation
	_recent_harm = other._recent_harm
	_calm_ticks = other._calm_ticks


func to_dictionary() -> Dictionary:
	return {
		"radiation": _radiation, "was_exposed": was_exposed, "is_injured": is_injured,
		"recent_harm": _recent_harm, "calm_ticks": _calm_ticks,
	}


## Returns false if the saved values are invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("was_exposed") is bool or not saved.get("is_injured") is bool:
		return false
	for key: String in ["radiation", "recent_harm", "calm_ticks"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0 or saved[key] > FULL:
			return false
	was_exposed = saved["was_exposed"]
	is_injured = saved["is_injured"]
	_radiation = int(saved["radiation"])
	_recent_harm = int(saved["recent_harm"])
	_calm_ticks = int(saved["calm_ticks"])
	return true


func _change(units: int) -> void:
	_radiation = clampi(_radiation + units, 0, FULL)


## One big hit, or many small ones without a pause.
func _count_harm(harm: float) -> void:
	if harm > 0.0:
		_calm_ticks = 0
		_recent_harm = mini(_recent_harm + roundi(harm * UNITS), FULL)
		if not is_injured and _recent_harm >= settings.injury_health * UNITS:
			is_injured = true
			injured.emit()
	elif _recent_harm > 0:
		_calm_ticks += 1
		if _calm_ticks >= settings.pause_seconds * Simulation.TICKS_PER_SECOND:
			_recent_harm = 0
			_calm_ticks = 0
