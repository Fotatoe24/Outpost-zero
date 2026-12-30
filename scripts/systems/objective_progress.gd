class_name ObjectiveProgress
extends RefCounted
## Counts what the player and the factory have done since the start of the game,
## and which objectives that completes. Counters never go down, except those that
## are set. Completed objectives stay completed, so the order doesn't matter.

signal completed(objective: ObjectiveDefinition)
## Everything was replaced by a saved state.
signal replaced

const SURVIVED_NIGHT := &"survived_night"
## Game minutes in a row in which the player ate and drank nothing by hand.
const HANDS_FREE_MINUTES := &"hands_free_minutes"
## Technologies finished in a Research Station.
const RESEARCHED := &"researched"
## A Beacon ran for a whole day.
const CALLED_FOR_HELP := &"called_for_help"
## What items delivered to any kind of generator are counted for.
const GENERATOR := &"generator"
const SHELTER := &"shelter"
const DIED := &"died"
const WORKER_ARRIVED := &"worker_arrived"
## At the same time.
const WORKERS_WITH_JOBS := &"workers_with_jobs"
const SEARCHED_RUIN := &"searched_ruin"
## Axes and pickaxes of any kind.
const MADE_TOOL := &"made_tool"
const REPAIRED_TOOL := &"repaired_tool"
const REPAIRED_PUMP := &"repaired_pump"
## A wreck that got its last missing part.
const REPAIRED_VEHICLE := &"repaired_vehicle"
const DRIVEN_TILES := &"driven_tiles"
const SWITCHED_BY_SENSOR := &"switched_by_sensor"
const MADE_PREFIX := "made_"
const CONVEYED_PREFIX := "conveyed_"
const MINUTE_TICKS := 60 * Simulation.TICKS_PER_SECOND

## Items the player has had at least once.
var seen_items: Dictionary[StringName, bool] = {}
## Whether this game has workers. Set by the simulation.
var has_workers: bool = false
## Whether gear wears down in this game. Set by the simulation.
var has_wear: bool = false
## Whether this world has hospitals and old pumps. Set by the simulation.
var has_places: bool = false
## Whether there are vehicles and wrecks. Set by the simulation.
var has_vehicles: bool = false

var _counts: Dictionary[StringName, int] = {}
## Counter -> tick numbers of what it counted in the last minute. Only for
## counters that a goal needs within a minute.
var _recent: Dictionary[StringName, Array] = {}
var _tick: int = 0
var _done: Dictionary[StringName, bool] = {}


func _init() -> void:
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		for goal: ObjectiveGoal in objective.goals:
			if goal.within_minute:
				_recent[goal.counter] = []


static func get_gathered_key(item_id: StringName) -> StringName:
	return StringName("gathered_%s" % item_id)


static func get_made_key(item_id: StringName) -> StringName:
	return StringName(MADE_PREFIX + item_id)


## For products of which every ingredient came by conveyor.
static func get_conveyor_fed_key(item_id: StringName) -> StringName:
	return StringName("conveyor_fed_%s" % item_id)


static func get_conveyed_key(item_id: StringName, building_id: StringName) -> StringName:
	return StringName(CONVEYED_PREFIX + "%s_to_%s" % [item_id, building_id])


## For items the player put in by hand.
static func get_inserted_key(item_id: StringName, building_id: StringName) -> StringName:
	return StringName("inserted_%s_to_%s" % [item_id, building_id])


static func get_built_key(building_id: StringName) -> StringName:
	return StringName("built_%s" % building_id)


static func get_upgraded_key(building_id: StringName) -> StringName:
	return StringName("upgraded_%s" % building_id)


static func get_researched_key(technology_id: StringName) -> StringName:
	return StringName("researched_%s" % technology_id)


## Counted for every search.
static func get_searched_key(ruin_id: StringName) -> StringName:
	return StringName("searched_%s" % ruin_id)


## `kind` is one of DepositDefinition.counts_as.
static func get_built_on_key(building_id: StringName, kind: StringName) -> StringName:
	return StringName("built_%s_on_%s" % [building_id, kind])


func tick() -> void:
	_tick += 1


func add(counter: StringName, amount: int = 1) -> void:
	_counts[counter] = _counts.get(counter, 0) + amount
	if _recent.has(counter):
		var ticks: Array = _recent[counter]
		for index: int in amount:
			ticks.append(_tick)
		while _tick - ticks[0] >= MINUTE_TICKS:
			ticks.pop_front()
	_announce_reached()


## For counters that can start over.
func set_count(counter: StringName, amount: int) -> void:
	if _counts.get(counter, 0) != amount:
		_counts[counter] = amount
		_announce_reached()


