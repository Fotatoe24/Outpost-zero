extends PlayerBot
## Checks that the player's animations fit what happens: hits land when items are
## gathered, moving cancels, dying waits for the collapse, and gathering is as
## fast as its data says.

var _animator: PlayerAnimator
var _effects: ActionEffects
## Every hit: [tick, tile, effect].
var _hits: Array[Array] = []
## Clock ticks at which an item was gathered.
var _items: Array[int] = []
## What was shown right after each item.
var _shown: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	_test_data()
	await _start_game()
	_animator = _player.animator
	_effects = _main.get_node("ActionEffects")
	_animator.struck.connect(func(tile: Vector2i, effect: StringName) -> void: _hits.append([_simulation.clock.ticks, tile, effect]))
	_simulation.item_gathered.connect(func(_id: StringName) -> void: _items.append(_simulation.clock.ticks))
	_simulation.exploration.reveal(WorldData.START_TILE, 200)
	await _test_standing_and_walking()
	await _test_gathering()
	await _test_ruin()
	await _test_fast_speed()
	await _test_building()
	await _test_eating()
	await _test_sleeping()
	await _test_dying()
	print("%d failures" % _failures)
	quit(_failures)


func _test_data() -> void:
	for animation: SheetAnimation in AnimationCatalog.get_all():
		var size: Vector2 = animation.sheet.get_size() / Vector2(animation.frame_count, animation.row_count)
		var expected := Vector2(64, 64)
		if String(animation.id).begins_with("fx_"):
			expected = Vector2(32, 32)
		elif animation.id == &"walk":
			expected = Vector2(32, 48)
		_expect(size == expected, "%s has frames of %s" % [animation.id, size])
	var targets: Array[GatherTargetDefinition] = []
	targets.append_array(GatherableCatalog.get_all())
	targets.append_array(DepositCatalog.get_all())
	targets.append_array(RuinCatalog.get_all())
	_expect(targets.all(func(target: GatherTargetDefinition) -> bool:
		return AnimationCatalog.find(target.gather_animation).hit_frame > 0 and AnimationCatalog.find(target.hit_effect) != null), "everything has an animation with a hit, and an effect")


func _test_standing_and_walking() -> void:
	await _wait(5)
	_expect(_get_shown() == "idle" and _animator.offset == Vector2(-32, -64), "standing: idle")
	var frames: Dictionary[int, bool] = {}
	for index: int in 120:
		await _wait(1)
		frames[_animator.frame_coords.x] = true
	_expect(frames.size() == 4, "standing: loops")
	var rows: Array[String] = []
	for keys: Array in [[KEY_S], [KEY_S, KEY_D], [KEY_D], [KEY_D, KEY_W], [KEY_W], [KEY_W, KEY_A], [KEY_A], [KEY_A, KEY_S]]:
		_hold_keys(keys)
		await _wait(4)
		rows.append("%d%s" % [_animator.frame_coords.y, "L" if _animator.flip_h else ""])
		_expect(_get_shown() == "walk" and _animator.offset == Vector2(-16, -48), "walking %s" % rows.back())
	_hold_keys([])
	_expect(rows == ["0", "1", "2", "3", "4", "3L", "2L", "1L"], "walking: 8 directions %s" % [rows])


