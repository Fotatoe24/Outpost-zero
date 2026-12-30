extends SceneTree
## Checks who comes and when, beds, meals, the three jobs, ways around obstacles,
## that no item is ever lost, and saves of every version. In a window, a folder
## after -- gets pictures.

const DAY := 6000
const NIGHT := 4200

var _save_path: String = "user://test_workers_%d.json" % OS.get_process_id()
var _failures: int = 0
var _main: Node
var _simulation: Simulation
var _settings: WorkerSettings = load("res://data/workers.tres")


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	GameSettings.path = "user://test_workers_settings_%d.cfg" % OS.get_process_id()
	_run()


func _run() -> void:
	_test_data()
	_test_arrivals()
	_test_meals()
	_test_operator()
	_test_farmer()
	_test_hauler()
	_test_hauler_times()
	_test_ways()
	_test_roads()
	_test_removals()
	_test_far_away()
	_test_nothing_lost()
	_test_saves()
	_test_old_saves()
	_test_objectives()
	_test_staff()
	await _wait(1)
	await _test_in_game()
	await _test_without_workers()
	DirAccess.remove_absolute(GameSettings.path)
	print("%d failures" % _failures)
	quit(_failures)


func _test_data() -> void:
	var document: String = FileAccess.get_file_as_string("res://docs/STORY.md").replace("\r\n", "\n")
	var ids: Dictionary[StringName, bool] = {}
	var names: Dictionary[String, bool] = {}
	var mentions: int = 0
	var looks: Array[int] = [0, 0]
	for person: WorkerPerson in _settings.people:
		ids[person.id] = true
		names[person.name] = true
		looks[person.look] += 1
		mentions += int(person.arrival_line.contains("radio"))
		_expect(person.arrival_line.split(" ").size() < 25 and document.contains("| %s | %s |\n" % [person.name, person.arrival_line]), "%s: %s" % [person.name, person.arrival_line])
	_expect(_settings.people.size() == 9 and ids.size() == 9 and names.size() == 9, "9 people with names of their own")
	_expect(mentions >= 3 and looks.min() >= 3, "%d of them mention the radio, looks %s" % [mentions, looks])
	for job: WorkerJob in _settings.jobs:
		_expect(job.sheets.size() == 2 and job.sheets.all(func(sheet: Texture2D) -> bool: return sheet.get_size() == Vector2(768, 320)), "%s has two sheets" % job.display_name)
		_expect(job.prompts.size() == (2 if job.kind == WorkerJob.Kind.HAULER else 1), "and says what to click")
	for status: StringName in [Worker.NO_JOB, Worker.WALKING, Worker.GOING_HOME, Worker.SLEEPING, Worker.WORKING, Worker.HUNGRY, Worker.NO_HOME, Worker.NO_PATH, Worker.WAITING_FOR_ITEM, Worker.NO_ROOM, Worker.NOT_WANTED]:
		_expect(_settings.status_texts.has(status), "a text for %s" % status)
	for problem: StringName in [Workers.NOT_A_MACHINE, Workers.HAS_OPERATOR, Workers.NOT_A_FARM, Workers.HAS_FARMER, Workers.NOTHING_TO_TAKE, Workers.NOT_ACCEPTED, Workers.SAME_BUILDING, Workers.TOO_FAR]:
		_expect(_settings.problem_texts.has(problem), "a text for %s" % problem)


func _test_arrivals() -> void:
	var off := _create(false)
	_place(off, &"shelter", Vector2i(60, 60))
	_skip_to(off, 3 * DAY)
	_expect(off.workers.get_all().is_empty(), "nobody comes to a game without workers")

	var simulation := _create()
	var days: Array[float] = []
	simulation.workers.arrived.connect(func(_worker: Worker) -> void: days.append(float(simulation.clock.ticks) / DAY + 1.0))
	for index: int in 4:
		_place(simulation, &"shelter", Vector2i(60 + index * 3, 60))
	for day: int in 21:
		_skip_to(simulation, day * DAY)
		_skip_to(simulation, day * DAY + 3000)
	_expect(days == [3.0, 5.0, 7.0, 9.0, 11.0, 13.0, 15.0, 17.0, 19.0], "one every 2 days from day 3 on, 9 at most: %s" % [days])
	var homes: Dictionary[int, int] = {}
	var people: Dictionary[WorkerPerson, bool] = {}
	for worker: Worker in simulation.workers.get_all():
		homes[worker.home] = homes.get(worker.home, 0) + 1
		people[worker.person] = true
	_expect(homes.values() == [3, 3, 3] and people.size() == 9, "3 in each shelter, all different")

	# Without a bed or enough supplies, the next one waits.
	simulation = _create()
	_skip_to(simulation, int(2.5 * DAY))
	_expect(simulation.workers.get_all().is_empty(), "nobody without a shelter")
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(60, 60))
	shelter.input.add(&"food", 5)
	shelter.input.add(&"clean_water", 4)
	_tick(simulation, 10)
	_expect(simulation.workers.get_all().is_empty(), "nobody with only 4 clean water")
	shelter.input.add(&"clean_water", 1)
	_tick(simulation, 1)
	_expect(simulation.workers.get_all().size() == 1, "with 5 of both, someone comes at once")
	for day: int in range(4, 12):
		_skip_to(simulation, day * DAY + 100)
	_expect(simulation.workers.get_all().size() == 3, "3 beds, so 3 workers")
	_place(simulation, &"shelter", Vector2i(63, 60))
	_skip_to(simulation, 13 * DAY)
	_expect(simulation.workers.get_all().size() == 4, "another shelter brings another one")


