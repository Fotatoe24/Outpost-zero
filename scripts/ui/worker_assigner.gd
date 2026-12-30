class_name WorkerAssigner
extends Control
## Lets the player click the buildings of a worker's new job. Any building on the
## screen will do, however far away the player is.

## The player has to choose what a hauler carries. Go on with choose_item().
signal item_needed(worker: Worker, items: Array[StringName])

const LINE_WIDTH := 2.0

@export var runner: SimulationRunner
@export var building_manager: BuildingManager
@export var build_bar: BuildBar
@export var placer: BuildingPlacer

var _worker: Worker
var _job: WorkerJob
var _targets: Array[int] = []
var _item: StringName
## The building under the mouse, or null.
var _pointed: PlacedBuilding

@onready var _prompt: Label = %Prompt


func _ready() -> void:
	runner.simulation.buildings.building_removed.connect(cancel.unbind(1))
	hide()


func _process(_delta: float) -> void:
	if not visible:
		return
	if placer.is_active() or build_bar.is_screen_open() or not runner.simulation.workers.get_all().has(_worker):
		cancel()
		return
	_pointed = null
	if get_viewport().gui_get_hovered_control() == null:
		_pointed = building_manager.get_building_at_point(building_manager.get_global_mouse_position())
	queue_redraw()


## Before the building placer and the machine's window, which would use the click.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.is_action_pressed("interact"):
		var click: Vector2 = (event as InputEventMouseButton).position
		_pick(building_manager.get_building_at_point(building_manager.get_canvas_transform().affine_inverse() * click))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel_build"):
		cancel()
		get_viewport().set_input_as_handled()


func start(worker: Worker, job: WorkerJob) -> void:
	_worker = worker
	_job = job
	_targets.clear()
	_item = &""
	_show_prompt()


func choose_item(item_id: StringName) -> void:
	_item = item_id
	_show_prompt()


func cancel() -> void:
	hide()


func _show_prompt() -> void:
	_prompt.text = _job.prompts[_targets.size()].format({
		"name": _worker.person.name, "item": ItemCatalog.find(_item).display_name.to_lower() if not _item.is_empty() else ""
	})
	show()


func _pick(building: PlacedBuilding) -> void:
	if building == null:
		return
	var simulation: Simulation = runner.simulation
	var targets: Array[int] = _targets.duplicate()
	targets.append(building.id)
	var problem: StringName = simulation.workers.get_job_problem(_worker, _job, targets, _item)
	if not problem.is_empty():
		build_bar.show_error(_describe_problem(problem))
		return
	_targets = targets
	if _targets.size() == _job.prompts.size():
		hide()
		simulation.workers.assign(_worker, _job, _targets, _item)
		build_bar.show_status(simulation.workers.settings.assigned_message.format({
			"name": _worker.person.name, "job": simulation.workers.describe_job(_worker)
		}))
		return
	var items: Array[StringName] = simulation.get_items_to_haul(simulation.machines[building.id])
	if items.is_empty():
		_targets.clear()
		build_bar.show_error(_describe_problem(Workers.NOTHING_TO_TAKE))
	elif items.size() == 1:
		choose_item(items[0])
	else:
		hide()
		item_needed.emit(_worker, items)


func _describe_problem(problem: StringName) -> String:
	return runner.simulation.workers.settings.problem_texts[problem].format({
		"reach": _job.reach, "item": ItemCatalog.find(_item).display_name.to_lower() if not _item.is_empty() else ""
	})


## Outlines of the building chosen first and the one under the mouse.
func _draw() -> void:
	var buildings: BuildingData = runner.simulation.buildings
	for id: int in _targets:
		_draw_outline(buildings.get_by_id(id), UiColors.BLUE)
	if _pointed != null and not _targets.has(_pointed.id):
		var targets: Array[int] = _targets.duplicate()
		targets.append(_pointed.id)
		var is_possible: bool = runner.simulation.workers.get_job_problem(_worker, _job, targets, _item).is_empty()
		_draw_outline(_pointed, UiColors.GREEN if is_possible else UiColors.RED)


func _draw_outline(building: PlacedBuilding, color: Color) -> void:
	var footprint: Rect2i = building.get_footprint()
	var to_view: Transform2D = building_manager.get_canvas_transform()
	var points := PackedVector2Array()
	for point: Vector2 in Grid.get_footprint_outline(footprint.size):
		points.append(to_view * (Grid.get_footprint_center(footprint) + point))
	draw_colored_polygon(points, Color(color, 0.25))
	points.append(points[0])
	draw_polyline(points, color, LINE_WIDTH)
