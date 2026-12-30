class_name PlayerBot
extends SceneTree
## Base for tests that play the game with simulated keys and mouse. Run them
## with --fixed-fps 60 to go faster than real time.

const KEYS: Dictionary[Vector2i, Array] = {
	Vector2i.RIGHT: [KEY_D, KEY_S], Vector2i.DOWN: [KEY_A, KEY_S],
	Vector2i.LEFT: [KEY_A, KEY_W], Vector2i.UP: [KEY_D, KEY_W],
}

var _time_limit_seconds: int = 1200
var _failures: int = 0
## Turned off to leave eating and drinking to the shelter.
var _eats_by_hand: bool = true
var _has_story: bool = false
var _ticks: int = 0
var _held: Array = []
var _main: Node
var _simulation: Simulation
var _player: Player


## In the world of older games if none is given.
func _start_game(world: WorldData = WorldData.new()) -> void:
	# Without a window, text is measured about twice as tall as it is. A smaller
	# font gives panels their real size, so they don't cover tiles to click.
	(load("res://scenes/ui/theme.tres") as Theme).default_font_size = 9
	root.size = Vector2i(1152, 648)
	# Bots don't read, and logs would cover tiles to click. Only for this run.
	GameSettings._file.set_value(GameSettings.GAME, "story", _has_story)
	_main = MainMenu.create_game(world)
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	_player = _main.get_node("Entities/Player")
	await _wait(5)


func _gather(item_id: StringName, amount: int) -> void:
	while _simulation.player_inventory.get_count(item_id) < amount:
		await _look_after_player()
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


## Not if all that is left is something else in the ground.
func _is_worth_gathering(item_id: StringName) -> bool:
	var target: Vector2i = _simulation.gathering.target
	if target == Gathering.NO_TILE or _simulation.gatherables.is_blocked(target):
		return target != Gathering.NO_TILE
	var deposit: DepositDefinition = _simulation.world_data.get_deposit_under(Rect2i(target, Vector2i.ONE))
	return deposit != null and deposit.item_id == item_id


## Walks to the front of a ruin and searches it.
func _search_ruin(tile: Vector2i) -> void:
	await _look_after_player()
	await _walk_to(tile + Vector2i(1, 2))
	_set_key(KEY_E, true)
	await _wait_until(func() -> bool: return _simulation.ruins.get_at(tile).is_searched)
	_set_key(KEY_E, false)


## Skips what comes once the Beacon has finished, and goes on playing.
func _skip_ending() -> void:
	var ending: EndingScreen = _main.get_node("EndingScreen")
	if ending.visible:
		await _wait(70)
		await _press(KEY_ESCAPE)
		_expect(ending.is_over(), "a key skips the ending")
		await _press(KEY_ESCAPE)
		_expect(not ending.visible and not paused, "and the game goes on")


## Until there are enough, or nothing is left here.
func _hold_gather(item_id: StringName, amount: int) -> void:
	_set_key(KEY_E, true)
	await _wait(3)
	while _is_worth_gathering(item_id) and _is_in_time():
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
	# Grows while it is read, which is faster than removing from its front.
	for tile: Vector2i in queue:
		if is_goal.call(tile):
			var path: Array[Vector2i] = [tile]
			while path[0] != start:
				path.push_front(came_from[path[0]])
			return path
		for step: Vector2i in Grid.DIRECTIONS:
			var next: Vector2i = tile + step
			if _simulation.world_data.has_tile(next) and not came_from.has(next) and not _simulation.is_solid(next):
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


## Clicks a building's category and then the building.
func _choose(definition: BuildingDefinition) -> void:
	var bar: BuildBar = _main.get_node("Interface/BuildBar")
	await _click(bar._tabs[definition.category].get_global_rect().get_center())
	await _click(bar._slots[definition].get_global_rect().get_center())


## Eats and drinks when needed, if the player has something.
func _look_after_player() -> void:
	if not _eats_by_hand:
		return
	var inventory: Inventory = _simulation.player_inventory
	if _simulation.survival.get_value(Survival.Need.FOOD) < 60.0 and inventory.get_count(&"food") > 0:
		await _press(KEY_F)
	if _simulation.survival.get_value(Survival.Need.WATER) < 60.0 and inventory.get_count(&"water") > 0:
		await _press(KEY_G)