func _test_meals() -> void:
	var simulation := _create()
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(60, 60))
	shelter.input.add(&"food", 10)
	shelter.input.add(&"clean_water", 10)
	simulation.clock.ticks = 2 * DAY - 1
	_tick(simulation, 1)
	var worker: Worker = simulation.workers.get_all()[0]
	var hungry: Array[Worker] = []
	var gone: Array[Worker] = []
	simulation.workers.went_hungry.connect(func(who: Worker) -> void: hungry.append(who))
	simulation.workers.left.connect(func(who: Worker) -> void: gone.append(who))
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(66, 60))
	simulation.workers.assign(worker, _job(&"operator"), [smelter.building.id])
	_tick(simulation, 2398)
	_expect(shelter.input.get_count(&"food") == 10, "no meal in the first 4 minutes")
	_tick(simulation, 2)
	_expect(shelter.input.get_count(&"food") == 9 and shelter.input.get_count(&"clean_water") == 9, "then 1 food and 1 clean water")
	_tick(simulation, 2400)
	_expect(shelter.input.get_count(&"food") == 8, "and again after 4 more, also asleep")
	_run_until(simulation, 3 * DAY + 600)
	_expect(worker.is_on_duty, "at work the next day")
	shelter.input.remove(&"clean_water", 10)
	var food: int = shelter.input.get_count(&"food")
	while hungry.is_empty():
		_tick(simulation, 1)
	_expect(shelter.input.get_count(&"food") == food, "without water, no food is used either")
	_tick(simulation, 1)
	_expect(not worker.is_on_duty and simulation.workers.get_speed(smelter.building.id) == 1.0, "a hungry worker stops")
	_run_until(simulation, 4 * DAY + 300)
	_expect(worker.status == Worker.HUNGRY and simulation.workers.describe_status(worker) == "No food or clean water in the shelter", "and says why")
	shelter.input.add(&"clean_water", 1)
	_tick(simulation, 100)
	_expect(worker.is_on_duty and worker.hungry_ticks == 0, "after a meal, the work goes on")
	shelter.input.remove(&"clean_water", 10)
	hungry.clear()
	while hungry.is_empty():
		_tick(simulation, 1)
	_tick(simulation, 2 * DAY - 2)
	_expect(gone.is_empty() and hungry.size() == 1, "still there after nearly 2 days, told once")
	_tick(simulation, 2)
	_expect(gone == [worker] and simulation.workers.get_all().is_empty(), "gone after 2 days")
	shelter.input.add(&"clean_water", 10)
	_run_until(simulation, simulation.clock.ticks + 2 * DAY)
	_expect(simulation.workers.get_all().size() == 1 and simulation.workers.get_all()[0].person != worker.person, "someone else comes next")


func _test_operator() -> void:
	# As many items as the same factory without help, times 1.4.
	var made: Array[int] = []
	for has_help: bool in [false, true]:
		var simulation := _create()
		var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
		var generator: MachineState = _place(simulation, &"generator", Vector2i(72, 63))
		var smelter: MachineState = _place(simulation, &"smelter", Vector2i(72, 60))
		if has_help:
			simulation.workers.assign(worker, _job(&"operator"), [smelter.building.id])
			_tick(simulation, 1)
			_expect(worker.status == Worker.WALKING and simulation.workers.get_speed(smelter.building.id) == 1.0, "no help before the operator is there")
		var ways: Array[Vector2] = []
		while has_help and not worker.is_on_duty:
			ways.append(worker.position)
			_tick(simulation, 1)
		if has_help:
			var is_free: bool = ways.all(func(place: Vector2) -> bool: return not simulation.is_solid(Vector2i(place.floor())))
			_expect(is_free and PathFinder.is_beside(worker.get_tile(), smelter.building.get_footprint()), "walks around everything and stands beside the smelter")
			_expect(ways.size() > 8 and ways[-1].distance_to(ways[-2]) < 0.4861, "at walking speed: %.2f tiles in %d ticks" % [ways[0].distance_to(ways[-1]), ways.size()])
		simulation.clock.ticks = 3 * DAY
		var before: int = simulation.progress.get_count(&"made_iron_ingot")
		for index: int in 4000:
			generator.input.add(&"coal", 5)
			smelter.input.add(&"iron_ore", 5)
			smelter.input.add(&"coal", 5)
			smelter.output.clear()
			_tick(simulation, 1)
		made.append(simulation.progress.get_count(&"made_iron_ingot") - before)
		if has_help:
			_expect(simulation.workers.get_helper(smelter.building.id) == worker and simulation.workers.describe_job(worker) == "Operator: Smelter", "the smelter knows its operator")
			_run_until(simulation, 3 * DAY + NIGHT + 1)
			_expect(not worker.is_on_duty and simulation.workers.get_speed(smelter.building.id) == 1.0, "no help at night")
			_run_until(simulation, 3 * DAY + 5000)
			_expect(worker.status == Worker.SLEEPING and worker.at == worker.home, "but sleep in the shelter")
			_run_until(simulation, 4 * DAY + 100)
			_expect(worker.is_on_duty, "and back in the morning")
			var other: Worker = _add_worker(simulation, Vector2i(56, 60))
			_expect(simulation.workers.get_job_problem(other, _job(&"operator"), [smelter.building.id]) == Workers.HAS_OPERATOR, "one operator is enough")
			_expect(simulation.workers.get_job_problem(other, _job(&"operator"), [generator.building.id]) == Workers.NOT_A_MACHINE, "a generator needs none")
			_expect(simulation.workers.get_job_problem(other, _job(&"operator"), [worker.home]) == Workers.NOT_A_MACHINE, "nor does a shelter")
	_expect(absf(float(made[1]) / made[0] - 1.4) < 0.03, "%d ingots with an operator instead of %d" % [made[1], made[0]])


func _test_farmer() -> void:
	var made: Array[int] = []
	var used: Array[int] = []
	for has_help: bool in [false, true]:
		var simulation := _create()
		var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
		var farms: Array[MachineState] = []
		for tile: Vector2i in [Vector2i(66, 60), Vector2i(69, 60), Vector2i(66, 64), Vector2i(72, 64), Vector2i(76, 60)]:
			farms.append(_place(simulation, &"farm", tile))
		if has_help:
			simulation.workers.assign(worker, _job(&"farmer"), [farms[0].building.id])
		var visited: Dictionary[int, bool] = {}
		used.append(0)
		made.append(0)
		# Three days, with nights in which nobody helps.
		while simulation.clock.ticks < 5 * DAY:
			for farm: MachineState in farms.slice(0, 3):
				used[-1] += farm.input.add(&"water", 10)
				made[-1] += farm.output.get_count(&"food")
				farm.output.clear()
			_tick(simulation, 1)
			visited[worker.at] = true
		for farm: MachineState in farms.slice(0, 3):
			# Of the food on the field, the water is already used.
			used[-1] -= farm.input.get_count(&"water") + farm.progress * 2 / farm.duration
		if has_help:
			_expect(worker.farms == [farms[0].building.id, farms[1].building.id, farms[2].building.id], "the nearest 3 within 6 tiles")
			_expect(farms.slice(0, 3).all(func(farm: MachineState) -> bool: return visited.has(farm.building.id)) and not visited.has(farms[3].building.id), "visits all of them")
			_expect(simulation.workers.get_speed(farms[1].building.id) == 1.5 or simulation.clock.is_night() or not worker.is_on_duty, "and all grow faster")
			var other: Worker = _add_worker(simulation, Vector2i(56, 60))
			_expect(simulation.workers.get_job_problem(other, _job(&"farmer"), [farms[1].building.id]) == Workers.HAS_FARMER, "nobody else can have these")
			_expect(simulation.workers.get_job_problem(other, _job(&"operator"), [farms[3].building.id]) == Workers.NOT_A_MACHINE, "a farm needs no operator")
			simulation.workers.assign(other, _job(&"farmer"), [farms[3].building.id])
			_run_until(simulation, 5 * DAY + 600)
			_expect(other.farms == [farms[3].building.id, farms[4].building.id], "another farmer takes the rest")
			simulation.remove_building(farms[0].building.id)
			_tick(simulation, 60)
			_expect(worker.targets == [farms[1].building.id] and worker.job != null, "without the first farm, the others are still looked after")
	# 7.5 harvests per farm alone, and half as many again by day make it 10.1.
	_expect(made == [3 * 7 * 2, 3 * 10 * 2], "%d food with a farmer instead of %d" % [made[1], made[0]])
	_expect(used[0] == made[0] and used[1] == made[1], "and still 1 water for each: %s, %s" % [used, made])


