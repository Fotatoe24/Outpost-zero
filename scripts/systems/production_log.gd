class_name ProductionLog
extends RefCounted
## How many of each item all machines made in the last ten minutes of game time,
## also those that were removed since.

## The time is split into steps of this many seconds.
const STEP_SECONDS := 10
const STEPS := 60
const STEP_TICKS := STEP_SECONDS * Simulation.TICKS_PER_SECOND

## Ticks done in the current step.
var _ticks: int = 0
var _current: Dictionary[StringName, int] = {}
## Item ID -> amount in each complete step, oldest first. Items that weren't made
## in that time are left out.
var _series: Dictionary[StringName, PackedInt32Array] = {}


func record(item_id: StringName, amount: int) -> void:
	_current[item_id] = _current.get(item_id, 0) + amount


func tick() -> void:
	_ticks += 1
	if _ticks == STEP_TICKS:
		_ticks = 0
		_finish_step()


## Empty if none was made.
func get_series(item_id: StringName) -> PackedInt32Array:
	return _series.get(item_id, PackedInt32Array())


static func get_per_minute(amount: int) -> float:
	return amount * 60.0 / STEP_SECONDS


func copy_from(other: ProductionLog) -> void:
	_ticks = other._ticks
	_current = other._current
	_series = other._series


func to_dictionary() -> Dictionary:
	var current: Dictionary = {}
	for item_id: StringName in _current:
		current[String(item_id)] = _current[item_id]
	var series: Dictionary = {}
	for item_id: StringName in _series:
		series[String(item_id)] = Array(_series[item_id])
	return {"ticks": _ticks, "current": current, "series": series}


## Fills a new log with saved values. Null means that nothing is known. Returns
## false if they are invalid.
func read(saved: Variant) -> bool:
	if saved == null:
		return true
	if not saved is Dictionary or not _is_count(saved.get("ticks")) or saved["ticks"] >= STEP_TICKS:
		return false
	if not saved.get("current") is Dictionary or not saved.get("series") is Dictionary:
		return false
	_ticks = int(saved["ticks"])
	for key: Variant in saved["current"]:
		if not _is_item(key) or not _is_count(saved["current"][key]):
			return false
		_current[StringName(key)] = int(saved["current"][key])
	for key: Variant in saved["series"]:
		var amounts: Variant = saved["series"][key]
		if not _is_item(key) or not amounts is Array or amounts.size() != STEPS or not amounts.all(_is_count):
			return false
		_series[StringName(key)] = PackedInt32Array(amounts)
	return true


func _finish_step() -> void:
	for item_id: StringName in _current:
		if not _series.has(item_id):
			var empty := PackedInt32Array()
			empty.resize(STEPS)
			_series[item_id] = empty
	for item_id: StringName in _series.keys():
		var amounts: PackedInt32Array = _series[item_id]
		amounts.remove_at(0)
		amounts.append(_current.get(item_id, 0))
		if amounts.count(0) == STEPS:
			_series.erase(item_id)
		else:
			_series[item_id] = amounts
	_current.clear()


func _is_item(key: Variant) -> bool:
	return key is String and ItemCatalog.find(key) != null


func _is_count(value: Variant) -> bool:
	return JsonValues.is_whole_number(value) and value >= 0 and value <= 1_000_000
