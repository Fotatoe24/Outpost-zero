class_name Research
extends RefCounted
## Which technologies are researched, which one is being worked on, and what each
## has received so far. Belongs to the player, not to the Research Station.

## Another technology was chosen, one was finished, or a save was loaded.
signal changed
signal finished(technology: TechnologyDefinition)

enum State { LOCKED, AVAILABLE, IN_PROGRESS, DONE }

## Null if none is chosen.
var current: TechnologyDefinition
## For testing. Technologies need no items then.
var needs_no_items: bool = false

## Effects of everything researched, multiplied.
var hand_speed: float = 1.0
var walk_speed: float = 1.0
var warmth_time: float = 1.0
var machine_speed: float = 1.0

## Technology ID -> items received. Emptied when it is finished.
var _items: Dictionary[StringName, Inventory] = {}
## Technology ID -> ticks worked.
var _ticks: Dictionary[StringName, int] = {}
var _done: Dictionary[StringName, bool] = {}


func _init() -> void:
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		_items[technology.id] = Inventory.new(Inventory.UNLIMITED, technology.cost)
		_ticks[technology.id] = 0


func get_state(technology: TechnologyDefinition) -> State:
	if is_done(technology):
		return State.DONE
	if technology == current:
		return State.IN_PROGRESS
	return State.AVAILABLE if _has_required(technology) else State.LOCKED


func is_done(technology: TechnologyDefinition) -> bool:
	return _done.has(technology.id)


## What a technology has received. Holds at most its cost.
func get_items(technology: TechnologyDefinition) -> Inventory:
	return _items[technology.id]


func get_ticks(technology: TechnologyDefinition) -> int:
	return _ticks[technology.id]


static func get_duration(technology: TechnologyDefinition) -> int:
	return maxi(1, roundi(technology.seconds * Simulation.TICKS_PER_SECOND))


## Whether anything has been done for a technology that isn't finished.
func is_started(technology: TechnologyDefinition) -> bool:
	return get_ticks(technology) > 0 or get_items(technology).get_total() > 0


## Item ID -> amount a technology still needs. Not affected by needs_no_items.
func get_missing_items(technology: TechnologyDefinition) -> Dictionary[StringName, int]:
	var missing: Dictionary[StringName, int] = {}
	for item_id: StringName in technology.cost:
		var amount: int = technology.cost[item_id] - get_items(technology).get_count(item_id)
		if amount > 0:
			missing[item_id] = amount
	return missing


## Whether the current technology has everything but time.
func is_ready() -> bool:
	return current != null and (needs_no_items or get_missing_items(current).is_empty())


## Returns false if the technology can't be researched now. The one worked on
## before keeps its items and progress.
func choose(technology: TechnologyDefinition) -> bool:
	if get_state(technology) != State.AVAILABLE:
		return false
	current = technology
	changed.emit()
	return true


## Works one tick on the current technology. Returns whether that finished it.
func work() -> bool:
	_ticks[current.id] += 1
	if _ticks[current.id] < get_duration(current):
		return false
	var technology: TechnologyDefinition = current
	mark_researched(technology)
	finished.emit(technology)
	return true


## Counts a technology as researched without announcing it as finished.
func mark_researched(technology: TechnologyDefinition) -> void:
	_done[technology.id] = true
	_ticks[technology.id] = 0
	_items[technology.id].clear()
	if current == technology:
		current = null
	_update_effects()
	changed.emit()


## What the products of a type of building are multiplied by.
func get_output_factor(building_id: StringName) -> int:
	var factor: int = 1
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if is_done(technology):
			factor *= technology.output_factors.get(building_id, 1)
	return factor


func copy_from(other: Research) -> void:
	current = other.current
	_done = other._done.duplicate()
	_ticks = other._ticks.duplicate()
	for id: StringName in _items:
		_items[id].copy_from(other._items[id])
	_update_effects()
	changed.emit()


func to_dictionary() -> Dictionary:
	var done: Array[String] = []
	var started: Dictionary = {}
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if is_done(technology):
			done.append(String(technology.id))
		elif is_started(technology):
			started[String(technology.id)] = {
				"items": get_items(technology).to_dictionary(), "ticks": get_ticks(technology)
			}
	return {
		"done": done,
		"started": started,
		"current": String(current.id) if current != null else "",
	}


## Returns false if the saved values are invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("done") is Array:
		return false
	if not saved.get("started") is Dictionary or not saved.get("current") is String:
		return false
	for id: Variant in saved["done"]:
		var technology: TechnologyDefinition = TechnologyCatalog.find(id) if id is String else null
		if technology == null:
			return false
		mark_researched(technology)
	for id: Variant in saved["started"]:
		var technology: TechnologyDefinition = TechnologyCatalog.find(id) if id is String else null
		var entry: Variant = saved["started"][id]
		if technology == null or is_done(technology) or not entry is Dictionary:
			return false
		if not JsonValues.is_whole_number(entry.get("ticks")) or entry["ticks"] < 0:
			return false
		if not get_items(technology).read(entry.get("items")):
			return false
		# Clamped, so making a technology faster never breaks saves.
		_ticks[technology.id] = mini(int(entry["ticks"]), get_duration(technology) - 1)
	if not String(saved["current"]).is_empty():
		var technology: TechnologyDefinition = TechnologyCatalog.find(saved["current"])
		if technology == null or get_state(technology) != State.AVAILABLE:
			return false
		current = technology
	_update_effects()
	return true


func _has_required(technology: TechnologyDefinition) -> bool:
	if technology.requires_all:
		return TechnologyCatalog.get_all().all(
			func(other: TechnologyDefinition) -> bool: return other == technology or is_done(other)
		)
	return technology.requires.all(func(id: StringName) -> bool: return _done.has(id))


func _update_effects() -> void:
	hand_speed = 1.0
	walk_speed = 1.0
	warmth_time = 1.0
	machine_speed = 1.0
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if is_done(technology):
			hand_speed *= technology.hand_speed
			walk_speed *= technology.walk_speed
			warmth_time *= technology.warmth_time
			machine_speed *= technology.machine_speed