func _test_hauler() -> void:
	var simulation := _create()
	var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
	var from: MachineState = _place(simulation, &"storage", Vector2i(64, 60))
	var to: MachineState = _place(simulation, &"storage", Vector2i(84, 60))
	var far: MachineState = _place(simulation, &"storage", Vector2i(96, 60))
	var campfire: MachineState = _place(simulation, &"campfire", Vector2i(70, 66))
	var workers: Workers = simulation.workers
	var hauler: WorkerJob = _job(&"hauler")
	_expect(workers.get_job_problem(worker, hauler, [from.building.id]).is_empty(), "takes from a storage")
	_expect(workers.get_job_problem(worker, hauler, [campfire.building.id]) == Workers.NOTHING_TO_TAKE, "but not from a campfire")
	_expect(workers.get_job_problem(worker, hauler, [from.building.id, far.building.id], &"coal") == Workers.TOO_FAR, "31 tiles are too far")
	_expect(workers.get_job_problem(worker, hauler, [from.building.id, from.building.id], &"coal") == Workers.SAME_BUILDING, "not to the same building")
	_expect(workers.get_job_problem(worker, hauler, [from.building.id, campfire.building.id], &"coal") == Workers.NOT_ACCEPTED, "a campfire takes no coal")
	_expect(workers.get_job_problem(worker, hauler, [from.building.id, campfire.building.id], &"wood").is_empty(), "but wood, which no conveyor can bring")
	workers.assign(worker, hauler, [from.building.id, to.building.id], &"coal")
	_tick(simulation, 60)
	_expect(worker.status == Worker.WAITING_FOR_ITEM and workers.describe_status(worker) == "Waiting for coal", "waits for coal")
	from.input.add(&"coal", 3)
	from.input.add(&"wood", 9)
	_tick(simulation, 1)
	_expect(worker.carried in [0, 3], "with too few, a little longer")
	_tick(simulation, 260)
	_expect(to.input.get_count(&"coal") == 3 and from.input.get_total() == 9, "brings 3 coal, and leaves the wood")
	from.input.add(&"coal", 24)
	var most: int = 0
	var trips: int = 0
	var was_carrying: bool = false
	for index: int in 1500:
		_tick(simulation, 1)
		most = maxi(most, worker.carried)
		trips += int(worker.carried > 0 and not was_carrying)
		was_carrying = worker.carried > 0
	_expect(most == 4 and to.input.get_count(&"coal") == 27, "24 coal in %d trips of up to %d" % [trips, most])
	# About 20 tiles there and back.
	to.input.add(&"stone", 71)
	from.input.add(&"coal", 4)
	_tick(simulation, 300)
	_expect(worker.carried == 2 and worker.status == Worker.NO_ROOM and to.input.get_total() == 100, "2 fit, and 2 wait with the hauler: %s" % workers.describe_status(worker))
	_run_until(simulation, 2 * DAY + 5000)
	_expect(worker.status == Worker.SLEEPING and worker.carried == 2, "also at night")
	var held: int = simulation.player_inventory.get_count(&"coal")
	workers.assign(worker, null)
	_expect(simulation.player_inventory.get_count(&"coal") == held + 2 and worker.carried == 0, "the player gets them when the job ends")
	workers.assign(worker, hauler, [from.building.id, campfire.building.id], &"wood")
	_run_until(simulation, 3 * DAY + 300)
	_expect(campfire.status == MachineState.Status.WORKING, "a hauler keeps a campfire burning")


func _test_hauler_times() -> void:
	var simulation := _create()
	var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
	var from: MachineState = _place(simulation, &"storage", Vector2i(64, 60))
	var to: MachineState = _place(simulation, &"storage", Vector2i(84, 60))
	from.input.add(&"coal", 20)
	simulation.workers.assign(worker, _job(&"hauler"), [from.building.id, to.building.id], &"coal")
	while worker.at != from.building.id:
		_tick(simulation, 1)
	var ticks: int = 1
	while worker.carried == 0 and ticks < 100:
		_tick(simulation, 1)
		ticks += 1
	_expect(absi(ticks - 30) <= 1 and worker.carried == 4 and from.input.get_total() == 16, "loads 4 in 3 seconds: %d ticks" % ticks)
	# Around the storage first, and then straight on.
	_tick(simulation, 30)
	var start: Vector2 = worker.position
	_tick(simulation, 20)
	var speed: float = Grid.grid_to_screen(worker.position).distance_to(Grid.grid_to_screen(start)) / 2.0
	# Along the edges of the tiles, where the ground is half as high as wide.
	var direction: Vector2 = (Grid.grid_to_screen(worker.position) - Grid.grid_to_screen(start)).normalized()
	var player_speed: float = Player.SPEED / Vector2(direction.x, direction.y * 2.0).length()
	_expect(absf(speed / player_speed - 0.5) < 0.01, "at half the player's speed: %.1f of %.1f pixels per second" % [speed, player_speed])
	while worker.at != to.building.id:
		_tick(simulation, 1)
	ticks = 1
	while to.input.get_total() == 0 and ticks < 100:
		_tick(simulation, 1)
		ticks += 1
	_expect(absi(ticks - 30) <= 1 and to.input.get_total() == 4, "unloads in 3 seconds: %d ticks" % ticks)


