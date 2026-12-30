class_name Story
extends RefCounted
## Which parts of the story the player has found, and what has happened that they
## tell about. Doesn't know whether the player wants to see any of it.

## A main log was found.
signal log_found(log: StoryText)
signal note_found(note: StoryText)
## The radio says something. `clarity` is above 0, and 1 without disturbance.
signal line_spoken(text: String, clarity: float)

## What the simulation reports, besides the counters of ObjectiveProgress and
## get_found_key().
const NIGHT_STARTED := &"night_started"
const DRILL_WORKED := &"drill_worked"
const CONVEYOR_DELIVERED := &"conveyor_delivered"
## By conveyor, with both food and clean water.
const SHELTER_FED := &"shelter_fed"
const TOWER_SEARCHED := &"tower_searched"
const DIED_AFTER_STEEL := &"died_after_steel"
## As many as StorySettings.generators_heard, at once.
const GENERATORS_RUNNING := &"generators_running"
const BEACON_POWERED := &"beacon_powered"
const VISITED_PREFIX := "visited_"

var settings: StorySettings = load("res://data/story.tres")

## IDs of the logs and notes found, in that order.
var _found: Dictionary[StringName, bool] = {}
## What has happened, in that order. Only what some text waits for.
var _events: Dictionary[StringName, bool] = {}
var _known_events: Dictionary[StringName, bool] = {}


func _init() -> void:
	for text: StoryText in settings.entries + settings.radio_lines:
		_known_events[text.event] = true


static func get_visited_key(region_id: StringName) -> StringName:
	return StringName(VISITED_PREFIX + region_id)


static func get_found_key(text_id: StringName) -> StringName:
	return StringName("found_%s" % text_id)


## Call whenever something happens that a text could wait for. Only the first time
## counts.
func happen(event: StringName) -> void:
	if has_happened(event):
		return
	recall(event)
	for line: StoryText in settings.radio_lines:
		if line.event == event:
			line_spoken.emit(line.text, _get_clarity())


## Like happen(), but for what happened long ago, so nothing is said about it.
func recall(event: StringName) -> void:
	if _known_events.has(event):
		_events[event] = true


func has_happened(event: StringName) -> bool:
	return _events.has(event)


## In the order of the data.
func get_known_events() -> Array[StringName]:
	return _known_events.keys()


func is_found(text: StoryText) -> bool:
	return _found.has(text.id)


func get_found_logs() -> Array[StoryText]:
	var logs: Array[StoryText] = settings.logs.filter(is_found)
	if is_found(settings.last_log):
		logs.append(settings.last_log)
	return logs


func get_found_notes() -> Array[StoryText]:
	return settings.notes.filter(is_found)


## Everything one author wrote that the player has: logs, then notes, and what the
## survivor wrote in the order it happened.
func get_journal(author: String) -> Array[StoryText]:
	var texts: Array[StoryText] = get_found_logs()
	texts.append_array(get_found_notes())
	for event: StringName in _events:
		for entry: StoryText in settings.entries:
			if entry.event == event:
				texts.append(entry)
	return texts.filter(func(text: StoryText) -> bool: return text.author == author)


## Gives the next logs, if there are any left, and a note of this kind of ruin.
func search_ruin(kind: RuinDefinition.Kind, log_count: int) -> void:
	for index: int in log_count:
		find_next_log()
	var note: StoryText = _get_next_note(kind)
	if note != null:
		_found[note.id] = true
		note_found.emit(note)


## Like search_ruin(), but for ruins searched long ago.
func recall_ruin(kind: RuinDefinition.Kind, log_count: int) -> void:
	for index: int in log_count:
		var log: StoryText = _get_next_log()
		if log != null:
			_found[log.id] = true
			recall(get_found_key(log.id))
	var note: StoryText = _get_next_note(kind)
	if note != null:
		_found[note.id] = true


## Returns false if the player has all of them.
func find_next_log() -> bool:
	var log: StoryText = _get_next_log()
	if log != null:
		_find_log(log)
	return log != null


func find_last_log() -> void:
	if not is_found(settings.last_log):
		_find_log(settings.last_log)


func copy_from(other: Story) -> void:
	_found = other._found.duplicate()
	_events = other._events.duplicate()


func to_dictionary() -> Dictionary:
	return {"found": _to_names(_found), "events": _to_names(_events)}


## Returns false if the saved values are invalid. Unknown names are left out, so
## changing the story never breaks saves.
func read(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	var known_texts: Dictionary[StringName, bool] = {settings.last_log.id: true}
	for text: StoryText in settings.logs + settings.notes:
		known_texts[text.id] = true
	return _read_names(saved.get("found"), known_texts, _found) and _read_names(saved.get("events"), _known_events, _events)


## Grows with every line that has been on the radio.
func _get_clarity() -> float:
	var spoken: int = 0
	for line: StoryText in settings.radio_lines:
		spoken += int(has_happened(line.event))
	return float(spoken) / settings.radio_lines.size()


func _find_log(log: StoryText) -> void:
	_found[log.id] = true
	happen(get_found_key(log.id))
	log_found.emit(log)


## Null after the last one.
func _get_next_log() -> StoryText:
	for log: StoryText in settings.logs:
		if not is_found(log):
			return log
	return null


## Null if there is none left.
func _get_next_note(kind: RuinDefinition.Kind) -> StoryText:
	for note: StoryText in settings.notes:
		if note.ruin_kind == kind and not is_found(note):
			return note
	return null


static func _to_names(ids: Dictionary[StringName, bool]) -> Array[String]:
	var names: Array[String] = []
	for id: StringName in ids:
		names.append(String(id))
	return names


static func _read_names(names: Variant, known: Dictionary[StringName, bool], into: Dictionary[StringName, bool]) -> bool:
	if not names is Array:
		return false
	into.clear()
	for id: Variant in names:
		if not id is String:
			return false
		if known.has(StringName(id)):
			into[StringName(id)] = true
	return true
