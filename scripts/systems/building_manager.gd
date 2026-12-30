class_name BuildingManager
extends Node2D
## Shows the buildings in loaded chunks.

const BUILDING_SCENE: PackedScene = preload("res://scenes/buildings/building.tscn")

@export var runner: SimulationRunner
@export var world_manager: WorldManager
@export var player: Player
## Parent for solid buildings, depth-sorted together with the player.
@export var solid_parent: Node2D
## Parent for buildings the player walks on, drawn underneath.
@export var floor_parent: Node2D

var data: BuildingData:
	get:
		return runner.simulation.buildings

var _views: Dictionary[int, Building] = {}


func _ready() -> void:
	data.building_added.connect(_on_building_added)
	data.building_removed.connect(_on_building_removed)
	data.building_rotated.connect(_on_building_changed)
	data.building_upgraded.connect(_on_building_changed)
	world_manager.chunk_loaded.connect(_on_chunk_loaded)
	world_manager.chunk_unloaded.connect(_on_chunk_unloaded)
	# The first chunks were loaded before this was ready, and views only work once
	# their parents are ready too.
	owner.ready.connect(_show_loaded_chunks)


## Whether a building fits, leaving its cost aside. A solid one can't be placed
## on top of the player.
func can_place(definition: BuildingDefinition, tile: Vector2i) -> bool:
	if not runner.simulation.can_place(definition, tile):
		return false
	return not definition.solid or not player.overlaps_footprint(Rect2i(tile, definition.footprint))


## The frontmost building drawn at a point, including roofs and chimneys. If
## only transparent parts are there, the building on that tile. Null if none.
func get_building_at_point(point: Vector2) -> PlacedBuilding:
	var front: Building = null
	for view: Building in _views.values():
		if view.covers_point(point) and (front == null or view.is_in_front_of(front)):
			front = view
	return front.placed if front != null else data.get_at(Grid.screen_to_tile(point))


## Lets a building that was just placed pop up, if it can be seen.
func pop(building: PlacedBuilding) -> void:
	if _views.has(building.id):
		_views[building.id].pop()


## On any error, the running game is left unchanged.
func load_game(path: String) -> Error:
	var error: Error = SaveManager.load_game(runner.simulation, path)
	if error == OK:
		place_player()
	return error


## Puts the player where the simulation says, or beside it if something solid is
## there.
func place_player() -> void:
	player.move_to(runner.simulation.player_position)
	if runner.simulation.vehicles.driven != null:
		return
	var standing_on: Vector2i = Grid.screen_to_tile(player.global_position)
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(standing_on, Vector2i.ONE).grow(1)):
		if runner.simulation.is_solid(tile) and player.overlaps_footprint(Rect2i(tile, Vector2i.ONE)):
			var free: Vector2i = runner.simulation.find_free_tile(runner.simulation.player_position)
			player.move_to(Vector2(free) + Vector2(0.5, 0.5))
			return


func _show(building: PlacedBuilding) -> void:
	var view: Building = BUILDING_SCENE.instantiate()
	view.name = "Building_%d" % building.id
	var parent: Node2D = solid_parent if building.definition.solid else floor_parent
	parent.add_child(view)
	var simulation: Simulation = runner.simulation
	view.setup(building, simulation)
	_views[building.id] = view


func _hide(building: PlacedBuilding) -> void:
	if _views.has(building.id):
		var view: Building = _views[building.id]
		_views.erase(building.id)
		# Removed from the tree now, so its name and collision are free at once.
		view.get_parent().remove_child(view)
		view.queue_free()


func _show_loaded_chunks() -> void:
	for chunk: Vector2i in world_manager.get_loaded_chunks():
		_on_chunk_loaded(chunk)


func _on_building_added(building: PlacedBuilding) -> void:
	if world_manager.is_chunk_loaded(Grid.tile_to_chunk(building.tile)):
		_show(building)


func _on_building_removed(building: PlacedBuilding) -> void:
	_hide(building)


func _on_building_changed(building: PlacedBuilding) -> void:
	if _views.has(building.id):
		_views[building.id].update_look()


func _on_chunk_loaded(chunk: Vector2i) -> void:
	for building: PlacedBuilding in data.get_all():
		if Grid.tile_to_chunk(building.tile) == chunk:
			_show(building)


func _on_chunk_unloaded(chunk: Vector2i) -> void:
	for building: PlacedBuilding in data.get_all():
		if Grid.tile_to_chunk(building.tile) == chunk:
			_hide(building)