func _test_ways() -> void:
	# A smelter walled in with storages, except for one gap that is closed later.
	var simulation := _create()
	var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
	var smelter: MachineState = _place(simulation, &"smelter", Vector2i(70, 60))
	var walls: Array[Vector2i] = []
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(68, 58, 6, 6)):
		if tile.x in [68, 73] or tile.y in [58, 63]:
			walls.append(tile)
	var gap := Vector2i(73, 60)
	for tile: Vector2i in walls:
		if tile != gap:
			_place(simulation, &"storage", tile)
	simulation.workers.assign(worker, _job(&"operator"), [smelter.building.id])
	_tick(simulation, 70)
	_expect(worker.is_on_duty, "finds the only way in")
	simulation.workers.assign(worker, null)
	_tick(simulation, 70)
	var last: MachineState = _place(simulation, &"storage", gap)
	simulation.workers.assign(worker, _job(&"operator"), [smelter.building.id])
	_tick(simulation, 20)
	var stood: Vector2 = worker.position
	_expect(worker.status == Worker.NO_PATH and simulation.workers.describe_status(worker) == "No way to: Smelter", "no way: stops and says why")
	_tick(simulation, 150)
	_expect(worker.position == stood and not worker.is_on_duty, "and stays")
	simulation.remove_building(last.building.id)
	_tick(simulation, 170)
	_expect(worker.is_on_duty, "goes on once there is a way")
	_place(simulation, &"storage", gap)
	_run_until(simulation, 2 * DAY + NIGHT + 50)
	_expect(worker.status == Worker.NO_PATH and simulation.workers.describe_status(worker) == "No way to: Shelter", "walled in at night, too")
	# Something is built on the way, and then on the worker.
	simulation = _create()
	worker = _add_worker(simulation, Vector2i(60, 60))
	smelter = _place(simulation, &"smelter", Vector2i(76, 60))
	simulation.workers.assign(worker, _job(&"operator"), [smelter.building.id])
	_tick(simulation, 10)
	for y: int in range(56, 66):
		_place(simulation, &"storage", Vector2i(70, y))
	var is_free: bool = true
	for index: int in 80:
		_tick(simulation, 1)
		is_free = is_free and not simulation.is_solid(worker.get_tile())
	_expect(is_free and worker.is_on_duty, "goes around a new wall")
	_place(simulation, &"storage", worker.get_tile())
	_tick(simulation, 20)
	_expect(not simulation.is_solid(worker.get_tile()) and worker.is_on_duty, "steps out of a new building")
	# Not through trees, rocks and ruins, anywhere.
	var world: WorldData = GeneratedWorld.create(3)
	simulation = Simulation.new(world)
	var longest: int = 0
	for index: int in 40:
		var random := RandomNumberGenerator.new()
		random.seed = index
		var from: Vector2i = simulation.find_free_tile(Vector2(world.start_tile) + Vector2(random.randi_range(-40, 40), random.randi_range(-40, 40)))
		var goal := Rect2i(simulation.find_free_tile(Vector2(world.start_tile) + Vector2(random.randi_range(-40, 40), random.randi_range(-40, 40))), Vector2i.ONE)
		var path: Array[Vector2i] = []
		var start: int = Time.get_ticks_usec()
		var is_found: bool = simulation.path_finder.find(from, goal, _settings.most_path_tiles, path)
		longest = maxi(longest, Time.get_ticks_usec() - start)
		var tile: Vector2i = from
		for next: Vector2i in path:
			var step: Vector2i = next - tile
			if simulation.is_solid(next) or maxi(absi(step.x), absi(step.y)) != 1:
				is_found = false
			if step.x != 0 and step.y != 0 and (simulation.is_solid(tile + Vector2i(step.x, 0)) or simulation.is_solid(tile + Vector2i(0, step.y))):
				is_found = false
			tile = next
		if not is_found or not PathFinder.is_beside(tile, goal):
			_expect(false, "a way from %s to %s" % [from, goal.position])
	print("Longest search: %.1f ms" % (longest / 1000.0))


## A Hauler between a yard and the road, around the fence and everything in it.
func _test_roads() -> void:
	for world_seed: int in [1, 2, 3]:
		var world: GeneratedWorld = GeneratedWorld.create(world_seed)
		var simulation := Simulation.new(world)
		simulation.workers.turn_on()
		simulation.free_building = true
		var yard: Rect2i = world.dressing.yards[0]
		simulation.exploration.reveal(yard.get_center(), 60)
		var worker: Worker = _add_worker(simulation, yard.position - Vector2i(6, 6))
		var from: MachineState = _place(simulation, &"storage", yard.get_center())
		var to: MachineState = _place(simulation, &"storage", yard.end + Vector2i(6, 6))
		from.input.add(&"coal", 12)
		simulation.workers.assign(worker, _job(&"hauler"), [from.building.id, to.building.id], &"coal")
		var is_free: bool = true
		var fastest: Array[float] = [0.0, 0.0]
		for index: int in 2400:
			var before: Vector2 = worker.position
			var is_on_road: bool = simulation.path_finder.is_on_road(worker.get_tile())
			_keep_fed(simulation)
			_tick(simulation, 1)
			is_free = is_free and (worker.at != Worker.NOWHERE or not simulation.is_solid(worker.get_tile()))
			fastest[int(is_on_road)] = maxf(fastest[int(is_on_road)], worker.position.distance_to(before))
			if to.input.get_total() == 12:
				break
		_expect(to.input.get_total() == 12 and is_free, "seed %d: a Hauler brings 12 out of a yard, around everything" % world_seed)
		if fastest[1] > 0.0:
			_expect(is_equal_approx(fastest[1], 1.2 * fastest[0]), "and is 20% faster on the road")


func _test_removals() -> void:
	var simulation := _create()
	var worker: Worker = _add_worker(simulation, Vector2i(60, 60))
	var from: MachineState = _place(simulation, &"storage", Vector2i(64, 60))
	var to: MachineState = _place(simulation, &"storage", Vector2i(80, 60))
	from.input.add(&"coal", 4)
	simulation.workers.assign(worker, _job(&"hauler"), [from.building.id, to.building.id], &"coal")
	var lost: Array[Worker] = []
	simulation.workers.job_lost.connect(func(who: Worker, _was: WorkerJob) -> void: lost.append(who))
	_tick(simulation, 60)
	_expect(worker.carried == 4 and worker.is_moving(), "on the way with 4 coal")
	simulation.remove_building(to.building.id)
	_expect(lost == [worker] and worker.job == null and simulation.player_inventory.get_count(&"coal") == 4, "removing the target ends the job, and the player gets the coal")
	var home: int = worker.home
	simulation.remove_building(home)
	_tick(simulation, 5)
	_expect(worker.home == Worker.NOWHERE and worker.status == Worker.NO_HOME, "without the shelter, no bed")
	var shelter: MachineState = _place(simulation, &"shelter", Vector2i(60, 66))
	_tick(simulation, 60)
	_expect(worker.home == shelter.building.id and worker.at == shelter.building.id, "a new one has a bed for them")
	simulation.remove_building(shelter.building.id)
	_run_until(simulation, simulation.clock.ticks + 3 * DAY)
	_expect(simulation.workers.get_all().is_empty(), "without any, they leave")


