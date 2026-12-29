class_name WorldManager
extends Node2D
## Shows the chunks around the player and the camera, one TileMapLayer each.

signal chunk_loaded(chunk: Vector2i)
signal chunk_unloaded(chunk: Vector2i)

## Chunks kept loaded in each direction around the center chunks. The player's
## minimum zoom relies on this: zooming out further would reveal unloaded chunks.
const LOAD_RADIUS := 1

## Tile set source IDs are indexes into this list. Deposits come after it.
const GROUND_TEXTURES: Array[Texture2D] = [
	preload("res://assets/sprites/ground_dirt_1.png"),
	preload("res://assets/sprites/ground_dirt_2.png"),
	preload("res://assets/sprites/ground_dirt_3.png"),
	preload("res://assets/sprites/ground_concrete.png"),
]
const CONCRETE_SOURCE := 3
## Percentage of dirt tiles that use the rare third variant.
const RARE_DIRT_PERCENT := 5

@export var runner: SimulationRunner
@export var player: Player

var _tile_set: TileSet
var _loaded_chunks: Dictionary[Vector2i, TileMapLayer] = {}
## The chunks of the player and the camera, which can look elsewhere.
var _center_chunks: Array[Vector2i] = []


func _ready() -> void:
	_tile_set = _create_tile_set()
	_center_chunks = _get_center_chunks()
	_refresh_chunks()


func _process(_delta: float) -> void:
	var chunks: Array[Vector2i] = _get_center_chunks()
	if chunks != _center_chunks:
		_center_chunks = chunks
		_refresh_chunks()


func is_chunk_loaded(chunk: Vector2i) -> bool:
	return _loaded_chunks.has(chunk)


func _get_center_chunks() -> Array[Vector2i]:
	return [
		Grid.tile_to_chunk(Grid.screen_to_tile(player.global_position)),
		Grid.tile_to_chunk(Grid.screen_to_tile(player.get_camera_point())),
	]


func _refresh_chunks() -> void:
	var wanted: Dictionary[Vector2i, bool] = {}
	for center: Vector2i in _center_chunks:
		for y: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			for x: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
				var chunk: Vector2i = center + Vector2i(x, y)
				if Grid.is_chunk_in_map(chunk):
					wanted[chunk] = true

	for chunk: Vector2i in _loaded_chunks.keys():
		if not wanted.has(chunk):
			_loaded_chunks[chunk].queue_free()
			_loaded_chunks.erase(chunk)
			chunk_unloaded.emit(chunk)
	for chunk: Vector2i in wanted:
		if not _loaded_chunks.has(chunk):
			_load_chunk(chunk)


func _load_chunk(chunk: Vector2i) -> void:
	var origin: Vector2i = Grid.chunk_to_tile(chunk)
	var layer := TileMapLayer.new()
	layer.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	layer.tile_set = _tile_set
	layer.position = Grid.tile_to_screen(origin) - Grid.tile_to_screen(Vector2i.ZERO)
	for y: int in Grid.CHUNK_SIZE:
		for x: int in Grid.CHUNK_SIZE:
			var cell := Vector2i(x, y)
			layer.set_cell(cell, _get_ground_source(origin + cell), Vector2i.ZERO)
	add_child(layer)
	_loaded_chunks[chunk] = layer
	chunk_loaded.emit(chunk)


func _get_ground_source(tile: Vector2i) -> int:
	var world_data: WorldData = runner.simulation.world_data
	var deposit: int = world_data.get_deposit_index(tile)
	if deposit >= 0:
		return GROUND_TEXTURES.size() + deposit
	if world_data.get_terrain(tile) == WorldData.Terrain.CONCRETE:
		return CONCRETE_SOURCE
	var roll: int = _hash_tile(tile) % 100
	if roll < RARE_DIRT_PERCENT:
		return 2
	return roll % 2


## Scrambles a tile coordinate into a non-negative number. The same tile always
## gives the same result, so its ground variant survives chunk reloading.
func _hash_tile(tile: Vector2i) -> int:
	var value: int = (tile.x * 73856093) ^ (tile.y * 19349663)
	value = ((value ^ (value >> 13)) * 1274126177) & 0x7fffffff
	return value ^ (value >> 16)


func _create_tile_set() -> TileSet:
	var tile_set := TileSet.new()
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tile_set.tile_size = Grid.TILE_SIZE
	var textures: Array[Texture2D] = GROUND_TEXTURES.duplicate()
	for deposit: DepositDefinition in DepositCatalog.get_all():
		textures.append(deposit.sprite)
	for index: int in textures.size():
		var source := TileSetAtlasSource.new()
		source.texture = textures[index]
		source.texture_region_size = Grid.TILE_SIZE
		source.create_tile(Vector2i.ZERO)
		tile_set.add_source(source, index)
	return tile_set
