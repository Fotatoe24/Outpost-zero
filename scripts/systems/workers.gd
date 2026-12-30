class_name Workers
extends RefCounted
## The people who came to work here. They live in shelters, walk to their jobs by
## day and use up supplies. Loaded chunks don't matter. Whatever one of them
## carries goes to the player when the job ends, so that no item is ever lost.

signal arrived(worker: Worker)
## They had no meals for too long.
signal left(worker: Worker)
## A meal was due, and there was none.
signal went_hungry(worker: Worker)
## A building of the job was removed.
signal job_lost(worker: Worker, job: WorkerJob)
## Someone came or left, or has another job, or workers were turned on.
signal changed
## A machine has more or less help than before.
signal speed_changed(building_id: int)

## Why a job isn't possible.
const NOT_A_MACHINE := &"not_a_machine"
const HAS_OPERATOR := &"has_operator"
const NOT_A_FARM := &"not_a_farm"
const HAS_FARMER := &"has_farmer"
const NOTHING_TO_TAKE := &"nothing_to_take"
const NOT_ACCEPTED := &"not_accepted"
const SAME_BUILDING := &"same_building"
const TOO_FAR := &"too_far"

var settings: WorkerSettings = load("res://data/workers.tres")
## Off until turn_on().
var is_on: bool = false

var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
var _player_inventory: Inventory
var _clock: DayClock
var _path_finder: PathFinder

var _all: Array[Worker] = []
## Who isn't here, the next one to come first.
var _waiting: Array[WorkerPerson] = []
## When the next one may come.
var _next_arrival: int = 0
## IDs of the buildings with beds.
var _homes: Dictionary[int, bool] = {}
## Building ID -> how much faster it is now, for those with help.
## Of people on roads, compared to normal.
var road_speed: float = 1.0
var _speeds: Dictionary[int, float] = {}
var _are_speeds_outdated: bool = false


func _init(
	buildings: BuildingData, machines: Dictionary[int, MachineState], player_inventory: Inventory, clock: DayClock,
	path_finder: PathFinder
) -> void:
	_buildings = buildings
	_machines = machines
	_player_inventory = player_inventory
	_clock = clock
	_path_finder = path_finder
	_waiting.assign(settings.people)
	_buildings.building_added.connect(_on_building_added)
	_buildings.building_removed.connect(_on_building_removed)


## In a game that is already past the first day, someone may come the next morning.
func turn_on() -> void:
	is_on = true
	_next_arrival = maxi(settings.first_day - 1, _clock.get_day()) * _clock.get_day_ticks()
	changed.emit()


func get_all() -> Array[Worker]:
	return _all


func count_jobs() -> int:
	return _all.reduce(func(count: int, worker: Worker) -> int: return count + int(worker.job != null), 0)


## How much faster a building is with the help it has now.
func get_speed(building_id: int) -> float:
	return _speeds.get(building_id, 1.0)


## The operator or farmer of a building, whether they are there or not. Null if it
## has none.
func get_helper(building_id: int) -> Worker:
	for worker: Worker in _all:
		if not worker.is_kind(WorkerJob.Kind.HAULER) and (worker.targets.has(building_id) or worker.farms.has(building_id)):
			return worker
	return null


## Whether one of them is on a tile.
func is_on_tile(tile: Vector2i) -> bool:
	return _all.any(func(worker: Worker) -> bool: return worker.get_tile() == tile)


## Call in every tick, before the machines work.
func tick() -> void:
	if not is_on:
		return
	_welcome_next()
	for worker: Worker in _all.duplicate():
		worker.last_position = worker.position
		if _eat(worker):
			_tick_worker(worker)
	if _are_speeds_outdated:
		_update_speeds()


## Why a worker can't have a job, or an empty name. `targets` may still lack the
## last one. `item` is only for haulers.
func get_job_problem(worker: Worker, job: WorkerJob, targets: Array[int], item: StringName = &"") -> StringName:
	var first: MachineState = _machines.get(targets[0])
	if job.kind == WorkerJob.Kind.OPERATOR:
		if first == null or not first.can_have_operator():
			return NOT_A_MACHINE
		return HAS_OPERATOR if get_helper(targets[0]) not in [null, worker] else &""
	if job.kind == WorkerJob.Kind.FARMER:
		if first == null or not first.definition.is_farm:
			return NOT_A_FARM
		return HAS_FARMER if get_helper(targets[0]) not in [null, worker] else &""
	if first == null or not (first.is_storage() or first.has_output() and not first.produces.is_empty()):
		return NOTHING_TO_TAKE
	if targets.size() < 2:
		return &""
	if targets[0] == targets[1]:
		return SAME_BUILDING
	if not _machines.has(targets[1]) or not _machines[targets[1]].can_hold(item):
		return NOT_ACCEPTED
	var gap: int = PathFinder.get_gap(first.building.get_footprint(), _machines[targets[1]].building.get_footprint())
	return TOO_FAR if gap > job.reach else &""


