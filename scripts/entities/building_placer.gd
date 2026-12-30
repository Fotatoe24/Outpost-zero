class_name BuildingPlacer
extends Node2D
## Build mode: shows a preview on the grid, and places, rotates and removes
## buildings. Holding the button and dragging places a line of conveyors. Q picks
## the building under the mouse, and Ctrl+Z undoes what was placed or removed last.

signal placed(building: PlacedBuilding)
signal removed

const VALID_COLOR := Color(0.4, 1.0, 0.4)
const INVALID_COLOR := Color(1.0, 0.35, 0.35)
const SPRITE_ALPHA := 0.65
const TEXT_SIZE := 18

@export var building_manager: BuildingManager
@export var build_bar: BuildBar
@export var tile_highlight: TileHighlight
@export var range_outline: PowerRangeOutline

## Null when not in build mode.
var _definition: BuildingDefinition
## Kept between selections, so conveyors keep their direction.
var _rotation: int = 0
var _color: Color = VALID_COLOR
## Shown below the preview.
var _lines: Array[String] = []
## Centers of the power buildings it would be joined with, from the preview.
var _links: Array[Vector2] = []

var _is_dragging: bool = false
## Tile the drag has reached.
var _drag_tile: Vector2i
## Tile -> ID of each conveyor placed in this drag.
var _dragged: Dictionary[Vector2i, int] = {}
var _history := BuildHistory.new()

@onready var _sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	build_bar.building_selected.connect(_select)
	# Another game was loaded.
	building_manager.runner.simulation.exploration.replaced.connect(_history.clear)
	hide()


func _process(_delta: float) -> void:
	if _is_dragging:
		_continue_drag()
	if _definition != null:
		_update_preview()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("remove_building"):
		_remove_under_mouse()
	elif event.is_action_pressed("pick_building"):
		_pick_under_mouse()
	elif event.is_action_pressed("undo_building"):
		_undo()
	elif _definition == null:
		return
	elif event.is_action_pressed("place_building"):
		_place()
	elif event.is_action_pressed("rotate_building"):
		_rotation += 1
		_select(_definition)
	elif event.is_action_pressed("cancel_build"):
		_select(null)


func is_active() -> bool:
	return _definition != null


## Leaves build mode.
func cancel() -> void:
	_select(null)


func get_mouse_tile() -> Vector2i:
	return Grid.screen_to_tile(get_global_mouse_position())


func _select(definition: BuildingDefinition) -> void:
	if definition != null and not _is_allowed(definition):
		definition = null
	_definition = definition
	_is_dragging = false
	build_bar.show_selection(definition)
	tile_highlight.enabled = definition == null
	range_outline.hide()
	if definition == null:
		hide()
		return
	Building.show_on_sprite(_sprite, definition, _get_rotation())
	_update_preview()


## Whether the player may place one now, leaving its cost aside. Says why not.
func _is_allowed(definition: BuildingDefinition) -> bool:
	var simulation: Simulation = building_manager.runner.simulation
	var lock: TechnologyDefinition = simulation.get_building_lock(definition)
	if lock != null:
		build_bar.show_error("Needs %s. Press Y for research." % lock.display_name)
	elif simulation.is_at_max_count(definition):
		build_bar.show_error("Only %d %s allowed" % [definition.max_count, definition.display_name])
	return lock == null and not simulation.is_at_max_count(definition)


## Always 0 for buildings that don't rotate.
func _get_rotation() -> int:
	return _rotation % _definition.get_rotation_count()


func _is_mouse_over_interface() -> bool:
	return get_viewport().gui_get_hovered_control() != null


func _update_preview() -> void:
	var tile: Vector2i = get_mouse_tile()
	var footprint := Rect2i(tile, _definition.footprint)
	visible = not _is_mouse_over_interface()
	position = Grid.get_footprint_center(footprint)
	if _definition.get_range() > 0 and visible:
		range_outline.show_range(footprint, _definition.get_range())
	else:
		range_outline.hide()
	var simulation: Simulation = building_manager.runner.simulation
	var is_affordable: bool = simulation.get_missing_items(_definition.cost).is_empty()
	var is_unlocked: bool = simulation.get_building_lock(_definition) == null and not simulation.is_at_max_count(_definition)
	_lines = _describe_gather_area(simulation.get_gather_area(_definition, footprint))
	if _definition.is_drill():
		_lines = _describe_deposit(simulation.world_data, footprint)
	_links.clear()
	if _definition.is_power_pole() or _definition.is_battery() or _definition.needs_daylight:
		for other: PlacedBuilding in simulation.get_joined_power_buildings(_definition, footprint):
			_links.append(Grid.get_footprint_center(other.get_footprint()) - position)
		_lines = ["Joins %d power building%s" % [_links.size(), "" if _links.size() == 1 else "s"]]
	var is_valid: bool = is_affordable and is_unlocked and building_manager.can_place(_definition, tile)
	_color = VALID_COLOR if is_valid else INVALID_COLOR
	_sprite.modulate = Color(_color, SPRITE_ALPHA)
	queue_redraw()


func _describe_deposit(world_data: WorldData, footprint: Rect2i) -> Array[String]:
	for tile: Vector2i in Grid.get_footprint_tiles(footprint):
		if not building_manager.runner.simulation.exploration.is_explored(tile):
			return []
	var deposit: DepositDefinition = world_data.get_deposit_under(footprint)
	if deposit == null or deposit.drill_speed == 1.0:
		return []
	return ["%s: %sx as fast" % [deposit.display_name, String.num(deposit.drill_speed)]]


