class_name RateHistory
extends RefCounted
## Totals per key over the last 60 seconds of game time.
##
## Amounts are collected per second. Only complete seconds count towards the
## totals, so a steady machine always shows the same rate.

const WINDOW_SECONDS := 60

## Complete seconds measured so far, at most WINDOW_SECONDS.
var seconds: int = 0

## Key -> amount in each second. All keys share the same slots.
var _series: Dictionary[StringName, PackedInt32Array] = {}
var _totals: Dictionary[StringName, int] = {}
## Amounts of the second in progress.
var _current: Dictionary[StringName, int] = {}
## The slot to fill next, which holds the oldest second.
var _slot: int = 0


func record(key: StringName, amount: int) -> void:
	_current[key] = _current.get(key, 0) + amount


func get_total(key: StringName) -> int:
	return _totals.get(key, 0)


## Whether anything was recorded, including in the second in progress.
func has_any(key: StringName) -> bool:
	return get_total(key) > 0 or _current.has(key)


## Gives a new key the same history as another one.
func copy_series(from: StringName, to: StringName) -> void:
	if _series.has(from):
		_series[to] = _series[from].duplicate()
		_totals[to] = _totals[from]
	if _current.has(from):
		_current[to] = _current[from]


func is_complete() -> bool:
	return seconds == WINDOW_SECONDS


func finish_second() -> void:
	for key: StringName in _current:
		if not _series.has(key):
			var empty := PackedInt32Array()
			empty.resize(WINDOW_SECONDS)
			_series[key] = empty
	for key: StringName in _series:
		var amount: int = _current.get(key, 0)
		_totals[key] = get_total(key) + amount - _series[key][_slot]
		_series[key][_slot] = amount
	_current.clear()
	_slot = (_slot + 1) % WINDOW_SECONDS
	seconds = mini(seconds + 1, WINDOW_SECONDS)


## Each series is saved oldest first, as pairs of amount and repeat count.
func to_dictionary() -> Dictionary:
	var series: Dictionary = {}
	for key: StringName in _series:
		if get_total(key) == 0:
			continue
		var pairs: Array[int] = []
		for offset: int in WINDOW_SECONDS:
			var amount: int = _series[key][(_slot + offset) % WINDOW_SECONDS]
			if not pairs.is_empty() and pairs[-2] == amount:
				pairs[-1] += 1
			else:
				pairs.append_array([amount, 1])
		series[String(key)] = pairs
	var current: Dictionary = {}
	for key: StringName in _current:
		current[String(key)] = _current[key]
	return {"seconds": seconds, "series": series, "current": current}


## Fills a new history with saved values. Returns false if they are invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	var saved_seconds: Variant = saved.get("seconds")
	if not _is_count(saved_seconds) or saved_seconds > WINDOW_SECONDS:
		return false
	if not saved.get("series") is Dictionary or not saved.get("current") is Dictionary:
		return false
	seconds = int(saved_seconds)
	for key: Variant in saved["current"]:
		if not key is String or not _is_count(saved["current"][key]):
			return false
		_current[StringName(key)] = int(saved["current"][key])
	for key: Variant in saved["series"]:
		if not key is String or not _read_series(StringName(key), saved["series"][key]):
			return false
	return true


func _read_series(key: StringName, pairs: Variant) -> bool:
	if not pairs is Array or pairs.size() % 2 != 0:
		return false
	var amounts := PackedInt32Array()
	var total: int = 0
	for index: int in range(0, pairs.size(), 2):
		var amount: Variant = pairs[index]
		var repeats: Variant = pairs[index + 1]
		if not _is_count(amount) or not _is_count(repeats) or amounts.size() + repeats > WINDOW_SECONDS:
			return false
		for repeat: int in int(repeats):
			amounts.append(int(amount))
		total += int(amount) * int(repeats)
	if amounts.size() != WINDOW_SECONDS:
		return false
	_series[key] = amounts
	_totals[key] = total
	return true


func _is_count(value: Variant) -> bool:
	return JsonValues.is_whole_number(value) and value >= 0 and value <= 1_000_000
