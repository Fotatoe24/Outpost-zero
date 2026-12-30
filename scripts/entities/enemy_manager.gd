class_name EnemyManager
extends Node
## Shows the enemies. There are so few that they don't depend on loaded chunks.
## Must come after `view_parent` in the scene.

@export var runner: SimulationRunner
## Parent for the views, depth-sorted together with the player.
@export var view_parent: Node2D

var _views: Dictionary[Enemy, EnemyView] = {}


func _ready() -> void:
	runner.simulation.combat.enemies_changed.connect(_update)
	_update()


func _process(delta: float) -> void:
	for view: EnemyView in _views.values():
		view.animate(runner.simulation, runner.get_tick_fraction(), delta)


func _update() -> void:
	var enemies: Array[Enemy] = runner.simulation.combat.enemies
	for enemy: Enemy in _views.keys():
		if not enemies.has(enemy):
			_views[enemy].queue_free()
			_views.erase(enemy)
	for enemy: Enemy in enemies:
		if not _views.has(enemy):
			_views[enemy] = EnemyView.new()
			_views[enemy].setup(enemy)
			view_parent.add_child(_views[enemy])