## The job must be possible. Null takes the current one away.
func assign(worker: Worker, job: WorkerJob, targets: Array[int] = [], item: StringName = &"") -> void:
	_end_job(worker)
	worker.job = job
	worker.targets = targets.duplicate()
	worker.item = item
	_update_speeds()
	changed.emit()


## What a worker is doing, in words.
func describe_status(worker: Worker) -> String:
	return settings.status_texts[worker.status].format({"place": _get_name(worker.place), "item": _get_item_name(worker.item)})


## What a worker's job is, in words.
func describe_job(worker: Worker) -> String:
	if worker.job == null:
		return settings.no_job_text
	return worker.job.summary.format({
		"place": _get_name(worker.targets[0]), "to": _get_name(worker.targets[-1]),
		"item": _get_item_name(worker.item), "count": maxi(worker.farms.size(), 1),
	})


## Leaves nobody. Call before replacing the buildings.
func clear() -> void:
	_all.clear()
	_waiting.assign(settings.people)
	_update_speeds()


## The buildings must already be the same. Emit `changed` once everything is
## loaded.
func copy_from(other: Workers) -> void:
	is_on = other.is_on
	_all = other._all
	_waiting = other._waiting
	_next_arrival = other._next_arrival
	_update_speeds()


func to_dictionary() -> Dictionary:
	var entries: Array[Dictionary] = []
	for worker: Worker in _all:
		entries.append(worker.to_dictionary())
	var waiting: Array[String] = []
	for person: WorkerPerson in _waiting:
		waiting.append(String(person.id))
	return {"is_on": is_on, "next_arrival": _next_arrival, "waiting": waiting, "workers": entries}


## The buildings must be there already. Returns false if the saved values are
## invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("is_on") is bool:
		return false
	if not JsonValues.is_whole_number(saved.get("next_arrival")) or saved["next_arrival"] < 0:
		return false
	if not saved.get("waiting") is Array or not saved.get("workers") is Array:
		return false
	is_on = saved["is_on"]
	_next_arrival = int(saved["next_arrival"])
	for entry: Variant in saved["workers"]:
		var worker := Worker.new()
		if not worker.read(entry, settings) or not _is_valid(worker):
			return false
		_all.append(worker)
		_waiting.erase(worker.person)
	# Those that the save doesn't know come last.
	var order: Array[WorkerPerson] = []
	for id: Variant in saved["waiting"]:
		var person: WorkerPerson = settings.find_person(id) if id is String else null
		if person == null or not _waiting.has(person):
			return false
		_waiting.erase(person)
		order.append(person)
	order.append_array(_waiting)
	_waiting = order
	_update_speeds()
	return true


## Whether the buildings a saved worker needs are there, and nobody has the same
## place.
func _is_valid(worker: Worker) -> bool:
	if not _buildings.world_data.has_tile(worker.get_tile()):
		return false
	if not _waiting.has(worker.person) or (worker.home != Worker.NOWHERE and not _has_free_bed(worker.home)):
		return false
	if worker.job == null:
		return worker.targets.is_empty() and worker.farms.is_empty() and not worker.is_on_duty and worker.carried == 0
	var is_hauler: bool = worker.is_kind(WorkerJob.Kind.HAULER)
	if worker.targets.size() != (2 if is_hauler else 1) or worker.farms.size() > worker.job.most_buildings:
		return false
	if not worker.targets.all(func(id: int) -> bool: return _machines.has(id)) or not worker.farms.all(func(id: int) -> bool:
		return _machines.has(id) and _machines[id].definition.is_farm and get_helper(id) == null
	):
		return false
	# What a building makes can change, so that doesn't matter for haulers.
	if is_hauler:
		return worker.targets[0] != worker.targets[1] and not worker.item.is_empty()
	return worker.carried == 0 and get_job_problem(worker, worker.job, worker.targets).is_empty()


