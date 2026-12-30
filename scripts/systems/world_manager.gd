class_name WorldManager
extends Node2D
## Shows the chunks around the player and the camera, one TileMapLayer each.

signal chunk_loaded(chunk: Vector2i)
signal chunk_unloaded(chunk: Vector2i)

## Chunks kept loaded in each direction around the center chunks. The player's
## minimum zoom relies on this: zooming out further would reveal unloaded chunks.
const LOAD_RADIUS := 1

const CONCRETE: Texture2D = preload("res://assets/sprites/ground_concrete.png")
## Percentage of tiles that use the rare ground of their region.
const RARE_PERCENT := 5

@export var runner: SimulationRunner
@export var player: Player

## What each WorldDressing.Detail looks like.
const DETAILS: Array[Texture2D] = [
	preload("res://assets/sprites/road_line_x.png"), preload("res://assets/sprites/road_line_y.png"),
	preload("res://assets/sprites/road_crossing_x.png"), preload("res://assets/sprites/road_crossing_y.png"),
	preload("res://assets/sprites/rail_x.png"), preload("res://assets/sprites/rail_y.png"),
	preload("res://assets/sprites/rail_x_broken.png"), preload("res://assets/sprites/rail_y_broken.png"),
	preload("res://assets/sprites/decal_oil.png"), preload("res://assets/sprites/decal_puddle.png"),
	preload("res://assets/sprites/decal_rubble.png"), preload("res://assets/sprites/decal_weeds.png"),
	preload("res://assets/sprites/decal_tracks_x.png"), preload("res://assets/sprites/decal_tracks_y.png"),
	preload("res://assets/sprites/Update2_Dangerous_Places/ground_radiation_1.png"),
	preload("res://assets/sprites/Update2_Dangerous_Places/ground_radiation_2.png"),
]
## One column for each combination of neighbors, and one row for each step of
## damage.
const ROADS: Texture2D = preload("res://assets/sprites/road.png")

var _tile_set: TileSet
## Roads, with the details in the row below them.
var _dressing_tile_set: TileSet
## What each tile of the tile set shows, by its X coordinate.
var _textures: Array[Texture2D] = []
var _loaded_chunks: Dictionary[Vector2i, TileMapLayer] = {}
## The chunks of the player and the camera, which can look elsewhere.
var _center_chunks: Array[Vector2i] = []


func _ready() -> void:
	_tile_set = _create_tile_set()
	_dressing_tile_set = _create_dressing_tile_set()
	_center_chunks = _get_center_chunks()
	_refresh_chunks()
	runner.simulation.world_changed.connect(_reload_chunks)


func _process(_delta: float) -> void:
	var chunks: Array[Vector2i] = _get_center_chunks()
	if chunks != _center_chunks:
		_center_chunks = chunks
		_refresh_chunks()


func is_chunk_loaded(chunk: Vector2i) -> bool:
	return _loaded_chunks.has(chunk)


func get_loaded_chunks() -> Array[Vector2i]:
	return _loaded_chunks.keys()


## Shakes one tile of a deposit, by moving a copy of it around on top.
func shake_deposit(tile: Vector2i) -> void:
	var deposit: DepositDefinition = runner.simulation.world_data.get_deposit_under(Rect2i(tile, Vector2i.ONE))
	var copy := Sprite2D.new()
	copy.texture = deposit.sprite
	copy.position = Grid.tile_to_screen(tile)
	add_child(copy)
	Shake.play(copy, runner.simulation.player_settings, copy.position).finished.connect(copy.queue_free)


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
				if runner.simulation.world_data.has_chunk(chunk):
					wanted[chunk] = true

	for chunk: Vector2i in _loaded_chunks.keys():
		if not wanted.has(chunk):
			_unload_chunk(chunk)
	for chunk: Vector2i in wanted:
		if not _loaded_chunks.has(chunk):
			_load_chunk(chunk)


func _reload_chunks() -> void:
	for chunk: Vector2i in _loaded_chunks.keys():
		_unload_chunk(chunk)
	_refresh_chunks()


func _unload_chunk(chunk: Vector2i) -> void:
	_loaded_chunks[chunk].queue_free()
	_loaded_chunks.erase(chunk)
	chunk_unloaded.emit(chunk)