## Far from the player, in chunks nothing has looked at. The simulation has no
## idea of loaded ones, so this is all there is to check.
func _test_far_away() -> void:
	var world: WorldData = GeneratedWorld.create(2)
	var simulation := Simulation.new(world)
	simulation.workers.turn_on()
	simulation.free_building = true
	var middle := Vector2i(400, 400)
	simulation.exploration.reveal(middle, 40)
	var worker: Worker = _add_worker(simulation, middle)
	var from: MachineState = _place(simulation, &"storage", middle + Vector2i(5, 0))
	var to: MachineState = _place(simulation, &"storage", middle + Vector2i(25, 8))
	from.input.add(&"coal", 24)
	simulation.workers.assign(worker, _job(&"hauler"), [from.building.id, to.building.id], &"coal")
	_tick(simulation, 2000)
	_expect(to.input.get_count(&"coal") == 24, "works %d tiles from the player" % simulation.player_position.distance_to(middle))
	var grown: bool = true
	# A tree doesn't grow back on a worker.
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_layout_in(Grid.tile_to_chunk(middle)):
		if gatherable.exists and not gatherable.is_empty() and simulation.buildings.get_at(gatherable.tile) == null:
			while not gatherable.is_empty():
				simulation.gatherables.take(gatherable)
			worker.position = Vector2(gatherable.tile) + Vector2(0.5, 0.5)
			gatherable.return_ticks = 0
			simulation.gatherables.tick(simulation.buildings, simulation._is_anyone_on)
			grown = not gatherable.is_empty()
			break
	_expect(not grown, "nothing grows back where a worker stands")


## Random jobs, removals, meals and shortages. Every item is counted after each
## step.
func _test_nothing_lost() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var simulation := _create()
	var workers: Workers = simulation.workers
	var shelters: Array[MachineState] = []
	for index: int in 3:
		for bed: int in 3:
			_add_worker(simulation, Vector2i(56 + index * 3, 56))
		shelters.append(simulation.machines[workers.get_all()[-1].home])
	var storages: Array[MachineState] = []
	for index: int in 12:
		storages.append(_place(simulation, &"storage", Vector2i(56 + index % 4 * 5, 62 + index / 4 * 4)))
		storages[-1].input.add(&"coal", random.randi_range(0, 60))
		storages[-1].input.add(&"wood", random.randi_range(0, 40))
	var total: Dictionary[StringName, int] = {&"coal": _count(simulation, &"coal"), &"wood": _count(simulation, &"wood")}
	var is_kept: bool = true
	var is_free: bool = true
	var jobs: int = 0
	var most_carried: int = 0
	var path_ends: int = 0
	for step: int in 4000:
		if step % 200 == 0:
			for shelter: MachineState in shelters:
				if random.randf() < 0.8:
					shelter.input.add(&"food", 10)
					shelter.input.add(&"clean_water", 10)
		if random.randf() < 0.05 and not workers.get_all().is_empty():
			var worker: Worker = workers.get_all()[random.randi() % workers.get_all().size()]
			var targets: Array[int] = [storages[random.randi() % storages.size()].building.id, storages[random.randi() % storages.size()].building.id]
			var item: StringName = [&"coal", &"wood"][random.randi() % 2]
			if workers.get_job_problem(worker, _job(&"hauler"), targets, item).is_empty():
				workers.assign(worker, _job(&"hauler"), targets, item)
				jobs += 1
		if random.randf() < 0.01:
			var index: int = random.randi() % storages.size()
			var tile: Vector2i = storages[index].building.tile
			simulation.remove_building(storages[index].building.id)
			storages[index] = _place(simulation, &"storage", tile)
			simulation.player_inventory.move_all_to(storages[index].input)
		_tick(simulation, random.randi_range(1, 20))
		for id: StringName in total:
			is_kept = is_kept and _count(simulation, id) == total[id]
		for worker: Worker in workers.get_all():
			most_carried += worker.carried
			path_ends += int(worker.at != Worker.NOWHERE)
			is_free = is_free and not simulation.is_solid(worker.get_tile())
	_expect(is_kept and most_carried > 5000 and jobs > 80, "every coal and wood is there in 4000 random steps with %d jobs" % jobs)
	_expect(is_free, "and nobody is ever inside something solid")
	var start: int = Time.get_ticks_usec()
	_tick(simulation, 6000)
	print("%d workers: %.3f ms per tick" % [workers.get_all().size(), (Time.get_ticks_usec() - start) / 6000000.0])


