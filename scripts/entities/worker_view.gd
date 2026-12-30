class_name WorkerView
extends Sprite2D
## One worker, with a sheet for their job. Only looks at the simulation.

const COLUMNS := 12
const ROWS := 5
const FRAME_SIDE := 64.0
## Frames of each kind, and where standing and working start.
const FRAMES := 4
const IDLE := 4
const WORK := 8
## Those who wait at the same place stand beside each other, this many pixels
## apart, and step aside this fast.
const GAP := 15.0
const STEP_SPEED := 40.0
## The head in the frame of standing still.
const PORTRAIT := Rect2(IDLE * FRAME_SIDE + 18.0, 12.0, 28.0, 28.0)

var _worker: Worker
var _settings: WorkerSettings
var _time: float = 0.0
var _row: int = 0
var _aside := Vector2.ZERO


func setup(worker: Worker, settings: WorkerSettings) -> void:
	_worker = worker
	_settings = settings
	texture = get_sheet(worker, settings)
	hframes = COLUMNS
	vframes = ROWS
	centered = false
	offset = Vector2(-FRAME_SIDE / 2.0, -FRAME_SIDE)


## Those without a job wear the clothes of the first one.
static func get_sheet(worker: Worker, settings: WorkerSettings) -> Texture2D:
	return (worker.job if worker.job != null else settings.jobs[0]).sheets[worker.person.look]


static func get_portrait(worker: Worker, settings: WorkerSettings) -> Texture2D:
	var portrait := AtlasTexture.new()
	portrait.atlas = get_sheet(worker, settings)
	portrait.region = PORTRAIT
	return portrait


## Call once per frame.
func animate(simulation: Simulation, tick_fraction: float, delta: float) -> void:
	# Hidden by the shelter while asleep or in danger, and by the dark where the player hasn't been.
	visible = worker_is_outside() and simulation.exploration.is_explored(_worker.get_tile())
	if not visible:
		return
	texture = get_sheet(_worker, _settings)
	_time += delta
	var is_moving: bool = _worker.is_moving()
	var target := Vector2.ZERO
	if not is_moving and _worker.at == _worker.home:
		var place: int = _settings.people.find(_worker.person)
		target = Vector2((place % 3 - 1) * GAP, place / 3 * GAP / 2.0)
	_aside = _aside.move_toward(target, STEP_SPEED * delta)
	position = Grid.grid_to_screen(_worker.last_position.lerp(_worker.position, tick_fraction)) + _aside
	var frame_time: float = _time * _settings.walk_frames_per_second
	if is_moving:
		# Slower steps for those who walk slower.
		if _worker.job != null and _worker.flee_ticks == 0:
			frame_time *= _worker.job.walk_speed
		_face(Grid.grid_to_screen(_worker.position) - Grid.grid_to_screen(_worker.last_position))
		_show(WORK if _worker.carried > 0 else 0, frame_time)
	elif _worker.carried > 0:
		_show(WORK, 0.0)
	elif _is_busy(simulation):
		var footprint: Rect2i = simulation.buildings.get_by_id(_worker.at).get_footprint()
		_face(Grid.get_footprint_center(footprint) - position)
		_show(WORK, _time * _settings.work_frames_per_second)
	else:
		_show(IDLE, _time * _settings.idle_frames_per_second)


func worker_is_outside() -> bool:
	return not [Worker.SLEEPING, Worker.HIDING].has(_worker.status)


## Operators rest while their machine stands still.
func _is_busy(simulation: Simulation) -> bool:
	if not _worker.is_on_duty or not simulation.machines.has(_worker.at):
		return false
	return simulation.machines[_worker.at].status == MachineState.Status.WORKING


func _face(direction: Vector2) -> void:
	# Directions on the ground are half as high as wide.
	var on_ground: Vector2 = direction / Player.ISOMETRIC_SCALE
	if not on_ground.is_zero_approx():
		_row = PlayerAnimator.get_row(on_ground)
		flip_h = on_ground.x < 0.0


func _show(first: int, frame_time: float) -> void:
	frame_coords = Vector2i(first + int(frame_time) % FRAMES, _row)
