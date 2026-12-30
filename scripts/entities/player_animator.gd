class_name PlayerAnimator
extends Sprite2D
## Shows what the player is doing. Only looks at the simulation, and never
## changes it.

## The player hit something while gathering. `effect` is what to show there.
signal struck(tile: Vector2i, effect: StringName)
signal hammered(point: Vector2)

const COLLAPSE := &"collapse"
## So that a swing never seems to end before its item is there.
const ALMOST_ONE := 0.9999

var _runner: SimulationRunner
## What plays once now, or an empty name.
var _action: StringName = &""
var _action_time: float = 0.0
var _walk_time: float = 0.0
var _idle_time: float = 0.0
## Row of the sheets, from facing down (0) through right (2) to facing up (4).
## Facing left mirrors facing right.
var _row: int = 0
## Which swing for the current item this is, or -1 if not gathering.
var _swing: int = -1
## The first swing starts with raising the tool. Later ones start with the hit
## of the one before.
var _is_first_swing: bool = true
## Progress left over from the item before, with faster tools. Swings start there.
var _carried: float = 0.0


func setup(runner: SimulationRunner) -> void:
	_runner = runner
	material = GearColors.create_material()
	_runner.simulation.item_gathered.connect(_on_item_gathered.unbind(1))
	_runner.simulation.ruin_searched.connect(_on_ruin_searched)
	_runner.simulation.prop_dismantled.connect(_on_item_gathered.unbind(1))
	_runner.simulation.prop_repaired.connect(_on_item_gathered.unbind(1))


## Call once per physics frame. `direction` is where the player walks, or zero.
func animate(direction: Vector2, delta: float) -> void:
	if is_collapsing():
		_continue_action(delta)
		return
	# In a vehicle, its picture shows the player.
	visible = not _runner.simulation.is_sleeping and _runner.simulation.vehicles.driven == null
	if not direction.is_zero_approx():
		_action = &""
		_stop_swinging()
		_face(direction)
		_walk_time += delta * _runner.simulation.get_walk_speed()
		_show_time(&"walk", _walk_time)
		_idle_time = 0.0
		return
	_walk_time = 0.0
	if not _action.is_empty():
		_stop_swinging()
		_continue_action(delta)
	elif _runner.simulation.is_gathering and _runner.simulation.gathering.is_busy:
		_swing_tool()
	else:
		_stop_swinging()
		_idle_time += delta
		_show_time(&"idle", _idle_time)
		return
	_idle_time = 0.0


## Lets the same animation finish if it is already playing. `toward` is a point
## to face.
func play_once(id: StringName, toward: Vector2 = global_position) -> void:
	if is_collapsing() or _action == id:
		return
	_action = id
	_action_time = 0.0
	_face_point(toward)


func collapse() -> void:
	_action = COLLAPSE
	_action_time = 0.0
	visible = true
	_show_time(COLLAPSE, 0.0)


func is_collapsing() -> bool:
	return _action == COLLAPSE


## Stops everything.
func reset() -> void:
	_action = &""
	_stop_swinging()


func _continue_action(delta: float) -> void:
	var animation: SheetAnimation = AnimationCatalog.find(_action)
	var last_frame: int = animation.get_frame(_action_time) if _action_time > 0.0 else -1
	_show_time(_action, _action_time)
	_action_time += delta
	var hit_frame: int = animation.hit_frame - 1
	if hit_frame >= 0 and last_frame < hit_frame and animation.get_frame(_action_time) >= hit_frame:
		var point: Vector2 = animation.hit_points[_row]
		hammered.emit(global_position + Vector2(-point.x if flip_h else point.x, point.y))
	if _action_time >= animation.get_seconds():
		_action = &""


## Follows the progress of the current item, so that the last hit is always when
## it is gathered.
func _swing_tool() -> void:
	var gathering: Gathering = _runner.simulation.gathering
	var tile: Vector2i = gathering.target
	var definition: GatherTargetDefinition = gathering.get_target_definition(tile)
	_face_point(Grid.get_footprint_center(gathering.get_target_footprint()))

	var per_tick: float = gathering.get_target_speed()
	var ticks: float = gathering.duration / per_tick
	var seconds: float = ticks / (Simulation.TICKS_PER_SECOND * _runner.get_current_speed())
	var swings: int = maxi(1, roundi(seconds / _runner.simulation.player_settings.swing_seconds))
	var progress: float = gathering.progress + _runner.get_tick_fraction() * per_tick
	var time: float = clampf((progress - _carried) / (gathering.duration - _carried), 0.0, ALMOST_ONE) * swings
	var swing := int(time)
	if _swing >= 0 and swing > _swing:
		_is_first_swing = false
		struck.emit(tile, definition.hit_effect)
	_swing = swing

	var animation: SheetAnimation = AnimationCatalog.find(definition.gather_animation)
	var hit_frame: int = animation.hit_frame - 1
	var share: float = time - swing
	if _is_first_swing:
		_show_frame(animation, int(share * hit_frame))
	else:
		_show_frame(animation, (hit_frame + int(share * animation.frame_count)) % animation.frame_count)


func _stop_swinging() -> void:
	_swing = -1
	_is_first_swing = true
	_carried = 0.0


func _on_item_gathered() -> void:
	_finish_item(_runner.simulation.gathering.target)


func _on_ruin_searched(ruin: RuinData.Ruin) -> void:
	_finish_item(ruin.tile)


func _finish_item(tile: Vector2i) -> void:
	_swing = 0
	_carried = _runner.simulation.gathering.progress
	_is_first_swing = false
	struck.emit(tile, _runner.simulation.gathering.get_target_definition(tile).hit_effect)


func _face_point(point: Vector2) -> void:
	# Directions on the ground are half as high as wide.
	var direction: Vector2 = (point - global_position) / Player.ISOMETRIC_SCALE
	if not direction.is_zero_approx():
		_face(direction)


func _face(direction: Vector2) -> void:
	_row = get_row(direction)
	flip_h = direction.x < 0.0


## The row of a sheet for a direction on the ground. Left mirrors right.
static func get_row(direction: Vector2) -> int:
	return roundi(Vector2.DOWN.angle_to(Vector2(absf(direction.x), direction.y)) / -(PI / 4.0))


func _show_time(id: StringName, time: float) -> void:
	var animation: SheetAnimation = AnimationCatalog.find(id)
	_show_frame(animation, animation.get_frame(time))


func _show_frame(animation: SheetAnimation, column: int) -> void:
	animation.show_on(self)
	GearColors.update(material, _runner.simulation.gear, animation.tool)
	frame_coords = Vector2i(column, _row if animation.row_count > 1 else 0)