func _test_saves() -> void:
	for world: WorldData in [WorldData.new(), GeneratedWorld.create(5)]:
		var simulation := Simulation.new(world)
		simulation.workers.turn_on()
		simulation.free_building = true
		var start: Vector2i = world.start_tile
		simulation.exploration.reveal(start, 30)
		var operator: Worker = _add_worker(simulation, start + Vector2i(-6, -4))
		var farmer: Worker = _add_worker(simulation, start + Vector2i(-6, -4))
		var hauler: Worker = _add_worker(simulation, start + Vector2i(-6, -4))
		_place(simulation, &"generator", start + Vector2i(6, -2)).input.add(&"coal", 20)
		var smelter: MachineState = _place(simulation, &"smelter", start + Vector2i(3, -4))
		smelter.input.add(&"coal", 20)
		smelter.input.add(&"iron_ore", 20)
		var farm: MachineState = _place(simulation, &"farm", start + Vector2i(3, 3))
		farm.input.add(&"water", 10)
		_place(simulation, &"farm", start + Vector2i(6, 3)).input.add(&"water", 10)
		var from: MachineState = _place(simulation, &"storage", start + Vector2i(-4, 5))
		from.input.add(&"coal", 90)
		var to: MachineState = _place(simulation, &"storage", start + Vector2i(12, 5))
		simulation.workers.assign(operator, _job(&"operator"), [smelter.building.id])
		simulation.workers.assign(farmer, _job(&"farmer"), [farm.building.id])
		simulation.workers.assign(hauler, _job(&"hauler"), [from.building.id, to.building.id], &"coal")
		var running := _create()
		_add_worker(running, Vector2i(60, 60))
		var is_same: bool = true
		var is_equal_later: bool = true
		var seen: Dictionary[StringName, bool] = {}
		# At many moments, also while walking, carrying and sleeping.
		for index: int in 60:
			_tick(simulation, 97)
			_keep_fed(simulation)
			for worker: Worker in simulation.workers.get_all():
				seen[worker.status] = true
			is_same = is_same and SaveManager.save_game(simulation, _save_path) == OK
			is_same = is_same and SaveManager.load_game(running, _save_path) == OK and _to_text(running) == _to_text(simulation)
			for id: int in simulation.machines:
				is_equal_later = is_equal_later and running.machines[id].duration == simulation.machines[id].duration
		_expect(is_same, "saved and loaded at 60 moments over a running game: %s" % [seen.keys()])
		_expect(is_equal_later, "with every machine as fast as before")
		_tick(running, 1500)
		_expect(_count(running, &"coal") <= _count(simulation, &"coal") and running.workers.get_all().size() == 3, "and it goes on")
		SaveManager.save_game(simulation, _save_path)
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
		var damages: Dictionary[String, Callable] = {
			"no workers": func(contents: Dictionary) -> void: contents.erase("workers"),
			"a number": func(contents: Dictionary) -> void: contents["workers"] = 3.0,
			"a stranger": func(contents: Dictionary) -> void: contents["workers"]["workers"][0]["person"] = "nobody",
			"twins": func(contents: Dictionary) -> void: contents["workers"]["workers"][0]["person"] = contents["workers"]["workers"][1]["person"],
			"an unknown job": func(contents: Dictionary) -> void: contents["workers"]["workers"][0]["job"] = "king",
			"a missing machine": func(contents: Dictionary) -> void: contents["workers"]["workers"][0]["targets"] = [999.0],
			"a missing shelter": func(contents: Dictionary) -> void: contents["workers"]["workers"][0]["home"] = 999.0,
			"an unknown item": func(contents: Dictionary) -> void: contents["workers"]["workers"][2]["item"] = "gold",
			"half an item": func(contents: Dictionary) -> void: contents["workers"]["workers"][2]["carried"] = 0.5,
			"a place outside the map": func(contents: Dictionary) -> void: contents["workers"]["workers"][2]["x"] = -4.5,
			"someone here and still to come": func(contents: Dictionary) -> void: contents["workers"]["waiting"].append(contents["workers"]["workers"][0]["person"]),
		}
		var before: String = _to_text(running)
		for damage: String in damages:
			var contents: Dictionary = saved.duplicate(true)
			damages[damage].call(contents)
			_expect(not running.load_dictionary(contents) and _to_text(running) == before, "rejects %s and changes nothing" % damage)
	DirAccess.remove_absolute(_save_path)


func _test_old_saves() -> void:
	var paths: Array[String] = []
	for version: int in [4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21]:
		paths.append("res://tests/data/save_v%d.json" % version)
	for version: int in [18, 20, 21]:
		paths.append("res://tests/data/save_v%d_generated.json" % version)
	for path: String in paths:
		var simulation := Simulation.new(WorldData.new())
		_expect(SaveManager.load_game(simulation, path) == OK and simulation.workers.is_on and simulation.workers.get_all().is_empty(), "%s loads, without workers yet" % path.get_file())
		SaveManager.save_game(simulation, _save_path)
		var again := Simulation.new(WorldData.new())
		_expect(SaveManager.load_game(again, _save_path) == OK and _to_text(again) == _to_text(simulation), "and can be saved again")
	var old := Simulation.new(WorldData.new())
	SaveManager.load_game(old, "res://tests/data/save_v21.json")
	var day: int = old.clock.get_day()
	while old.workers.get_all().is_empty() and old.clock.get_day() < day + 3:
		_keep_fed(old)
		_tick(old, 1)
	_expect(old.clock.get_day() == day + 1 and old.clock.is_morning(), "the first worker comes the next morning")
	DirAccess.remove_absolute(_save_path)


func _test_objectives() -> void:
	var simulation := _create(false)
	_expect(simulation.progress.get_objectives().size() == 35, "35 objectives without workers")
	simulation.workers.turn_on()
	_expect(simulation.progress.get_objectives().size() == 37, "37 with them")
	var workers: Array[Worker] = []
	for index: int in 3:
		workers.append(_add_worker(simulation, Vector2i(60, 60)))
	_expect(_is_done(simulation, &"welcome_worker") and not _is_done(simulation, &"give_jobs"), "welcoming one is an objective")
	for index: int in 3:
		_expect(not _is_done(simulation, &"give_jobs"), "%d jobs are not enough" % index)
		simulation.workers.assign(workers[index], _job(&"operator"), [_place(simulation, &"smelter", Vector2i(66 + index * 3, 60)).building.id])
	_expect(_is_done(simulation, &"give_jobs"), "3 jobs are")
	simulation.workers.assign(workers[0], null)
	_expect(_is_done(simulation, &"give_jobs"), "and stay so")


func _is_done(simulation: Simulation, id: StringName) -> bool:
	return simulation.progress.get_objectives().any(func(objective: ObjectiveDefinition) -> bool:
		return objective.id == id and simulation.progress.is_done(objective))


## The radio counts everyone.
func _test_staff() -> void:
	var simulation := _create()
	var spoken: Array[String] = []
	simulation.story.line_spoken.connect(func(text: String, _clarity: float) -> void: spoken.append(text))
	for index: int in 3:
		_add_worker(simulation, Vector2i(60, 60))
	simulation._on_research_finished(TechnologyCatalog.find(&"autonomous_industry"))
	_expect(spoken.back() == "Outpost Zero. Staff on site: four. Staff required: none.", spoken.back())
	simulation.story.end()
	simulation.story.mornings = 3
	simulation.story.pass_morning()
	_expect(spoken.back() == "Staff on site: four. You may rest. It will continue.", spoken.back())
	SaveManager.save_game(simulation, _save_path)
	var loaded := Simulation.new(WorldData.new())
	SaveManager.load_game(loaded, _save_path)
	_expect(loaded.story.staff == 4 and loaded.progress.has_workers, "also after loading")
	for index: int in 6:
		_add_worker(simulation, Vector2i(56 - index / 3 * 4, 60))
	_expect(simulation.story.fill("{staff}") == "ten", "ten with all nine")
	DirAccess.remove_absolute(_save_path)


