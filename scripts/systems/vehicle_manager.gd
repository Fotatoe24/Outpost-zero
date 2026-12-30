class_name VehicleManager
extends Node
## Shows the vehicles. There are so few that they don't depend on loaded chunks.
## Must come after `view_parent` in the scene.

@export var runner: SimulationRunner
## Parent for the views, depth-sorted together with the player.
@export var view_parent: Node2D

var _views: Dictionary[Vehicle, VehicleView] = {}


func _ready() -> void:
	runner.simulation.vehicles.changed.connect(_update)
	_update()


func _process(_delta: float) -> void:
	for view: VehicleView in _views.values():
		view.update(runner.simulation, runner.get_tick_fraction())


## The frontmost one drawn at a point of the world, or null.
func get_vehicle_at_point(point: Vector2) -> Vehicle:
	var front: VehicleView = null
	for view: VehicleView in _views.values():
		if view.covers_point(point) and (front == null or view.position.y > front.position.y):
			front = view
	return front.vehicle if front != null else null


func _update() -> void:
	var all: Array[Vehicle] = runner.simulation.vehicles.get_all()
	for vehicle: Vehicle in _views.keys():
		# It can also have become another kind.
		if not all.has(vehicle) or _views[vehicle].texture != vehicle.definition.sheet:
			_views[vehicle].queue_free()
			_views.erase(vehicle)
	for vehicle: Vehicle in all:
		if not _views.has(vehicle):
			var view := VehicleView.new()
			view.setup(vehicle)
			view_parent.add_child(view)
			_views[vehicle] = view