## One worker comes by day, if a shelter has a free bed and enough supplies.
func _welcome_next() -> void:
	if _clock.ticks < _next_arrival or _waiting.is_empty() or _clock.is_night():
		return
	for id: int in _homes:
		if not _has_free_bed(id) or not _has_items(id, settings.arrival_supplies):
			continue
		var worker := Worker.new()
		worker.person = _waiting.pop_front()
		worker.home = id
		worker.at = id
		worker.meal_ticks = _to_ticks(settings.meal_seconds)
		var footprint: Rect2i = _buildings.get_by_id(id).get_footprint()
		worker.position = _get_center(_path_finder.find_free_tile(Vector2(footprint.end) + Vector2(0.5, -0.5)))
		worker.last_position = worker.position
		_all.append(worker)
		_next_arrival = _clock.ticks + roundi(settings.days_between * _clock.get_day_ticks())
		arrived.emit(worker)
		changed.emit()
		return


## Returns false if the worker has left.
func _eat(worker: Worker) -> bool:
	if worker.home == Worker.NOWHERE:
		_find_home(worker)
	worker.meal_ticks = maxi(worker.meal_ticks - 1, 0)
	if worker.meal_ticks > 0:
		return true
	if _has_items(worker.home, settings.meal, worker.portions):
		for item_id: StringName in settings.meal:
			_use_supplies(worker, item_id, settings.meal[item_id])
		worker.meal_ticks = _to_ticks(settings.meal_seconds)
		worker.hungry_ticks = 0
		return true
	worker.hungry_ticks += 1
	if worker.hungry_ticks == 1:
		went_hungry.emit(worker)
	if worker.hungry_ticks < settings.hungry_days * _clock.get_day_ticks():
		return true
	_end_job(worker)
	_all.erase(worker)
	_waiting.append(worker.person)
	left.emit(worker)
	changed.emit()
	return false


## Better food lasts for several times, also when the worker has moved.
func _use_supplies(worker: Worker, item_id: StringName, amount: int) -> void:
	var inside: Inventory = _machines[worker.home].input
	if item_id == settings.better_food_replaces:
		while worker.portions < amount and inside.remove(settings.better_food, 1) > 0:
			worker.portions += settings.better_food_lasts
		var used: int = mini(worker.portions, amount)
		worker.portions -= used
		amount -= used
	inside.remove(item_id, amount)


func _tick_worker(worker: Worker) -> void:
	worker.flee_ticks = maxi(worker.flee_ticks - 1, 0)
	if _clock.is_night():
		_rest(worker, Worker.SLEEPING)
	elif worker.flee_ticks > 0:
		_rest(worker, Worker.HIDING)
	elif worker.hungry_ticks > 0:
		_rest(worker, Worker.HUNGRY)
	elif worker.job == null:
		_rest(worker, Worker.NO_JOB)
	elif worker.is_kind(WorkerJob.Kind.OPERATOR):
		if _walk_to(worker, worker.targets[0]):
			_set_status(worker, Worker.WORKING, worker.targets[0])
			_set_duty(worker, true)
		else:
			_set_duty(worker, false)
	elif worker.is_kind(WorkerJob.Kind.FARMER):
		_tend_farms(worker)
	else:
		_haul(worker)


## Goes home and does nothing there. `status` is for when the worker has arrived.
func _rest(worker: Worker, status: StringName) -> void:
	_set_duty(worker, false)
	if worker.home == Worker.NOWHERE:
		_set_status(worker, Worker.NO_HOME)
	elif _walk_to(worker, worker.home):
		_set_status(worker, status)
	elif worker.status == Worker.WALKING:
		worker.status = Worker.GOING_HOME


## Goes from farm to farm. All of them grow faster from the first arrival on.
func _tend_farms(worker: Worker) -> void:
	if worker.farms.is_empty():
		_choose_farms(worker)
	var farm: int = worker.farms[worker.stop % worker.farms.size()]
	if _walk_to(worker, farm):
		_set_status(worker, Worker.WORKING, farm)
		_set_duty(worker, true)
		worker.wait_ticks += 1
		if worker.farms.size() > 1 and worker.wait_ticks >= _to_ticks(settings.visit_seconds):
			worker.wait_ticks = 0
			worker.stop = (worker.stop + 1) % worker.farms.size()
	elif worker.status == Worker.NO_PATH:
		if farm == worker.targets[0]:
			_set_duty(worker, false)
		else:
			# The others go on without it.
			worker.farms.erase(farm)
			worker.stop = 0
			_are_speeds_outdated = true