func _test_in_game() -> void:
	_main = MainMenu.create_game(WorldData.new(), false, true)
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	var screen: WorkersScreen = _main.get_node("Interface/WorkersScreen")
	var assigner: WorkerAssigner = _main.get_node("Interface/WorkerAssigner")
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	var manager: WorkerManager = _main.get_node("WorkerManager")
	var player: Player = _main.get_node("Entities/Player")
	await _wait(3)
	await _press(KEY_P)
	_expect(screen.visible and screen._nobody.visible and screen._nobody.text.begins_with("Nobody yet"), "P opens the list, which says how someone comes")
	await _save_picture("nobody")
	await _press(KEY_P)
	_expect(not screen.visible, "and closes it")
	_simulation.free_building = true
	_simulation.exploration.reveal(Vector2i(64, 64), 30)
	for gatherable: GatherableData.Gatherable in _simulation.gatherables.get_all():
		if Rect2i(52, 52, 26, 26).has_point(gatherable.tile):
			_simulation.gatherables.set_exists(gatherable.tile, false)
	var shelter: MachineState = _place(_simulation, &"shelter", Vector2i(60, 60))
	var smelter: MachineState = _place(_simulation, &"smelter", Vector2i(66, 61))
	smelter.input.add(&"iron_ore", 20)
	smelter.input.add(&"coal", 20)
	_place(_simulation, &"generator", Vector2i(69, 61)).input.add(&"coal", 20)
	var farm: MachineState = _place(_simulation, &"farm", Vector2i(60, 66))
	farm.input.add(&"water", 10)
	_place(_simulation, &"farm", Vector2i(63, 67)).input.add(&"water", 10)
	var storage: MachineState = _place(_simulation, &"storage", Vector2i(66, 66))
	storage.input.add(&"coal", 60)
	storage.input.add(&"wood", 5)
	var campfire: MachineState = _place(_simulation, &"campfire", Vector2i(70, 66))
	player.move_to(Vector2(65.5, 64.5))
	shelter.input.add(&"food", 10)
	shelter.input.add(&"clean_water", 10)
	_simulation.clock.ticks = 2 * DAY - 2
	await _wait(20)
	_expect(bar._story_line.visible and bar._story_line.text == "Mara: The radio said there was shelter here. It said please.", "Mara says her line")
	await _save_picture("arrival")
	for index: int in 2:
		_add_worker(_simulation, Vector2i(60, 60))
	var workers: Array[Worker] = _simulation.workers.get_all()
	await _wait(60)
	var places: Dictionary[Vector2, bool] = {}
	for worker: Worker in workers:
		places[manager._views[worker].position.round()] = true
	_expect(places.size() == 3 and manager._views.values().all(func(view: WorkerView) -> bool: return view.visible), "three people, beside each other")

	# An operator, with real clicks.
	await _press(KEY_P)
	_expect(screen._rows.size() == 3 and screen._count.text == "3 / 9", "the list has all three")
	_expect(_shows(screen, workers[0], "No job", "Waiting for a job"), "with job and status")
	await _click_button(screen, "Assign", 0)
	_expect(screen._question.text == "What should Mara do?" and screen._choices.get_child_count() == 4, "Assign asks for a job")
	await _save_picture("choice")
	await _click_control(screen._choices.get_child(0))
	_expect(not screen.visible and assigner.visible and assigner._prompt.text == "Click a machine for Mara", "then for a machine")
	await _click_building(farm)
	_expect(workers[0].job == null and assigner.visible and bar._status.text == "An operator needs a machine that makes items", "a farm is refused")
	await _move_to(smelter)
	await _save_picture("assigning")
	await _click_building(smelter)
	_expect(workers[0].targets == [smelter.building.id] and not assigner.visible, "the smelter is right")
	_expect(not (_main.get_node("Interface/MachinePanel") as MachinePanel).visible, "the click doesn't open its window")
	# A farmer.
	await _press(KEY_P)
	await _click_button(screen, "Assign", 1)
	await _click_control(screen._choices.get_child(1))
	await _click_building(farm)
	_expect(workers[1].is_kind(WorkerJob.Kind.FARMER), "Jonah is a farmer")
	# A hauler, with a choice of items.
	await _press(KEY_P)
	await _click_button(screen, "Assign", 2)
	await _click_control(screen._choices.get_child(2))
	await _click_building(storage)
	_expect(screen.visible and screen._question.text == "What should Petra carry?" and screen._items.get_child_count() == 2, "asks what to carry")
	await _save_picture("items")
	await _click_control(screen._items.get_child(0))
	_expect(assigner.visible and assigner._prompt.text == "Click where Petra brings the wood", assigner._prompt.text)
	await _click_building(smelter)
	_expect(bar._status.text == "It takes no wood" and assigner.visible, "a smelter takes no wood")
	await _click_building(campfire)
	_expect(_simulation.workers.describe_job(workers[2]) == "Hauler: wood, Storage > Campfire", _simulation.workers.describe_job(workers[2]))
	await _wait(12)
	var view: WorkerView = manager._views[workers[2]]
	var is_walking: bool = view.frame_coords.x < 4 or view.frame_coords.x >= 8
	_expect(workers[2].is_moving() and is_walking and view.texture == _job(&"hauler").sheets[0], "she walks in a hauler's clothes")
	while workers[2].carried == 0:
		await _wait(1)
	await _wait(3)
	_expect(view.frame_coords.x >= 8, "with a crate")
	await _save_picture("hauling")
	await _wait(400)
	var operator: WorkerView = manager._views[workers[0]]
	_expect(workers[0].is_on_duty and operator.frame_coords.x >= 8, "the operator works")
	_expect(campfire.input.get_count(&"wood") > 0 and view.visible, "and the campfire has wood")
	await _save_picture("working")
	await _press(KEY_P)
	_expect(_shows(screen, workers[0], "Operator: Smelter", "Working"), "the list says who works")
	await _save_picture("list")
	await _click_button(screen, "Petra", 0)
	_expect(not screen.visible and player.get_camera_point().distance_to(Grid.grid_to_screen(workers[2].position)) < 60.0, "clicking a name shows where they are")
	player.move_to(Vector2(65.5, 64.5))
	await _wait(3)
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	if DisplayServer.get_name() == "headless":
		await _click_building(smelter)
	else:
		# It looks for the real mouse.
		panel._open(smelter)
		await _wait(2)
	_expect(panel.visible and panel._notes.text.contains("Operator: Mara, working"), "the smelter's window shows its operator: %s" % panel._notes.text)
	await _save_picture("machine")
	panel.close()

	# Stopping in between, and all nine in the list.
	assigner.start(workers[0], _job(&"operator"))
	await _press(KEY_ESCAPE)
	_expect(not assigner.visible and not paused and workers[0].job != null, "Esc stops assigning, without the menu")
	for index: int in 6:
		_add_worker(_simulation, Vector2i(56, 56 + index / 3 * 4))
	shelter.input.clear()
	workers[1].meal_ticks = 1
	for index: int in 900:
		if workers[1].status == Worker.HUNGRY:
			break
		await _wait(1)
	await _press(KEY_P)
	_expect(screen._rows.size() == 9 and screen._rows[workers[1]].status.modulate == UiColors.RED, "nine rows, with problems in red")
	var panel_area: Rect2 = (screen.get_node("Panel") as Control).get_global_rect()
	# Without a window, texts are higher.
	_expect(DisplayServer.get_name() == "headless" or root.get_visible_rect().encloses(panel_area), "and they fit: %s in %s" % [panel_area, root.get_visible_rect()])
	await _save_picture("nine")
	await _press(KEY_J)
	_expect(not screen.visible and (_main.get_node("Interface/JournalScreen") as Control).visible, "J goes to the journal")
	await _press(KEY_P)
	_expect(screen.visible and not (_main.get_node("Interface/JournalScreen") as Control).visible, "and P back")
	await _press(KEY_P)
	shelter.input.add(&"food", 10)
	shelter.input.add(&"clean_water", 10)
	_simulation.clock.ticks = 2 * DAY + NIGHT
	await _wait(600)
	_expect(workers[0].status == Worker.SLEEPING and not operator.visible, "at night they are in the shelter")
	SaveManager.save_game(_simulation, _save_path)
	(_main.get_node("BuildingManager") as BuildingManager).load_game(_save_path)
	await _wait(5)
	_expect(manager._views.size() == 9 and _simulation.workers.get_all().all(func(worker: Worker) -> bool: return manager._views.has(worker)), "loading shows the loaded ones")
	(_main.get_node("BuildingManager") as BuildingManager).load_game("res://tests/data/save_v21.json")
	await _wait(5)
	_expect(manager._views.is_empty(), "and none in an older game")
	await _press(KEY_F1)
	await _wait(3)
	await _save_picture("controls")
	_main.free()
	DirAccess.remove_absolute(_save_path)


