extends SceneTree
## Plays a new game from an empty inventory to a working first drill, using only
## simulated keys and mouse. Run with --fixed-fps 60 to go faster than real time.

const KEYS: Dictionary[Vector2i, Array] = {
	Vector2i.RIGHT: [KEY_D, KEY_S], Vector2i.DOWN: [KEY_A, KEY_S],
	Vector2i.LEFT: [KEY_A, KEY_W], Vector2i.UP: [KEY_D, KEY_W],
}
const GENERATOR := Vector2i(62, 66)
const SMELTER := Vector2i(64, 66)
const WORKBENCH := Vector2i(67, 66)
const DRILL := Vector2i(57, 62)
const TIME_LIMIT_SECONDS := 1200

var _failures: int = 0
var _ticks: int = 0
var _held: Array = []
var _main: Node
var _simulation: Simulation
var _player: Player


func _initialize() -> void:
	_run()


func _run() -> void:
	_main = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	_player = _main.get_node("Entities/Player")
	await _wait(5)
	_expect(_simulation.player_inventory.get_total() == 0, "starts with nothing")
	await _build(&"workbench", WORKBENCH)
	_expect(_simulation.buildings.get_all().is_empty(), "can't build without items")

	await _gather(&"wood", 20)
	await _gather(&"stone", 35)
	await _gather(&"scrap", 15)
	_report("gathered 20 wood, 35 stone and 15 scrap")
	await _mine(&"coal", 3)
	await _mine(&"iron_ore", 6)
	_report("mined 3 coal and 6 iron ore")

	await _walk_to(Vector2i(65, 65))
	var paid: Dictionary = {&"wood": 20, &"stone": 30, &"scrap": 15}
	var before: Dictionary = {}
	for item_id: StringName in paid:
		before[item_id] = _simulation.player_inventory.get_count(item_id)
	await _build(&"generator", GENERATOR)
	await _build(&"smelter", SMELTER)
	await _build(&"workbench", WORKBENCH)
	_expect(_simulation.buildings.get_all().size() == 3, "generator, smelter and workbench built")
	var left: Inventory = _simulation.player_inventory
	for item_id: StringName in paid:
		_expect(left.get_count(item_id) == before[item_id] - paid[item_id], "%d %s paid" % [paid[item_id], item_id])
	await _use(GENERATOR, 0, "_insert_buttons")
	await _use(SMELTER, 0, "_insert_buttons")
	await _wait_until(func() -> bool: return _machine(SMELTER).output.get_total() == 6)
	_report("smelted 6 ingots")
	await _use(SMELTER, 1, "_take_buttons")
	await _use(WORKBENCH, 0, "_insert_buttons")
	await _wait_until(func() -> bool: return _machine(WORKBENCH).output.get_total() == 3)
	await _use(WORKBENCH, 1, "_take_buttons")
	_report("made 3 mechanical components")
	var stone: int = left.get_count(&"stone")
	await _build(&"drill", DRILL)
	_expect(_simulation.buildings.get_at(DRILL) != null, "drill built")
	_expect(left.get_count(&"mechanical_component") == 0 and left.get_count(&"stone") == stone - 5, "drill paid")
	await _wait_until(func() -> bool: return _machine(DRILL).output.get_count(&"iron_ore") == 1)
	_expect(_machine(DRILL).output.get_count(&"iron_ore") == 1, "drill mined iron ore")
	_report("first ore from the drill")
	print("%d failures" % _failures)
	quit(_failures)


func _gather(item_id: StringName, amount: int) -> void:
	while _simulation.player_inventory.get_count(item_id) < amount:
		var is_wanted := func(tile: Vector2i) -> bool:
			for next: Vector2i in Grid.DIRECTIONS:
				var found: GatherableData.Gatherable = _simulation.gatherables.get_at(tile + next)
				if found != null and not found.is_empty() and found.definition.item_id == item_id:
					return true
			return false
		await _walk_path(_find_path(is_wanted))
		await _hold_gather(item_id, amount)


func _mine(item_id: StringName, amount: int) -> void:
	await _walk_path(_find_path(func(tile: Vector2i) -> bool:
		var deposit: DepositDefinition = _simulation.world_data.get_deposit_under(Rect2i(tile, Vector2i.ONE))
		return deposit != null and deposit.item_id == item_id
	))
	await _hold_gather(item_id, amount)