## The chosen farm and the nearest others that no one else looks after.
func _choose_farms(worker: Worker) -> void:
	var first: int = worker.targets[0]
	var footprint: Rect2i = _buildings.get_by_id(first).get_footprint()
	worker.farms.clear()
	var others: Array[int] = []
	var gaps: Dictionary[int, int] = {}
	for id: int in _machines:
		if id != first and _machines[id].definition.is_farm and get_helper(id) == null:
			gaps[id] = PathFinder.get_gap(footprint, _machines[id].building.get_footprint())
			if gaps[id] <= worker.job.reach:
				others.append(id)
	others.sort_custom(func(a: int, b: int) -> bool: return a < b if gaps[a] == gaps[b] else gaps[a] < gaps[b])
	worker.farms.append(first)
	worker.farms.append_array(others.slice(0, worker.job.most_buildings - 1))
	worker.stop = 0
	_are_speeds_outdated = true


func _haul(worker: Worker) -> void:
	if worker.carried == 0:
		if _walk_to(worker, worker.targets[0]):
			_load(worker)
	elif _walk_to(worker, worker.targets[1]):
		_unload(worker)


## Leaves with less than a full load after a while.
func _load(worker: Worker) -> void:
	var from: Inventory = _machines[worker.targets[0]].output
	var count: int = mini(from.get_count(worker.item), worker.job.most_items)
	worker.wait_ticks += 1
	if count == worker.job.most_items or (count > 0 and worker.wait_ticks >= _to_ticks(settings.patience_seconds)):
		_set_status(worker, Worker.WORKING, worker.targets[0])
		worker.load_ticks += 1
		if worker.load_ticks >= _to_ticks(settings.load_seconds):
			worker.carried = from.remove(worker.item, count)
			worker.wait_ticks = 0
			worker.load_ticks = 0
	else:
		worker.load_ticks = 0
		_set_status(worker, Worker.WAITING_FOR_ITEM, worker.targets[0])


## Keeps what doesn't fit, and waits.
func _unload(worker: Worker) -> void:
	var machine: MachineState = _machines[worker.targets[1]]
	if not machine.can_hold(worker.item):
		_set_status(worker, Worker.NOT_WANTED, worker.targets[1])
		return
	worker.load_ticks += 1
	if worker.load_ticks < _to_ticks(settings.load_seconds):
		_set_status(worker, Worker.WORKING, worker.targets[1])
		return
	var added: int = machine.add_by_hand(worker.item, worker.carried)
	worker.carried -= added
	_set_status(worker, Worker.NO_ROOM if worker.carried > 0 else Worker.WORKING, worker.targets[1])


## Returns whether the worker is beside the building. Otherwise takes a step and
## sets the status.
func _walk_to(worker: Worker, id: int) -> bool:
	if worker.at == id:
		return true
	if worker.heading_to != id:
		worker.heading_to = id
		worker.wait_ticks = 0
		worker.load_ticks = 0
		worker.lose_path()
	if not worker.has_path and not _find_path(worker):
		_set_status(worker, Worker.NO_PATH, id)
		return false
	worker.at = Worker.NOWHERE
	_set_status(worker, Worker.WALKING, id)
	var speed: float = settings.tiles_per_second
	if worker.flee_ticks > 0:
		speed *= settings.run_speed
	elif worker.job != null:
		speed *= worker.job.walk_speed
	if _path_finder.is_on_road(worker.get_tile()):
		speed *= road_speed
	var left_over: float = speed / Simulation.TICKS_PER_SECOND
	while left_over > 0.0 and not worker.path.is_empty():
		if _path_finder.is_solid(worker.path[0]):
			# Something is in the way now.
			worker.lose_path()
			return false
		var next: Vector2 = _get_center(worker.path[0])
		var distance: float = worker.position.distance_to(next)
		worker.position = worker.position.move_toward(next, left_over)
		left_over -= distance
		if left_over >= 0.0:
			worker.path.pop_front()
	if worker.path.is_empty():
		worker.at = id
		worker.heading_to = Worker.NOWHERE
		worker.has_path = false
	return worker.at == id


func _find_path(worker: Worker) -> bool:
	if worker.retry_ticks > 0:
		worker.retry_ticks -= 1
		return false
	if _path_finder.is_solid(worker.get_tile()):
		# Something was built or grew here.
		worker.position = _get_center(_path_finder.find_free_tile(worker.position))
	worker.path.clear()
	var footprint: Rect2i = _buildings.get_by_id(worker.heading_to).get_footprint()
	worker.has_path = _path_finder.find(worker.get_tile(), footprint, settings.most_path_tiles, worker.path)
	if not worker.has_path:
		worker.retry_ticks = _to_ticks(settings.retry_seconds)
	return worker.has_path


