class_name MapPicture
extends Node
## The explored map with one pixel per tile, for the map and the minimap. Only has
## the chunks where something is explored.

const UNEXPLORED_COLOR := Color("0f1115")
const BUILDING_COLOR := Color("d8d2c4")
const ROAD_COLOR := Color("2b2d33")
const RAIL_COLOR := Color("a8895f")
const BELT_COLOR := Color("938d82")

@export var runner: SimulationRunner

var _pictures := ChunkTextures.new(UNEXPLORED_COLOR, Image.FORMAT_RGB8)


func _ready() -> void:
	var simulation: Simulation = runner.simulation
	simulation.exploration.revealed.connect(_draw_tiles)
	simulation.exploration.replaced.connect(_draw_all)
	simulation.buildings.building_added.connect(_on_building_changed)
	simulation.buildings.building_removed.connect(_on_building_changed)
	simulation.props.removed.connect(func(prop: PropData.Prop) -> void: _redraw(prop.get_footprint()))
	_draw_all()


func get_pixel(tile: Vector2i) -> Color:
	return _pictures.get_pixel(tile)


## Draws it where a tile is one unit wide, but only the areas for which
## `is_shown` returns true.
func draw_on(canvas: CanvasItem, is_shown: Callable) -> void:
	for chunk: Vector2i in _pictures.get_chunks():
		if is_shown.call(Grid.get_chunk_area(chunk)):
			_pictures.draw_chunk(canvas, chunk)


func _draw_all() -> void:
	_pictures.clear()
	_draw_tiles(runner.simulation.exploration.get_tiles())


func _draw_tiles(tiles: Array[Vector2i]) -> void:
	_pictures.draw_tiles(tiles, _get_color)


func _get_color(tile: Vector2i) -> Color:
	var simulation: Simulation = runner.simulation
	var building: PlacedBuilding = simulation.buildings.get_at(tile)
	if building != null:
		return BUILDING_COLOR if building.definition.solid else BELT_COLOR
	var deposit: int = simulation.world_data.get_deposit_index(tile)
	if deposit >= 0:
		return DepositCatalog.get_all()[deposit].map_color
	var prop: PropData.Prop = simulation.props.get_at(tile)
	if prop != null:
		return prop.definition.map_color
	if simulation.world_data.has_railway(tile):
		return RAIL_COLOR
	if simulation.world_data.has_road(tile):
		return ROAD_COLOR
	return simulation.world_data.get_region(tile).map_color


func _on_building_changed(building: PlacedBuilding) -> void:
	_redraw(building.get_footprint())


func _redraw(footprint: Rect2i) -> void:
	_draw_tiles(Grid.get_footprint_tiles(footprint).filter(runner.simulation.exploration.is_explored))
