class_name RuinManager
extends Node
## Shows the ruins the player has found. There are so few that they don't depend
## on loaded chunks. Must come after `view_parent` in the scene, so that views are
## ready as soon as they are added.

const VIEW_SCENE: PackedScene = preload("res://scenes/world/ruin.tscn")

@export var runner: SimulationRunner
## Parent for the views, depth-sorted together with the player.
@export var view_parent: Node2D

var _views: Dictionary[RuinData.Ruin, RuinView] = {}


func _ready() -> void:
	var simulation: Simulation = runner.simulation
	_create_views()
	simulation.world_changed.connect(_create_views)
	simulation.ruins.added.connect(_on_added)
	simulation.ruins.changed.connect(_update.unbind(1))
	simulation.ruins.replaced.connect(_on_replaced)
	simulation.exploration.revealed.connect(_update.unbind(1))
	simulation.exploration.replaced.connect(_update)
	_update()


func shake(ruin: RuinData.Ruin) -> void:
	_views[ruin].shake(runner.simulation.player_settings)


func _create_views() -> void:
	for view: RuinView in _views.values():
		view.queue_free()
	_views.clear()
	for ruin: RuinData.Ruin in runner.simulation.ruins.get_all():
		_create_view(ruin)


func _create_view(ruin: RuinData.Ruin) -> void:
	_views[ruin] = VIEW_SCENE.instantiate()
	view_parent.add_child(_views[ruin])
	_views[ruin].setup(ruin.definition)


func _on_added(ruin: RuinData.Ruin) -> void:
	_create_view(ruin)
	_update()


## The one that was added may be another one now, or gone.
func _on_replaced() -> void:
	for ruin: RuinData.Ruin in _views.keys():
		if ruin.is_added:
			_views[ruin].queue_free()
			_views.erase(ruin)
	if runner.simulation.ruins.get_added() != null:
		_create_view(runner.simulation.ruins.get_added())
	_update()


func _update() -> void:
	for ruin: RuinData.Ruin in _views:
		_views[ruin].show_state(ruin, runner.simulation.exploration.is_any_explored(ruin.get_footprint()))