func _set_status(worker: Worker, status: StringName, place: int = Worker.NOWHERE) -> void:
	worker.status = status
	worker.place = place


func _set_duty(worker: Worker, is_on_duty: bool) -> void:
	if worker.is_on_duty != is_on_duty:
		worker.is_on_duty = is_on_duty
		_are_speeds_outdated = true


## The player gets what the worker carries.
func _end_job(worker: Worker) -> void:
	if worker.carried > 0:
		_player_inventory.add(worker.item, worker.carried)
	worker.carried = 0
	worker.job = null
	worker.targets.clear()
	worker.farms.clear()
	worker.item = &""
	worker.is_on_duty = false
	worker.heading_to = Worker.NOWHERE
	worker.wait_ticks = 0
	worker.stop = 0
	worker.lose_path()
	_set_status(worker, Worker.NO_JOB)
	_are_speeds_outdated = true


func _update_speeds() -> void:
	_are_speeds_outdated = false
	var before: Dictionary[int, float] = _speeds
	_speeds = {}
	for worker: Worker in _all:
		if worker.is_on_duty:
			for id: int in worker.farms if worker.is_kind(WorkerJob.Kind.FARMER) else worker.targets:
				_speeds[id] = worker.job.speed
	for id: int in before:
		if not _speeds.has(id):
			speed_changed.emit(id)
	for id: int in _speeds:
		if _speeds[id] != before.get(id, 1.0):
			speed_changed.emit(id)


func _find_home(worker: Worker) -> void:
	for id: int in _homes:
		if _has_free_bed(id):
			worker.home = id
			return


func _has_free_bed(id: int) -> bool:
	if not _homes.has(id):
		return false
	var beds: int = _buildings.get_by_id(id).definition.worker_beds
	for worker: Worker in _all:
		beds -= int(worker.home == id)
	return beds > 0


## False if there is no such building.
func _has_items(id: int, items: Dictionary[StringName, int], portions: int = 0) -> bool:
	if not _machines.has(id):
		return false
	for item_id: StringName in items:
		var count: int = _machines[id].input.get_count(item_id)
		if item_id == settings.better_food_replaces:
			count += portions + _machines[id].input.get_count(settings.better_food) * settings.better_food_lasts
		if count < items[item_id]:
			return false
	return true


func _on_building_added(building: PlacedBuilding) -> void:
	if building.definition.worker_beds > 0:
		_homes[building.id] = true
	for worker: Worker in _all:
		if building.definition.is_farm and worker.is_kind(WorkerJob.Kind.FARMER):
			# Chosen again, perhaps with this one.
			worker.farms.clear()
		if building.definition.solid and building.get_footprint().has_point(worker.get_tile()):
			worker.at = Worker.NOWHERE
			worker.lose_path()


func _on_building_removed(building: PlacedBuilding) -> void:
	_homes.erase(building.id)
	for worker: Worker in _all:
		if worker.home == building.id:
			worker.home = Worker.NOWHERE
		if worker.at == building.id:
			worker.at = Worker.NOWHERE
		if worker.heading_to == building.id:
			worker.heading_to = Worker.NOWHERE
		if worker.place == building.id:
			worker.place = Worker.NOWHERE
		if worker.farms.has(building.id):
			worker.farms.erase(building.id)
			worker.stop = 0
			_are_speeds_outdated = true
		if not worker.targets.has(building.id):
			continue
		if not worker.farms.is_empty():
			worker.targets.assign([worker.farms[0]])
			continue
		var job: WorkerJob = worker.job
		_end_job(worker)
		job_lost.emit(worker, job)
		changed.emit()
	if _are_speeds_outdated:
		_update_speeds()


func _get_name(id: int) -> String:
	return _buildings.get_by_id(id).definition.display_name if id != Worker.NOWHERE else ""


func _get_item_name(item_id: StringName) -> String:
	return ItemCatalog.find(item_id).display_name.to_lower() if not item_id.is_empty() else ""


static func _get_center(tile: Vector2i) -> Vector2:
	return Vector2(tile) + Vector2(0.5, 0.5)


static func _to_ticks(seconds: float) -> int:
	return roundi(seconds * Simulation.TICKS_PER_SECOND)
