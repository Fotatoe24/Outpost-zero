class_name Worker
extends RefCounted
## One worker: who they are, what they do and where they are. Workers decides
## what happens.

## What `status` can be.
const NO_JOB := &"no_job"
const WALKING := &"walking"
const GOING_HOME := &"going_home"
const SLEEPING := &"sleeping"
const WORKING := &"working"
const HIDING := &"hiding"
const HUNGRY := &"hungry"
const NO_HOME := &"no_home"
const NO_PATH := &"no_path"
const WAITING_FOR_ITEM := &"waiting_for_item"
const NO_ROOM := &"no_room"
const NOT_WANTED := &"not_wanted"
## Statuses that mean something is wrong.
const PROBLEMS: Array[StringName] = [HUNGRY, NO_HOME, NO_PATH, NOT_WANTED]
## Instead of the ID of a building.
const NOWHERE := 0

var person: WorkerPerson
## ID of the shelter with their bed, or NOWHERE.
var home: int = NOWHERE
## Null without one.
var job: WorkerJob
## IDs of the buildings the player chose: the machine, the farm, or where to take
## items from and where to bring them.
var targets: Array[int] = []
## What a hauler carries, and how many of it now.
var item: StringName
var carried: int = 0
## IDs of the farms a farmer looks after, the chosen one first.
var farms: Array[int] = []

## In tiles, now and in the tick before.
var position: Vector2
var last_position: Vector2
## ID of the building they stand beside, or NOWHERE on the way.
var at: int = NOWHERE
## Whether their machines are faster now.
var is_on_duty: bool = false
## Until the next meal, and since one was due.
var meal_ticks: int = 0
var hungry_ticks: int = 0
## What is left of the last better food, for the next times.
var portions: int = 0
var status: StringName = NO_JOB
## ID of the building the status is about.
var place: int = NOWHERE

## None of the rest is saved, because it is found again.
## Where the path leads, and the tiles still to walk.
var heading_to: int = NOWHERE
var path: Array[Vector2i] = []
var has_path: bool = false
var retry_ticks: int = 0
## Spent at the farm or waiting for items.
var wait_ticks: int = 0
## Spent loading or unloading.
var load_ticks: int = 0
## Index of the farm that is next.
var stop: int = 0
## How long they still hide from enemies. Set by Combat.
var flee_ticks: int = 0


func get_tile() -> Vector2i:
	return Vector2i(position.floor())


func is_kind(kind: WorkerJob.Kind) -> bool:
	return job != null and job.kind == kind


func is_moving() -> bool:
	return position != last_position


## Forgets the way, so that it is looked for again.
func lose_path() -> void:
	has_path = false
	path.clear()
	retry_ticks = 0


func to_dictionary() -> Dictionary:
	return {
		"person": String(person.id),
		"home": home,
		"job": String(job.id) if job != null else "",
		"targets": targets,
		"item": String(item),
		"carried": carried,
		"farms": farms,
		"x": position.x,
		"y": position.y,
		"at": at,
		"on_duty": is_on_duty,
		"meal_ticks": meal_ticks,
		"hungry_ticks": hungry_ticks,
		"portions": portions,
	}


## Returns false if the saved values are invalid. Whether the buildings exist is
## up to Workers.
func read(saved: Variant, settings: WorkerSettings) -> bool:
	if not saved is Dictionary:
		return false
	for key: String in ["home", "carried", "at", "meal_ticks", "hungry_ticks"]:
		if not JsonValues.is_whole_number(saved.get(key)) or saved[key] < 0:
			return false
	for key: String in ["person", "job", "item"]:
		if not saved.get(key) is String:
			return false
	if not saved.get("x") is float or not saved.get("y") is float or not saved.get("on_duty") is bool:
		return false
	if not _read_ids(saved.get("targets"), targets) or not _read_ids(saved.get("farms"), farms):
		return false
	person = settings.find_person(saved["person"])
	job = settings.find_job(saved["job"])
	item = StringName(saved["item"])
	if person == null or (job == null and not saved["job"].is_empty()):
		return false
	if not item.is_empty() and ItemCatalog.find(item) == null:
		return false
	home = int(saved["home"])
	carried = int(saved["carried"])
	at = int(saved["at"])
	meal_ticks = int(saved["meal_ticks"])
	hungry_ticks = int(saved["hungry_ticks"])
	# Missing in saves from before version 29.
	var saved_portions: Variant = saved.get("portions", 0.0)
	if not JsonValues.is_whole_number(saved_portions) or saved_portions < 0:
		return false
	portions = int(saved_portions)
	is_on_duty = saved["on_duty"]
	position = Vector2(saved["x"], saved["y"])
	last_position = position
	return carried == 0 or not item.is_empty()


static func _read_ids(saved: Variant, into: Array[int]) -> bool:
	if not saved is Array:
		return false
	for id: Variant in saved:
		if not JsonValues.is_whole_number(id) or into.has(int(id)):
			return false
		into.append(int(id))
	return true
