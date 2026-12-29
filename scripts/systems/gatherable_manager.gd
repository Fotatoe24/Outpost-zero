class_name GatherableManager
extends Node
## Shows the trees, rocks and scrap piles in loaded chunks. Must come after
## `view_parent` in the scene, so that views are ready as soon as they are added.

const VIEW_SCENE: PackedScene = preload("res://scenes/world/gatherable.tscn")

@export var runner: SimulationRunner
@export var world_manager: WorldManager
## Parent for the views, depth-sorted together with the player.
@export var view_parent: Node2D

var _views: Dictionary[Vector2i, GatherableView] = {}


func _ready() -> void:
	var simulation: Simulation = runner.simulation
	simulation.gatherables.changed.connect(_update)
	simulation.exploration.revealed.connect(_update_tiles)
	simulation.exploration.replaced.connect(func() -> void: _update_tiles(_views.keys()))
	simulation.buildings.building_added.connect(_on_building_changed)
	simulation.buildings.building_removed.connect(_on_building_changed)
	world_manager.chunk_loaded.connect(_on_chunk_loaded)
	world_manager.chunk_unloaded.connect(_on_chunk_unloaded)
	# The first chunks were loaded before this was ready.
	for chunk: Vector2i in world_manager.get_loaded_chunks():
		_on_chunk_loaded(chunk)


func shake(tile: Vector2i) -> void:
	if _views.has(tile):
		_views[tile].shake(runner.simulation.player_settings)


func _update(gatherable: GatherableData.Gatherable) -> void:
	if _views.has(gatherable.tile):
		var is_built_on: bool = runner.simulation.buildings.get_at(gatherable.tile) != null
		var is_seen: bool = runner.simulation.exploration.is_explored(gatherable.tile)
		_views[gatherable.tile].show_state(gatherable, is_seen and not is_built_on)


func _on_building_changed(building: PlacedBuilding) -> void:
	_update_tiles(Grid.get_footprint_tiles(building.get_footprint()))


func _update_tiles(tiles: Array[Vector2i]) -> void:
	for tile: Vector2i in tiles:
		if _views.has(tile):
			_update(runner.simulation.gatherables.find_in_layout(tile))


func _on_chunk_loaded(chunk: Vector2i) -> void:
	for gatherable: GatherableData.Gatherable in runner.simulation.gatherables.get_layout():
		if Grid.tile_to_chunk(gatherable.tile) == chunk:
			var view: GatherableView = VIEW_SCENE.instantiate()
			view_parent.add_child(view)
			view.setup(gatherable)
			_views[gatherable.tile] = view
			_update(gatherable)


func _on_chunk_unloaded(chunk: Vector2i) -> void:
	for tile: Vector2i in _views.keys():
		if Grid.tile_to_chunk(tile) == chunk:
			_views[tile].queue_free()
			_views.erase(tile)
