class_name MapPicture
extends Node
## The explored map as a texture with one pixel per tile, for the map and the
## minimap.

const UNEXPLORED_COLOR := Color("0f1115")
const BUILDING_COLOR := Color("d8d2c4")
const BELT_COLOR := Color("938d82")

@export var runner: SimulationRunner

var texture: ImageTexture

var _image: Image


func _ready() -> void:
	_image = Image.create(Grid.MAP_SIZE.x, Grid.MAP_SIZE.y, false, Image.FORMAT_RGB8)
	texture = ImageTexture.create_from_image(_image)
	var simulation: Simulation = runner.simulation
	simulation.exploration.revealed.connect(_draw_tiles)
	simulation.exploration.replaced.connect(_draw_all)
	simulation.buildings.building_added.connect(_on_building_changed)
	simulation.buildings.building_removed.connect(_on_building_changed)
	_draw_all()


func _draw_all() -> void:
	_draw_tiles(Grid.get_footprint_tiles(Rect2i(Vector2i.ZERO, Grid.MAP_SIZE)))


func _draw_tiles(tiles: Array[Vector2i]) -> void:
	for tile: Vector2i in tiles:
		_image.set_pixelv(tile, _get_color(tile))
	texture.update(_image)


func _get_color(tile: Vector2i) -> Color:
	var simulation: Simulation = runner.simulation
	if not simulation.exploration.is_explored(tile):
		return UNEXPLORED_COLOR
	var building: PlacedBuilding = simulation.buildings.get_at(tile)
	if building != null:
		return BUILDING_COLOR if building.definition.solid else BELT_COLOR
	var deposit: int = simulation.world_data.get_deposit_index(tile)
	if deposit >= 0:
		return DepositCatalog.get_all()[deposit].map_color
	return simulation.world_data.get_region(tile).map_color


func _on_building_changed(building: PlacedBuilding) -> void:
	_draw_tiles(Grid.get_footprint_tiles(building.get_footprint()))