func _test_gathering() -> void:
	for case: Array in [
		[&"tree", "chop", 5, &"fx_wood"], [&"rock", "mine", 5, &"fx_stone"],
		[&"berry_bush", "pick", 2, &"fx_leaf"], [&"scrap_pile", "pick", 2, &"fx_spark"],
	]:
		var target: GatherableData.Gatherable = _find(case[0])
		_player.move_to(Vector2(target.tile) + Vector2(1.5, 0.5))
		await _wait(8)
		_expect(_simulation.gathering.target == target.tile, "%s: in reach" % case[0])
		await _gather_for(target.definition.amount * 30 + 12)
		var name: String = case[0]
		_expect(_items.size() == target.definition.amount, "%s: all items" % name)
		_expect(_get_gaps(_items) == [5], "%s: 0.5 s per item %s" % [name, _get_gaps(_items)])
		_expect(_hits.map(func(hit: Array) -> int: return hit[0]) == _items, "%s: one hit per item, at the same time" % name)
		_expect(_hits.all(func(hit: Array) -> bool: return hit[1] == target.tile and hit[2] == case[3]), "%s: the right effect" % name)
		# The target is up and to the left.
		_expect(_shown.all(func(shown: String) -> bool: return shown == "%s %d 3L" % [case[1], case[2]]), "%s: shows the hit, facing it %s" % [name, _shown])
		_expect(_was_shaken, "%s: shakes 1 to 2 px, then rests" % name)
	var tile: Vector2i = _find_deposit()
	_player.move_to(Vector2(tile) + Vector2(0.5, 0.5))
	await _wait(8)
	await _gather_for(300)
	_expect(_items.size() == 3 and _get_gaps(_items) == [15], "deposit: 1.5 s per item")
	_expect(_hits.size() >= 9 and _get_gaps(_hits.map(func(hit: Array) -> int: return hit[0])) == [5], "deposit: three even swings per item (%d hits)" % _hits.size())
	_expect(_items.all(func(tick: int) -> bool: return _hits.any(func(hit: Array) -> bool: return hit[0] == tick)), "deposit: every item with a hit")
	_expect(_shown.all(func(shown: String) -> bool: return shown.begins_with("mine 5")), "deposit: mined %s" % [_shown])
	await _wait(60)
	_expect(_effects.get_child_count() == 1, "effects remove themselves")
	_expect(_main.get_node("WorldManager").find_children("*", "Sprite2D", false, false).is_empty(), "and so does the copy of a deposit")
	# Moving cancels.
	_set_key(KEY_E, true)
	await _wait(20)
	_expect(_get_shown() == "mine", "mining")
	_hold_keys([KEY_D])
	await _wait(2)
	_expect(_get_shown() == "walk", "walking cancels it")
	_hold_keys([])
	_set_key(KEY_E, false)
	await _wait(10)
	_expect(_get_shown() == "idle", "letting go stops it")


func _test_ruin() -> void:
	var ruin: RuinData.Ruin = _simulation.ruins.get_all()[0]
	_player.move_to(Vector2(ruin.tile) + Vector2(1.0, 2.6))
	await _wait(8)
	await _gather_for(330)
	_expect(ruin.is_searched and _hits.size() == 10, "ruin: 10 swings in 5 seconds (%d)" % _hits.size())
	_expect(_hits.all(func(hit: Array) -> bool: return hit[2] == &"fx_spark"), "ruin: sparks")


## With T, and with faster tools, hits still belong to items.
func _test_fast_speed() -> void:
	var runner: SimulationRunner = _main.get_node("SimulationRunner")
	runner.speed = SimulationRunner.FAST_SPEED
	_player.move_to(Vector2(_find_deposit()) + Vector2(0.5, 0.5))
	await _wait(3)
	await _gather_for(120)
	_expect(_items.size() > 10 and _hits.size() == _items.size(), "10x speed: %d items, %d hits" % [_items.size(), _hits.size()])
	runner.speed = SimulationRunner.NORMAL_SPEED
	_simulation.gathering.speed = 1.5
	var tree: GatherableData.Gatherable = _find(&"tree")
	_player.move_to(Vector2(tree.tile) + Vector2(1.5, 0.5))
	await _wait(8)
	await _gather_for(150)
	_expect(_items.size() == 5 and _hits.size() == 5, "faster tools: %d items, %d hits" % [_items.size(), _hits.size()])
	_expect(_shown.all(func(shown: String) -> bool: return shown.begins_with("chop 5")), "faster tools: %s" % [_shown])
	_simulation.gathering.speed = 1.0