func _build(id: StringName, tile: Vector2i) -> void:
	await _choose(BuildingCatalog.find(id))
	await _click_tile(tile)
	await _cancel()


## Opens a machine's window and clicks a slot to put in all of an item, or one.
func _insert(tile: Vector2i, item_id: StringName, is_all: bool = true) -> void:
	await _click_slot(tile, item_id, true, is_all)


## Opens a machine's window and clicks a slot to take all of an item.
func _take(tile: Vector2i, item_id: StringName) -> void:
	await _click_slot(tile, item_id, false, true)


func _click_slot(tile: Vector2i, item_id: StringName, is_insert: bool, is_all: bool) -> void:
	await _click_tile(tile)
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	_expect(panel.visible, "window of %s opens for %s" % [_machine(tile).definition.id, item_id])
	await _wait(2)
	var slot: ItemSlot = panel.get_insert_slot(item_id) if is_insert else panel.get_take_slot(item_id)
	if slot != null:
		_set_key(KEY_SHIFT, is_all)
		await _click(slot.get_global_rect().get_center())
		_set_key(KEY_SHIFT, false)
	await _cancel()


## Opens a machine's settings and presses the button with this text.
func _change_setting(tile: Vector2i, text: String) -> void:
	await _click_tile(tile)
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	_expect(panel.visible, "panel of %s opens for its settings" % _machine(tile).definition.id)
	await _click(panel._settings_button.get_global_rect().get_center())
	await _wait(2)
	for button: Button in panel._settings_tab.find_children("*", "Button", true, false):
		# Gear only shows its picture.
		if button.text == text or button.tooltip_text.begins_with(text + "\n"):
			await _click(button.get_global_rect().get_center())
			break
	await _cancel()


## Holds the mouse button from the first tile through all the others.
func _drag_conveyors(tiles: Array[Vector2i]) -> void:
	await _choose(BuildingCatalog.find(&"conveyor"))
	await _move_mouse(root.get_canvas_transform() * Grid.tile_to_screen(tiles[0]))
	_set_mouse_button(true)
	await _wait(3)
	for tile: Vector2i in tiles:
		await _move_mouse(root.get_canvas_transform() * Grid.tile_to_screen(tile))
	_set_mouse_button(false)
	await _cancel()


func _machine(tile: Vector2i) -> MachineState:
	return _simulation.machines[_simulation.buildings.get_at(tile).id]


func _click_tile(tile: Vector2i) -> void:
	await _click(root.get_canvas_transform() * Grid.tile_to_screen(tile))


func _click(point: Vector2) -> void:
	await _move_mouse(point)
	for is_pressed: bool in [true, false]:
		_set_mouse_button(is_pressed)
		await _wait(2)


func _move_mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * point
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(3)


func _set_mouse_button(is_pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = is_pressed
	event.position = root.get_final_transform() * root.get_mouse_position()
	event.global_position = event.position
	Input.parse_input_event(event)


## Closes whatever is open. With nothing open, Esc would pause the game.
func _cancel() -> void:
	var menu: PauseMenu = _main.get_node("Interface/PauseMenu")
	if menu.placer.is_active() or menu.panels.any(func(panel: Control) -> bool: return panel.visible):
		await _press(KEY_ESCAPE)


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


## Gives up after three minutes of game time, so failures show quickly.
func _wait_until(condition: Callable) -> void:
	var last_tick: int = _ticks + 180 * 60
	while not condition.call() and _ticks < last_tick:
		await _look_after_player()
		await _wait(1)


## Ends the test if the game takes far too long, which means it is stuck.
func _is_in_time() -> bool:
	if _ticks < _time_limit_seconds * 60:
		return true
	_expect(false, "finished in time")
	quit(maxi(_failures, 1))
	return false


func _report(what: String) -> void:
	print("%4d s  %s" % [_simulation.clock.ticks / Simulation.TICKS_PER_SECOND, what])


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
