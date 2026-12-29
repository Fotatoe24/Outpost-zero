class_name PlacedBuilding
extends RefCounted
## Simulation record of one placed building.

var id: int
var definition: BuildingDefinition
## Footprint tile with the lowest X and Y (the back corner).
var tile: Vector2i
## Index into BuildingDefinition.sprites.
var rotation: int


func _init(p_id: int, p_definition: BuildingDefinition, p_tile: Vector2i, p_rotation: int) -> void:
	id = p_id
	definition = p_definition
	tile = p_tile
	rotation = p_rotation


func get_footprint() -> Rect2i:
	return Rect2i(tile, definition.footprint)