## Those that are possible in this game, in order.
func get_objectives() -> Array[ObjectiveDefinition]:
	return ObjectiveCatalog.get_all().filter(
		func(objective: ObjectiveDefinition) -> bool:
			if objective.needs_places and not has_places:
				return false
			if objective.needs_vehicles and not has_vehicles:
				return false
			return (has_workers or not objective.needs_workers) and (has_wear or not objective.needs_wear)
	)


## The first objective that isn't done, or null after the last one.
func get_current() -> ObjectiveDefinition:
	for objective: ObjectiveDefinition in get_objectives():
		if not is_done(objective):
			return objective
	return null


func is_done(objective: ObjectiveDefinition) -> bool:
	return _done.has(objective.id)


## Whether a counter has ever counted anything.
func has_counted(counter: StringName) -> bool:
	return _counts.get(counter, 0) > 0


func get_count(counter: StringName) -> int:
	return _counts.get(counter, 0)


## Items of every kind that machines have made.
func get_total_made() -> int:
	var total: int = 0
	for counter: StringName in _counts:
		if counter.begins_with(MADE_PREFIX):
			total += _counts[counter]
	return total


## Whether any item was ever delivered by conveyor.
func has_conveyed() -> bool:
	return _counts.keys().any(func(counter: StringName) -> bool: return counter.begins_with(CONVEYED_PREFIX))


## Never more than the goal's amount.
func get_reached(goal: ObjectiveGoal) -> int:
	if not goal.within_minute:
		return mini(_counts.get(goal.counter, 0), goal.amount)
	var recent: int = 0
	for tick_number: int in _recent[goal.counter]:
		recent += int(_tick - tick_number < MINUTE_TICKS)
	return mini(recent, goal.amount)


## For saves that didn't count yet. The counters must hold what can be known.
func complete_from_buildings() -> void:
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		var needed: Array[StringName] = objective.old_save_buildings
		var has_all: bool = needed.all(func(counter: StringName) -> bool: return _counts.has(counter))
		if has_all and not needed.is_empty():
			_done[objective.id] = true


func copy_from(other: ObjectiveProgress) -> void:
	seen_items = other.seen_items
	_counts = other._counts
	_recent = other._recent
	_tick = other._tick
	_done = other._done
	replaced.emit()


func to_dictionary() -> Dictionary:
	var recent: Dictionary = {}
	for counter: StringName in _recent:
		var ages: Array[int] = []
		for tick_number: int in _recent[counter]:
			if _tick - tick_number < MINUTE_TICKS:
				ages.append(_tick - tick_number)
		recent[String(counter)] = ages
	var counts: Dictionary = {}
	for counter: StringName in _counts:
		counts[String(counter)] = _counts[counter]
	return {
		"counts": counts,
		"recent_ages": recent,
		"done": _get_sorted_names(_done),
		"seen_items": _get_sorted_names(seen_items),
	}


## Returns false if the saved values are invalid. Unknown names are allowed, so
## changing the objectives never breaks saves.
func read(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	var counts: Variant = saved.get("counts")
	var recent: Variant = saved.get("recent_ages")
	if not counts is Dictionary or not recent is Dictionary:
		return false
	for counter: Variant in counts:
		if not counter is String or not JsonValues.is_whole_number(counts[counter]) or counts[counter] < 0:
			return false
		_counts[StringName(counter)] = int(counts[counter])
	for counter: Variant in recent:
		if not counter is String or not recent[counter] is Array:
			return false
		var ticks: Array = []
		for age: Variant in recent[counter]:
			if not JsonValues.is_whole_number(age) or age < 0 or age >= MINUTE_TICKS:
				return false
			ticks.append(_tick - int(age))
		ticks.sort()
		if _recent.has(StringName(counter)):
			_recent[StringName(counter)] = ticks
	if not _read_names(saved.get("done"), _done) or not _read_names(saved.get("seen_items"), seen_items):
		return false
	_complete_reached()
	return true


## Sorted, so that equal states are always saved the same.
func _get_sorted_names(names: Dictionary[StringName, bool]) -> Array[String]:
	var sorted_names: Array[String] = []
	for id: StringName in names:
		sorted_names.append(String(id))
	sorted_names.sort()
	return sorted_names


func _read_names(names: Variant, into: Dictionary[StringName, bool]) -> bool:
	if not names is Array:
		return false
	for id: Variant in names:
		if not id is String:
			return false
		into[StringName(id)] = true
	return true


func _announce_reached() -> void:
	for objective: ObjectiveDefinition in _complete_reached():
		completed.emit(objective)


func _complete_reached() -> Array[ObjectiveDefinition]:
	var reached: Array[ObjectiveDefinition] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		if not is_done(objective) and objective.goals.all(_is_reached):
			_done[objective.id] = true
			reached.append(objective)
	return reached


func _is_reached(goal: ObjectiveGoal) -> bool:
	return get_reached(goal) >= goal.amount