func _test_building() -> void:
	_simulation.free_building = true
	var place := Vector2i(64, 78)
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(place, Vector2i.ONE).grow(6)):
		_simulation.gatherables.clear(tile)
	_player.move_to(Vector2(place) + Vector2(0.5, 0.5))
	await _wait(40)
	var placer: BuildingPlacer = _main.get_node("BuildingPlacer")
	placer._select(BuildingCatalog.find(&"workbench"))
	placer._place_at(place + Vector2i(2, 0))
	placer.cancel()
	await _wait(2)
	_expect(_get_effects() == [&"fx_dust"], "placing: dust %s" % [_get_effects()])
	await _expect_once("hammer", 30, "placing")
	_expect(_animator.frame_coords.y == 1 or _get_shown() == "idle", "placing: faces it")
	_expect(_get_effects().has(&"fx_spark"), "placing: sparks")
	await _wait(40)
	_simulation.upgrade_building(_simulation.buildings.get_at(place + Vector2i(2, 0)).id)
	await _wait(2)
	_expect(_get_effects().is_empty(), "upgrading: no dust")
	await _expect_once("hammer", 30, "upgrading")
	_simulation.free_building = false
	await _wait(40)


func _test_eating() -> void:
	for case: Array in [[&"food", KEY_F, "eat"], [&"clean_water", KEY_G, "drink"]]:
		_simulation.player_inventory.remove(case[0], _simulation.player_inventory.get_count(case[0]))
		_simulation.survival.set_all(40)
		await _press(case[1])
		_expect(_get_shown() == "idle", "%s: not without anything to %s" % [case[2], case[2]])
		_simulation.player_inventory.add(case[0], 2)
		_simulation.survival.set_all(40)
		await _press(case[1])
		await _expect_once(case[2], 48, case[2])
		_simulation.survival.set_all(40)
		await _press(case[1])
		_hold_keys([KEY_A])
		await _wait(2)
		_hold_keys([])
		await _wait(2)
		_expect(_get_shown() == "idle", "%s: moving cancels it" % case[2])
	_simulation.survival.set_all(100)


func _test_sleeping() -> void:
	_simulation.free_building = true
	var shelter: PlacedBuilding = _simulation.place_building(BuildingCatalog.find(&"shelter"), Vector2i(66, 80), 0)
	_simulation.free_building = false
	_player.move_to(Vector2(67.0, 82.6))
	_simulation.clock.ticks = 4500
	await _wait(8)
	var sleep: EffectSprite = _effects._sleep
	_expect(_animator.visible and not sleep.visible, "awake: visible")
	_set_key(KEY_E, true)
	await _wait(12)
	_expect(_simulation.is_sleeping and not _animator.visible and sleep.visible, "sleeping: hidden, with the effect")
	var above: Vector2 = Grid.get_footprint_center(shelter.get_footprint()) - sleep.position
	_expect(above.x == 0.0 and above.y > 20.0, "sleeping: the effect is over the shelter (%d px)" % above.y)
	_set_key(KEY_E, false)
	await _wait(12)
	_expect(_animator.visible and not sleep.visible and _get_shown() == "idle", "awake again")
	_simulation.clock.ticks = 6000


func _test_dying() -> void:
	var place: Vector2 = Vector2(60.5, 78.5)
	_player.move_to(place)
	await _wait(5)
	_set_key(KEY_E, true)
	_hold_keys([KEY_D])
	await _wait(2)
	var before: Vector2 = _player.global_position
	_simulation._respawn_player()
	var back: Vector2 = _simulation.player_position
	_expect(back.distance_to(place) > 3.0, "dying: the simulation brings the player back at once")
	var message: Control = _main.get_node("Interface/SurvivalPanel")._death
	var frames: int = 0
	var stayed: bool = true
	var last: Array[int] = []
	while _animator.is_collapsing() and frames < 300:
		await _wait(1)
		frames += 1
		if _animator.is_collapsing():
			stayed = stayed and _player.global_position.distance_to(before) < 5.0 and _get_shown() == "collapse" and _simulation.player_position == back and not message.visible
			last.append(_animator.frame_coords.x)
	_expect(stayed, "dying: collapses on the spot, whatever is pressed")
	_expect(absi(frames - 105) <= 3, "dying: 0.75 s and 1 s more (%d frames)" % frames)
	_expect(last.count(5) >= 60, "dying: holds the last frame (%d frames)" % last.count(5))
	_hold_keys([])
	_set_key(KEY_E, false)
	await _wait(3)
	_expect(message.visible, "dying: the message comes afterwards")
	_expect(Grid.screen_to_grid(_player.global_position).distance_to(back) < 0.6 and _get_shown() == "idle", "dying: then is back")
	# Loading in the middle of it.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_simulation.to_dictionary()))
	_simulation._respawn_player()
	await _wait(10)
	_expect(_simulation.load_dictionary(saved), "loads while collapsing")
	(_main.get_node("BuildingManager") as BuildingManager).place_player()
	await _wait(2)
	_expect(_get_shown() == "idle", "loading ends the collapse")


