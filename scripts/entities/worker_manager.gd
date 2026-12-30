class_name WorkerManager
extends Node
## Shows the workers. There are so few that they don't depend on loaded chunks.
## Must come after `view_parent` in the scene.

@export var runner: SimulationRunner
## Parent for the views, depth-sorted together with the player.
@export var view_parent: Node2D

var _views: Dictionary[Worker, WorkerView] = {}


func _ready() -> void:
	runner.simulation.workers.changed.connect(_update)
	_update()


func _process(delta: float) -> void:
	for view: WorkerView in _views.values():
		view.animate(runner.simulation, runner.get_tick_fraction(), delta)


func _update() -> void:
	var workers: Workers = runner.simulation.workers
	for worker: Worker in _views.keys():
		if not workers.get_all().has(worker):
			_views[worker].queue_free()
			_views.erase(worker)
	for worker: Worker in workers.get_all():
		if not _views.has(worker):
			_views[worker] = WorkerView.new()
			_views[worker].setup(worker, workers.settings)
			view_parent.add_child(_views[worker])