func _describe_gather_area(area: GatherArea) -> Array[String]:
	if area == null:
		return []
	var count: int = area.get_count()
	var gatherable_name: String = area.definition.display_name.to_lower() + ("" if count == 1 else "s")
	var item_name: String = ItemCatalog.find(area.definition.item_id).display_name.to_lower()
	var per_minute: String = String.num(Diagnostics.get_gather_rate(_definition, area.definition, count, building_manager.runner.simulation.research.machine_speed), 1)
	return ["%d %s in range" % [count, gatherable_name], "about %s %s/min" % [per_minute.trim_suffix(".0"), item_name]]


func _place() -> void:
	var tile: Vector2i = get_mouse_tile()
	# A line of conveyors may start on one that is already there.
	var building: PlacedBuilding = building_manager.data.get_at(tile)
	var is_line_start: bool = _definition.is_belt() and building != null and building.definition.is_belt()
	if not building_manager.can_place(_definition, tile) and not is_line_start:
		if building_manager.runner.simulation.exploration.is_explored(tile):
			build_bar.refused.emit()
		else:
			build_bar.show_error("Explore this place first")
	if _definition.is_belt():
		_is_dragging = true
		_drag_tile = tile
		_dragged.clear()
	_place_at(tile)


func _place_at(tile: Vector2i) -> void:
	if not building_manager.can_place(_definition, tile):
		return
	var simulation: Simulation = building_manager.runner.simulation
	var building: PlacedBuilding = simulation.place_building(_definition, tile, _get_rotation())
	if building == null:
		if _is_allowed(_definition):
			build_bar.show_missing(simulation.get_missing_items(_definition.cost))
		return
	placed.emit(building)
	_history.add_placed(building, _is_dragging and not _dragged.is_empty())
	if _is_dragging:
		_dragged[tile] = building.id


## Follows the mouse one tile at a time, so fast movement leaves no gaps.
func _continue_drag() -> void:
	if not Input.is_action_pressed("place_building"):
		_is_dragging = false
		return
	if _is_mouse_over_interface():
		return
	var mouse_tile: Vector2i = get_mouse_tile()
	while _drag_tile != mouse_tile:
		var distance: Vector2i = mouse_tile - _drag_tile
		var step := Vector2i(signi(distance.x), 0)
		if absi(distance.y) > absi(distance.x):
			step = Vector2i(0, signi(distance.y))
		_drag_step(step)


## Turns the last conveyor towards the next tile, then places one there. Going
## back over conveyors from this drag changes nothing.
func _drag_step(step: Vector2i) -> void:
	var next_tile: Vector2i = _drag_tile + step
	if not _dragged.has(next_tile):
		_rotation = Grid.DIRECTIONS.find(step)
		Building.show_on_sprite(_sprite, _definition, _get_rotation())
		if _dragged.has(_drag_tile):
			building_manager.data.rotate(_dragged[_drag_tile], _rotation)
		_place_at(next_tile)
	_drag_tile = next_tile


func _remove_under_mouse() -> void:
	if _is_mouse_over_interface():
		return
	var building: PlacedBuilding = building_manager.get_building_at_point(get_global_mouse_position())
	if building != null and building.definition.is_found:
		build_bar.show_error("The %s can't be removed" % building.definition.display_name.to_lower())
	elif building != null:
		_dragged.erase(building.tile)
		_history.add_removed(building_manager.runner.simulation, building)
		building_manager.runner.simulation.remove_building(building.id)
		removed.emit()


## Selects the same building, turned the same way.
func _pick_under_mouse() -> void:
	if _is_mouse_over_interface() or build_bar.is_screen_open():
		return
	var building: PlacedBuilding = building_manager.get_building_at_point(get_global_mouse_position())
	if building != null and not building.definition.is_found:
		_rotation = building.rotation
		build_bar.show_category(building.definition.category)
		_select(building.definition)


func _undo() -> void:
	if _is_dragging or build_bar.is_screen_open():
		return
	if _history.is_empty():
		build_bar.show_error("Nothing to undo")
		return
	var simulation: Simulation = building_manager.runner.simulation
	var restored: PlacedBuilding = _history.get_next_restored()
	if restored == null:
		_history.undo(simulation)
		removed.emit()
	elif not building_manager.can_place(restored.definition, restored.tile):
		build_bar.show_error("Something is in the way of the %s" % restored.definition.display_name)
	elif _history.undo(simulation):
		placed.emit(simulation.buildings.get_at(restored.tile))
	else:
		build_bar.show_error("You no longer have what the %s cost" % restored.definition.display_name)


func _draw() -> void:
	if _definition == null:
		return
	var outline: PackedVector2Array = Grid.get_footprint_outline(_definition.footprint)
	draw_colored_polygon(outline, Color(_color, 0.3))
	outline.append(outline[0])
	draw_polyline(outline, _color, 2.0)
	for link: Vector2 in _links:
		draw_line(Vector2.ZERO, link, PowerRangeOutline.COLOR, 2.0)
	var font: Font = ThemeDB.get_project_theme().default_font
	for index: int in _lines.size():
		var width: float = font.get_string_size(_lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		var start := Vector2(-width / 2.0, outline[2].y + (index + 1) * (TEXT_SIZE + 4))
		draw_string_outline(font, start, _lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 6, Color.BLACK)
		draw_string(font, start, _lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE)