var _was_shaken: bool = false


## Holds E for some frames and records what happens.
func _gather_for(frames: int) -> void:
	_hits.clear()
	_items.clear()
	_shown.clear()
	var target: Vector2i = _simulation.gathering.target
	var view: GatherableView = _main.get_node("GatherableManager")._views.get(target)
	var farthest: float = 0.0
	_set_key(KEY_E, true)
	for index: int in frames:
		var count: int = _items.size()
		await _wait(1)
		if _items.size() > count:
			_shown.append("%s %d %d%s" % [_get_shown(), _animator.frame_coords.x + 1, _animator.frame_coords.y, "L" if _animator.flip_h else ""])
		if view != null:
			farthest = maxf(farthest, absf(view._sprite.position.x))
	_set_key(KEY_E, false)
	await _wait(20)
	_was_shaken = view != null and farthest >= 1.0 and farthest <= 2.0 and view._sprite.position == Vector2.ZERO


## Checks that an animation is shown for about some frames, and then not again.
func _expect_once(id: String, frames: int, description: String) -> void:
	var shown: int = 0
	for index: int in 90:
		if _get_shown() == id:
			shown += 1
		elif shown > 0:
			break
		if id == "hammer" and _get_effects().has(&"fx_spark"):
			frames = mini(frames, 30)
			await _wait(1)
			_expect(_animator.frame_coords.x == 3 and _get_shown() == id, "%s: sparks in the hit frame" % description)
			_expect(_player.global_position.distance_to(_effects.get_child(-1).position) < 45.0, "%s: sparks at the hammer" % description)
			return
		await _wait(1)
	_expect(absi(shown - frames) <= 8 and _get_shown() == "idle", "%s: once (%d frames)" % [description, shown])


func _get_shown() -> String:
	return _animator.texture.resource_path.get_file().trim_prefix("player_").trim_suffix(".png")


func _get_effects() -> Array[StringName]:
	var ids: Array[StringName] = []
	for effect: EffectSprite in _effects.get_children():
		if effect != _effects._sleep:
			ids.append(effect.animation.id)
	return ids


## The different distances between numbers that follow each other.
func _get_gaps(numbers: Array) -> Array:
	var gaps: Array = []
	for index: int in range(1, numbers.size()):
		if not gaps.has(numbers[index] - numbers[index - 1]):
			gaps.append(numbers[index] - numbers[index - 1])
	return gaps


## A full one that can be reached from its right side with nothing nearer.
func _find(id: StringName) -> GatherableData.Gatherable:
	for gatherable: GatherableData.Gatherable in _simulation.gatherables.get_all():
		if gatherable.definition.id != id or gatherable.is_empty():
			continue
		var is_alone: bool = true
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(gatherable.tile, Vector2i.ONE).grow(3)):
			if tile != gatherable.tile and (not _simulation.world_data.has_tile(tile) or _simulation.is_solid(tile) or _simulation.world_data.get_deposit_index(tile) >= 0):
				is_alone = false
		if is_alone:
			return gatherable
	return null


func _find_deposit() -> Vector2i:
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i(40, 40), Vector2i(48, 48))):
		var around := Rect2i(tile, Vector2i.ONE).grow(1)
		if _simulation.world_data.get_deposit_under(around) != null and not Grid.get_footprint_tiles(around).any(_simulation.is_solid):
			return tile
	return Vector2i(-1, -1)