func _load_chunk(chunk: Vector2i) -> void:
	var origin: Vector2i = Grid.chunk_to_tile(chunk)
	var layer := TileMapLayer.new()
	layer.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	layer.tile_set = _tile_set
	layer.position = Grid.tile_to_screen(origin) - Grid.tile_to_screen(Vector2i.ZERO)
	for y: int in Grid.CHUNK_SIZE:
		for x: int in Grid.CHUNK_SIZE:
			var cell := Vector2i(x, y)
			layer.set_cell(cell, 0, Vector2i(_get_ground_index(origin + cell), 0))
	var world_data: WorldData = runner.simulation.world_data
	var road_columns: int = ROADS.get_width() / Grid.TILE_SIZE.x
	var road_rows: int = ROADS.get_height() / Grid.TILE_SIZE.y
	_add_dressing(layer, world_data.get_roads_in(chunk), origin, func(road: int) -> Vector2i:
		return Vector2i(road % road_columns, road / road_columns))
	_add_dressing(layer, world_data.get_details_in(chunk), origin, func(detail: int) -> Vector2i:
		return Vector2i(detail, road_rows))
	add_child(layer)
	_loaded_chunks[chunk] = layer
	chunk_loaded.emit(chunk)


## On top of the ground, so it is shown and removed with it. `get_cell` returns
## the place in the picture for each number in `tiles`.
func _add_dressing(ground: TileMapLayer, tiles: Dictionary[Vector2i, int], origin: Vector2i, get_cell: Callable) -> void:
	if tiles.is_empty():
		return
	var layer := TileMapLayer.new()
	layer.tile_set = _dressing_tile_set
	for tile: Vector2i in tiles:
		layer.set_cell(tile - origin, 0, get_cell.call(tiles[tile]))
	ground.add_child(layer)


func _get_ground_index(tile: Vector2i) -> int:
	var world_data: WorldData = runner.simulation.world_data
	var deposit: int = world_data.get_deposit_index(tile)
	if deposit >= 0:
		return _textures.find(DepositCatalog.get_all()[deposit].sprite)
	if world_data.get_terrain(tile) == WorldData.Terrain.CONCRETE:
		return _textures.find(CONCRETE)
	var region: RegionDefinition = world_data.get_region(tile)
	# The same tile always gives the same result, so reloading a chunk keeps it.
	var roll: int = Grid.hash_tile(tile) % 100
	if roll < RARE_PERCENT and region.rare_ground != null:
		return _textures.find(region.rare_ground)
	return _textures.find(region.grounds[roll % region.grounds.size()])


## Puts all ground into one picture, side by side, because every change of texture
## costs time while drawing.
func _create_tile_set() -> TileSet:
	_textures = [CONCRETE]
	for region: RegionDefinition in RegionCatalog.get_all():
		_textures.append_array(region.grounds)
		if region.rare_ground != null:
			_textures.append(region.rare_ground)
	for deposit: DepositDefinition in DepositCatalog.get_all():
		_textures.append(deposit.sprite)
	var all: Image = Image.create(Grid.TILE_SIZE.x * _textures.size(), Grid.TILE_SIZE.y, false, Image.FORMAT_RGBA8)
	for index: int in _textures.size():
		var image: Image = _textures[index].get_image()
		image.convert(Image.FORMAT_RGBA8)
		all.blit_rect(image, Rect2i(Vector2i.ZERO, Grid.TILE_SIZE), Vector2i(Grid.TILE_SIZE.x * index, 0))
	return _cut_into_tiles(all)


func _create_dressing_tile_set() -> TileSet:
	var road: Image = ROADS.get_image()
	road.convert(Image.FORMAT_RGBA8)
	var all: Image = Image.create(road.get_width(), road.get_height() + Grid.TILE_SIZE.y, false, Image.FORMAT_RGBA8)
	all.blit_rect(road, Rect2i(Vector2i.ZERO, road.get_size()), Vector2i.ZERO)
	for index: int in DETAILS.size():
		var image: Image = DETAILS[index].get_image()
		image.convert(Image.FORMAT_RGBA8)
		all.blit_rect(image, Rect2i(Vector2i.ZERO, Grid.TILE_SIZE), Vector2i(Grid.TILE_SIZE.x * index, road.get_height()))
	return _cut_into_tiles(all)


func _cut_into_tiles(picture: Image) -> TileSet:
	var tile_set := TileSet.new()
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tile_set.tile_size = Grid.TILE_SIZE
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(picture)
	source.texture_region_size = Grid.TILE_SIZE
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, picture.get_size() / Grid.TILE_SIZE)):
		source.create_tile(tile)
	tile_set.add_source(source, 0)
	return tile_set
