class_name PropManager
extends Node
## Shows the props in loaded chunks. Must come after `view_parent` in the scene,
## so that views are ready as soon as they are added.

const VIEW_SCENE: PackedScene = preload("res://scenes/world/prop.tscn")

@export var runner: SimulationRunner
@export var world_manager: WorldManager
## Parent for the views, depth-sorted together with the player.
@export var view_parent: Node2D

var _views: Dictionary[PropData.Prop, PropView] = {}


func _ready() -> void:
	var simulation: Simulation = runner.simulation
	simulation.props.removed.connect(_on_removed)
	simulation.props.replaced.connect(_create_views)
	simulation.exploration.revealed.connect(_on_revealed)
	simulation.exploration.replaced.connect(_update_all)
	world_manager.chunk_loaded.connect(_on_chunk_loaded)
	world_manager.chunk_unloaded.connect(_on_chunk_unloaded)
	_create_views()


func shake(prop: PropData.Prop) -> void:
	if _views.has(prop):
		_views[prop].shake(runner.simulation.player_settings)


func _create_views() -> void:
	for view: PropView in _views.values():
		view.queue_free()
	_views.clear()
	for chunk: Vector2i in world_manager.get_loaded_chunks():
		_on_chunk_loaded(chunk)


func _update_all() -> void:
	for prop: PropData.Prop in _views:
		_update(prop)


func _update(prop: PropData.Prop) -> void:
	if _views.has(prop):
		var simulation: Simulation = runner.simulation
		var neighbors: int = simulation.props.get_neighbors(prop) if prop.definition.sheet_rows > 0 else 0
		_views[prop].show_state(prop, neighbors, simulation.exploration.is_any_explored(prop.get_footprint()))


func _update_at(tile: Vector2i) -> void:
	var prop: PropData.Prop = runner.simulation.props.get_at(tile)
	if prop != null:
		_update(prop)


func _on_revealed(tiles: Array[Vector2i]) -> void:
	for tile: Vector2i in tiles:
		_update_at(tile)


func _on_removed(prop: PropData.Prop) -> void:
	if _views.has(prop):
		_views[prop].queue_free()
		_views.erase(prop)
	# Fences no longer go on there.
	for direction: Vector2i in Grid.DIRECTIONS:
		_update_at(prop.tile + direction)


func _on_chunk_loaded(chunk: Vector2i) -> void:
	for prop: PropData.Prop in runner.simulation.props.get_in(chunk):
		var view: PropView = VIEW_SCENE.instantiate()
		view_parent.add_child(view)
		view.setup(prop)
		_views[prop] = view
		_update(prop)


func _on_chunk_unloaded(chunk: Vector2i) -> void:
	for prop: PropData.Prop in _views.keys():
		if Grid.tile_to_chunk(prop.tile) == chunk:
			_views[prop].queue_free()
			_views.erase(prop)