## Until there are enough, or nothing is left here.
func _hold_gather(item_id: StringName, amount: int) -> void:
	_set_key(KEY_E, true)
	await _wait(3)
	while _simulation.gathering.target != Gathering.NO_TILE and _is_in_time():
		if _simulation.player_inventory.get_count(item_id) >= amount:
			break
		await _wait(1)
	_set_key(KEY_E, false)
	await _wait(2)


## Shortest way to the nearest tile that satisfies a condition.
func _find_path(is_goal: Callable) -> Array[Vector2i]:
	var start: Vector2i = Grid.screen_to_tile(_player.global_position)
	var came_from: Dictionary[Vector2i, Vector2i] = {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var tile: Vector2i = queue.pop_front()
		if is_goal.call(tile):
			var path: Array[Vector2i] = [tile]
			while path[0] != start:
				path.push_front(came_from[path[0]])
			return path
		for step: Vector2i in Grid.DIRECTIONS:
			var next: Vector2i = tile + step
			if Grid.is_tile_in_map(next) and not came_from.has(next) and not _simulation.is_solid(next):
				came_from[next] = tile
				queue.append(next)
	_expect(false, "a way exists")
	return []


func _walk_to(goal: Vector2i) -> void:
	await _walk_path(_find_path(func(tile: Vector2i) -> bool: return tile == goal))


func _walk_path(path: Array[Vector2i]) -> void:
	for tile: Vector2i in path:
		var center: Vector2 = Vector2(tile) + Vector2(0.5, 0.5)
		while _is_in_time():
			var distance: Vector2 = center - Grid.screen_to_grid(_player.global_position)
			var step := Vector2i.ZERO
			if absf(distance.x) > 0.1:
				step = Vector2i(signi(int(signf(distance.x))), 0)
			elif absf(distance.y) > 0.1:
				step = Vector2i(0, signi(int(signf(distance.y))))
			_hold_keys(KEYS.get(step, []))
			if step == Vector2i.ZERO:
				break
			await _wait(1)
	_hold_keys([])
	await _wait(2)


func _hold_keys(keys: Array) -> void:
	for key: Key in _held:
		if not keys.has(key):
			_set_key(key, false)
	for key: Key in keys:
		if not _held.has(key):
			_set_key(key, true)
	_held = keys.duplicate()


func _build(id: StringName, tile: Vector2i) -> void:
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	await _click(bar._buttons[BuildingCatalog.find(id)].get_global_rect().get_center())
	await _click_tile(tile)
	await _press(KEY_ESCAPE)


## Opens a machine's panel and presses the "all" button in one of its rows.
func _use(tile: Vector2i, row: int, buttons: String) -> void:
	await _click_tile(tile)
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	_expect(panel.visible, "panel of %s opens" % _machine(tile).definition.id)
	await _wait(2)
	var button: Button = panel._rows[row].get(buttons)[1]
	await _click(button.get_global_rect().get_center())
	await _press(KEY_ESCAPE)


func _machine(tile: Vector2i) -> MachineState:
	return _simulation.machines[_simulation.buildings.get_at(tile).id]


func _click_tile(tile: Vector2i) -> void:
	await _click(root.get_canvas_transform() * Grid.tile_to_screen(tile))


func _click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * point
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(3)
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = is_pressed
		event.position = motion.position
		event.global_position = motion.position
		Input.parse_input_event(event)
		await _wait(2)


func _press(key: Key) -> void:
	_set_key(key, true)
	await _wait(2)
	_set_key(key, false)
	await _wait(2)


func _set_key(key: Key, is_pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = is_pressed
	Input.parse_input_event(event)


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame
		_ticks += 1


func _wait_until(condition: Callable) -> void:
	while not condition.call() and _is_in_time():
		await _wait(1)


## Ends the test if the game takes far too long, which means it is stuck.
func _is_in_time() -> bool:
	if _ticks < TIME_LIMIT_SECONDS * 60:
		return true
	_expect(false, "finished in time")
	quit(maxi(_failures, 1))
	return false


func _report(what: String) -> void:
	print("%4d s  %s" % [_ticks / 60, what])


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
