class_name BuildingManager
extends Node2D
## Shows the buildings in loaded chunks, and handles the save and load keys.

signal status_changed(message: String)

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
var save_path: String = "user://buildings.json"

var _views: Dictionary[int, Building] = {}


func _ready() -> void:
	data.building_added.connect(_on_building_added)
	data.building_removed.connect(_on_building_removed)
	data.building_rotated.connect(_on_building_rotated)
	world_manager.chunk_loaded.connect(_on_chunk_loaded)
	world_manager.chunk_unloaded.connect(_on_chunk_unloaded)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("save_game"):
		save_game()
	elif event.is_action_pressed("load_game"):
		load_game()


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


func save_game() -> void:
	var error: Error = SaveManager.save_game(runner.simulation, save_path)
	if error == OK:
		status_changed.emit("Saved %d buildings" % data.get_all().size())
	else:
		status_changed.emit("Save failed: %s" % error_string(error))


func load_game() -> void:
	var error: Error = SaveManager.load_game(runner.simulation, save_path)
	match error:
		OK:
			_move_player_to_free_tile()
			status_changed.emit("Loaded %d buildings" % data.get_all().size())
		ERR_FILE_NOT_FOUND:
			status_changed.emit("No save file yet")
		_:
			status_changed.emit("Load failed: %s" % error_string(error))


func _move_player_to_free_tile() -> void:
	var standing_on: Vector2i = Grid.screen_to_tile(player.global_position)
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(standing_on, Vector2i.ONE).grow(1)):
		if runner.simulation.is_solid(tile) and player.overlaps_footprint(Rect2i(tile, Vector2i.ONE)):
			player.global_position = _find_free_position(player.global_position)
			return


## Center of the nearest tile without anything solid.
func _find_free_position(from: Vector2) -> Vector2:
	var best: Vector2 = from
	var best_distance: float = INF
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, Grid.MAP_SIZE)):
		var center: Vector2 = Grid.tile_to_screen(tile)
		var distance: float = from.distance_squared_to(center)
		if distance >= best_distance:
			continue
		if not runner.simulation.is_solid(tile):
			best = center
			best_distance = distance
	return best


func _show(building: PlacedBuilding) -> void:
	var view: Building = BUILDING_SCENE.instantiate()
	view.name = "Building_%d" % building.id
	var parent: Node2D = solid_parent if building.definition.solid else floor_parent
	parent.add_child(view)
	var simulation: Simulation = runner.simulation
	view.setup(building, simulation.machines.get(building.id), simulation.belts)
	_views[building.id] = view


func _hide(building: PlacedBuilding) -> void:
	if _views.has(building.id):
		var view: Building = _views[building.id]
		_views.erase(building.id)
		# Removed from the tree now, so its name and collision are free at once.
		view.get_parent().remove_child(view)
		view.queue_free()


func _on_building_added(building: PlacedBuilding) -> void:
	if world_manager.is_chunk_loaded(Grid.tile_to_chunk(building.tile)):
		_show(building)


func _on_building_removed(building: PlacedBuilding) -> void:
	_hide(building)


func _on_building_rotated(building: PlacedBuilding) -> void:
	if _views.has(building.id):
		_views[building.id].update_rotation()


func _on_chunk_loaded(chunk: Vector2i) -> void:
	for building: PlacedBuilding in data.get_all():
		if Grid.tile_to_chunk(building.tile) == chunk:
			_show(building)


func _on_chunk_unloaded(chunk: Vector2i) -> void:
	for building: PlacedBuilding in data.get_all():
		if Grid.tile_to_chunk(building.tile) == chunk:
			_hide(building)
