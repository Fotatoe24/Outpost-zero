class_name BuildingPlacer
extends Node2D
## Build mode: shows a preview on the grid, and places, rotates and removes
## buildings.

const VALID_COLOR := Color(0.4, 1.0, 0.4)
const INVALID_COLOR := Color(1.0, 0.35, 0.35)
const SPRITE_ALPHA := 0.65

@export var building_manager: BuildingManager
@export var build_bar: BuildBar
@export var tile_highlight: TileHighlight

## Null when not in build mode.
var _definition: BuildingDefinition
## Kept between selections, so conveyors keep their direction.
var _rotation: int = 0
var _color: Color = VALID_COLOR

@onready var _sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	build_bar.building_selected.connect(_select)
	building_manager.status_changed.connect(build_bar.show_status)
	hide()


func _process(_delta: float) -> void:
	if _definition != null:
		_update_preview()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("remove_building"):
		_remove_under_mouse()
	elif _definition == null:
		return
	elif event.is_action_pressed("place_building"):
		_place()
	elif event.is_action_pressed("rotate_building"):
		_rotation += 1
		_select(_definition)
	elif event.is_action_pressed("cancel_build"):
		_select(null)


func _select(definition: BuildingDefinition) -> void:
	_definition = definition
	build_bar.show_selection(definition)
	tile_highlight.enabled = definition == null
	if definition == null:
		hide()
		return
	Building.show_on_sprite(_sprite, definition, _get_rotation())
	_update_preview()


## Always 0 for buildings that don't rotate.
func _get_rotation() -> int:
	return _rotation % _definition.get_rotation_count()


func _get_mouse_tile() -> Vector2i:
	return Grid.screen_to_tile(get_global_mouse_position())


func _update_preview() -> void:
	var tile: Vector2i = _get_mouse_tile()
	visible = not build_bar.is_mouse_over()
	position = Grid.get_footprint_center(Rect2i(tile, _definition.footprint))
	_color = VALID_COLOR if building_manager.can_place(_definition, tile) else INVALID_COLOR
	_sprite.modulate = Color(_color, SPRITE_ALPHA)
	queue_redraw()


func _place() -> void:
	var tile: Vector2i = _get_mouse_tile()
	if building_manager.can_place(_definition, tile):
		building_manager.data.place(_definition, tile, _get_rotation())


func _remove_under_mouse() -> void:
	if build_bar.is_mouse_over():
		return
	var building: PlacedBuilding = building_manager.data.get_at(_get_mouse_tile())
	if building != null:
		building_manager.data.remove(building.id)


func _draw() -> void:
	if _definition == null:
		return
	var outline: PackedVector2Array = Grid.get_footprint_outline(_definition.footprint)
	draw_colored_polygon(outline, Color(_color, 0.3))
	outline.append(outline[0])
	draw_polyline(outline, _color, 2.0)