func _test_without_workers() -> void:
	_main = MainMenu.create_game(WorldData.new())
	root.add_child(_main)
	var screen: WorkersScreen = _main.get_node("Interface/WorkersScreen")
	await _wait(2)
	await _press(KEY_P)
	_expect(screen.visible and screen._nobody.text == "This game has no workers.", "a game without workers says so")
	_main.free()


func _shows(screen: WorkersScreen, worker: Worker, job: String, status: String) -> bool:
	return screen._rows[worker].job.text == job and screen._rows[worker].status.text == status


func _click_button(screen: WorkersScreen, text: String, index: int) -> void:
	var buttons: Array[Node] = screen._list.find_children("", "Button", true, false).filter(func(button: Button) -> bool: return button.text == text)
	await _click_control(buttons[index])


func _click_control(control: Control) -> void:
	await _wait(2)
	await _click(control.get_global_rect().get_center())


func _move_to(machine: MachineState) -> void:
	await _wait(2)
	var point: Vector2 = Grid.get_footprint_center(machine.building.get_footprint())
	await _move_mouse((_main as Node2D).get_canvas_transform() * point)


func _click_building(machine: MachineState) -> void:
	await _wait(2)
	await _click((_main as Node2D).get_canvas_transform() * Grid.get_footprint_center(machine.building.get_footprint()))


## In the units of the interface.
func _move_mouse(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	Input.parse_input_event(event)
	await _wait(2)


func _click(point: Vector2) -> void:
	await _move_mouse(point)
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = is_pressed
		event.position = root.get_final_transform() * point
		event.global_position = event.position
		Input.parse_input_event(event)
		await _wait(2)


func _press(keycode: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.pressed = is_pressed
		Input.parse_input_event(event)
		await _wait(2)


func _save_picture(picture: String) -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if not arguments.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [arguments[0], picture])


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _create(has_workers: bool = true) -> Simulation:
	var simulation := Simulation.new(WorldData.new())
	if has_workers:
		simulation.workers.turn_on()
	simulation.free_building = true
	simulation.exploration.reveal(Vector2i(64, 64), 60)
	# Bare ground, so that places in the tests are free.
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		if Rect2i(50, 50, 60, 40).has_point(gatherable.tile):
			simulation.gatherables.set_exists(gatherable.tile, false)
	return simulation


## With a bed at `near`, on a morning when nobody else is due.
func _add_worker(simulation: Simulation, near: Vector2i) -> Worker:
	var shelter: PlacedBuilding = simulation.buildings.get_at(near)
	if shelter == null:
		shelter = _place(simulation, &"shelter", near).building
	simulation.machines[shelter.id].input.add(&"food", 10)
	simulation.machines[shelter.id].input.add(&"clean_water", 10)
	simulation.clock.ticks = maxi(simulation.clock.ticks, 2 * DAY)
	simulation.workers._next_arrival = 0
	var count: int = simulation.workers.get_all().size()
	simulation.workers._welcome_next()
	simulation.workers._next_arrival = 1000 * DAY
	return simulation.workers.get_all()[-1] if simulation.workers.get_all().size() > count else null


func _job(id: StringName) -> WorkerJob:
	return _settings.find_job(id)


func _place(simulation: Simulation, id: StringName, tile: Vector2i) -> MachineState:
	for radius: int in 8:
		for near: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, Vector2i.ONE).grow(radius)):
			var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), near, 0)
			if building != null:
				return simulation.machines[building.id]
	_expect(false, "%s fits at %s" % [id, tile])
	return null


## Everywhere, with the player and the haulers.
func _count(simulation: Simulation, item_id: StringName) -> int:
	var count: int = simulation.player_inventory.get_count(item_id)
	for machine: MachineState in simulation.machines.values():
		count += machine.input.get_count(item_id) + (0 if machine.is_storage() else machine.output.get_count(item_id))
	for worker: Worker in simulation.workers.get_all():
		count += worker.carried if worker.item == item_id else 0
	return count


func _keep_fed(simulation: Simulation) -> void:
	for machine: MachineState in simulation.machines.values():
		if machine.definition.is_shelter:
			machine.input.add(&"food", 10)
			machine.input.add(&"clean_water", 10)


func _tick(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.survival.set_all(100)
		simulation.tick()


## Only the last 50 ticks really pass.
func _skip_to(simulation: Simulation, ticks: int) -> void:
	_keep_fed(simulation)
	simulation.clock.ticks = maxi(simulation.clock.ticks, ticks - 50)
	_run_until(simulation, ticks)


func _run_until(simulation: Simulation, ticks: int) -> void:
	while simulation.clock.ticks < ticks:
		_tick(simulation, 1)


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(simulation.to_dictionary())))


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	_failures += int(not condition)
