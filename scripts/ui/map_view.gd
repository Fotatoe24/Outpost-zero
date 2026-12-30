class_name MapView
extends Control
## Draws the map in the same directions as the world, with signs for what the
## player has found. If it gets the mouse, it can be dragged and zoomed.

## A click that wasn't a drag. The spot is null where nothing is.
signal clicked(tile: Vector2i, spot: Spot)
signal right_clicked(tile: Vector2i, spot: Spot)

const SMALL_RUIN_SCALE := 0.6
const ZOOM_STEP := 1.25
## Pixels the mouse can move in a click before it is a drag.
const DRAG_START := 5.0


## Something on the map with a sign.
class Spot:
	var kind: MapMarker.Kind
	var name: String
	var area: Rect2i
	## Of its sign, compared to others.
	var scale: float = 1.0
	var icon: Texture2D
	## Only for shelters and markers.
	var shelter: PlacedBuilding
	var marker: MapMarkers.Marker

	func get_center() -> Vector2:
		return Vector2(area.position) + Vector2(area.size) / 2.0


@export var runner: SimulationRunner
@export var picture: MapPicture
## Pixels per tile, from its left to its right corner, around the player. 0 shows
## the whole map, until it is zoomed.
@export var tile_width: float = 0.0
@export var marker_side: float = 20.0
## For maps where tiles are smaller than this, because more of them are in view.
@export var small_marker_side: float = 12.0
@export var small_marker_below: float = 3.5
@export var max_tile_width: float = 16.0
## Whether to write the names of the player's markers beside them.
@export var shows_names: bool = false

var _zoom: float = 1.0
## The middle of the view, in tiles from the middle of the map.
var _shift := Vector2.ZERO
## Where the mouse is, or INF if it isn't on the map.
var _mouse := Vector2.INF
var _is_pressed: bool = false
var _is_dragging: bool = false
## While dragging, where the mouse was last.
var _pressed_at: Vector2


func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_exited.connect(func() -> void: _mouse = Vector2.INF)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position
	var button := event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP when button.pressed:
				_zoom_at(button.position, ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN when button.pressed:
				_zoom_at(button.position, 1.0 / ZOOM_STEP)
			MOUSE_BUTTON_RIGHT when button.pressed:
				right_clicked.emit(_get_tile(button.position), get_spot_at(button.position))
			MOUSE_BUTTON_LEFT:
				if not button.pressed and _is_pressed and not _is_dragging:
					clicked.emit(_get_tile(button.position), get_spot_at(button.position))
				_is_pressed = button.pressed
				_is_dragging = false
				_pressed_at = button.position
		accept_event()
	var motion := event as InputEventMouseMotion
	if motion != null and _is_pressed:
		if not _is_dragging and motion.position.distance_to(_pressed_at) >= DRAG_START:
			_is_dragging = true
		if _is_dragging:
			_move_by(motion.position - _pressed_at)
			_pressed_at = motion.position


## Shows the whole map again.
func reset() -> void:
	_zoom = 1.0
	_shift = Vector2.ZERO
	_is_pressed = false
	_is_dragging = false


func is_dragging() -> bool:
	return _is_dragging


func has_mouse() -> bool:
	return Rect2(Vector2.ZERO, size).has_point(_mouse)


func get_mouse() -> Vector2:
	return _mouse


## Where a grid position is shown.
func grid_to_view(grid_position: Vector2) -> Vector2:
	return _place(grid_position).round()


func view_to_grid(point: Vector2) -> Vector2:
	var offset: Vector2 = (point - size / 2.0) * Grid.TILE_SIZE.x / _get_tile_width()
	return Grid.screen_to_grid(Grid.grid_to_screen(_get_middle()) + offset)


## What the nearest sign under a point stands for, or else what is on the ground
## there. Null if nothing is.
func get_spot_at(point: Vector2) -> Spot:
	var spots: Array[Spot] = _get_spots()
	# The last ones are drawn on top.
	spots.reverse()
	var nearest: Spot = null
	var nearest_distance: float = _get_marker_side() / 2.0 + 1.0
	for spot: Spot in spots:
		var distance: float = grid_to_view(spot.get_center()).distance_to(point)
		if distance < nearest_distance:
			nearest = spot
			nearest_distance = distance
	if nearest != null:
		return nearest
	var tile: Vector2 = view_to_grid(point)
	for spot: Spot in spots:
		if spot.marker == null and Rect2(spot.area).has_point(tile):
			return spot
	return null


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), MapPicture.UNEXPLORED_COLOR)
	var half := Vector2(_get_tile_width(), _get_tile_width() / 2.0) / 2.0
	draw_set_transform_matrix(Transform2D(half, Vector2(-half.x, half.y), grid_to_view(Vector2.ZERO)))
	picture.draw_on(self, _is_shown)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var corners := PackedVector2Array()
	for corner: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i.ONE, Vector2i(0, 1), Vector2i.ZERO]:
		corners.append(grid_to_view(Vector2(runner.simulation.world_data.size * corner)))
	draw_polyline(corners, Color(UiColors.DIM, 0.5), 1.0)
	for spot: Spot in _get_spots():
		var center: Vector2 = grid_to_view(spot.get_center())
		MapMarker.draw_on(self, spot.kind, center, _get_marker_side() * spot.scale, spot.icon)
		if shows_names and spot.marker != null:
			_draw_name(spot.name, center + Vector2(_get_marker_side() / 2.0 + 3.0, 0.0))
	MapMarker.draw_on(self, MapMarker.Kind.PLAYER, grid_to_view(runner.simulation.player_position), _get_marker_side())


func _draw_name(text: String, left: Vector2) -> void:
	var font: Font = get_theme_default_font()
	var font_size: int = get_theme_default_font_size()
	var place: Vector2 = (left + Vector2(0.0, (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0)).round()
	draw_string_outline(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 4, MapPicture.UNEXPLORED_COLOR)
	draw_string(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, UiColors.TEXT)


## Everything in view that the player has found, from the bottom to the top.
func _get_spots() -> Array[Spot]:
	var spots: Array[Spot] = []
	var simulation: Simulation = runner.simulation
	for patch: Rect2i in simulation.world_data.patches:
		if _is_shown(patch) and simulation.exploration.is_any_explored(patch):
			var deposit: DepositDefinition = DepositCatalog.get_all()[simulation.world_data.patches[patch]]
			var kind: MapMarker.Kind = MapMarker.Kind.RICH_PATCH if deposit.drill_speed > 1.0 else MapMarker.Kind.PATCH
			_add_spot(spots, kind, deposit.display_name, patch).icon = ItemCatalog.find(deposit.item_id).icon
	for ruin: RuinData.Ruin in simulation.ruins.get_all():
		if _is_shown(ruin.get_footprint()) and simulation.exploration.is_any_explored(ruin.get_footprint()):
			var kind: MapMarker.Kind = MapMarker.Kind.SEARCHED_RUIN if ruin.is_searched else MapMarker.Kind.RUIN
			var text: String = "%s (searched)" if ruin.is_searched else "%s"
			if ruin.searches > 0 and not ruin.is_searched:
				text = "%%s (searched %d of %d times)" % [ruin.searches, ruin.definition.searches]
			var spot: Spot = _add_spot(spots, kind, text % ruin.definition.display_name, ruin.get_footprint())
			if ruin.definition.is_small:
				spot.scale = SMALL_RUIN_SCALE
	for vehicle: Vehicle in simulation.vehicles.get_all():
		var place := Rect2i(vehicle.get_tile(), Vector2i.ONE)
		if vehicle != simulation.vehicles.driven and _is_shown(place) and simulation.exploration.is_explored(place.position):
			var text: String = "%s (stopped)" if AutoTrucks.has_problem(vehicle) else "%s"
			_add_spot(spots, MapMarker.Kind.VEHICLE, ("%s (broken)" if vehicle.is_wreck() else text) % vehicle.definition.display_name, place)
	for shelter: PlacedBuilding in simulation.get_shelters():
		if _is_shown(shelter.get_footprint()):
			_add_spot(spots, MapMarker.Kind.SHELTER, shelter.definition.display_name, shelter.get_footprint()).shelter = shelter
	for marker: MapMarkers.Marker in simulation.markers.get_all():
		var area := Rect2i(marker.tile, Vector2i.ONE)
		if _is_shown(area):
			_add_spot(spots, MapMarker.Kind.DEATH if marker.is_death else MapMarker.Kind.MARKER, marker.name, area).marker = marker
	# A detector also notices what the player hasn't seen yet.
	if simulation.has_detector():
		for source: Radiation.Source in simulation.radiation.get_near(simulation.player_position, simulation.ailments.settings.detector_range):
			_add_spot(spots, MapMarker.Kind.RADIATION, "Radiation", source.area)
	var tower: RuinData.Ruin = simulation.ruins.get_added()
	if tower != null and not tower.is_searched and GameSettings.has_story() and _is_shown(tower.get_footprint()):
		_add_spot(spots, MapMarker.Kind.UNKNOWN, "Unknown", tower.get_footprint())
	return spots


func _add_spot(spots: Array[Spot], kind: MapMarker.Kind, spot_name: String, area: Rect2i) -> Spot:
	var spot := Spot.new()
	spot.kind = kind
	spot.name = spot_name
	spot.area = area
	spots.append(spot)
	return spot


func _get_middle() -> Vector2:
	if tile_width > 0.0:
		return runner.simulation.player_position
	return Vector2(runner.simulation.world_data.size) / 2.0 + _shift


func _place(grid_position: Vector2) -> Vector2:
	var offset: Vector2 = Grid.grid_to_screen(grid_position) - Grid.grid_to_screen(_get_middle())
	return size / 2.0 + offset * _get_tile_width() / Grid.TILE_SIZE.x


func _get_tile(point: Vector2) -> Vector2i:
	return Vector2i(view_to_grid(point).floor())


## Keeps what is under the point where it is.
func _zoom_at(point: Vector2, factor: float) -> void:
	var under: Vector2 = view_to_grid(point)
	_zoom = clampf(_zoom * factor, 1.0, maxf(max_tile_width / _get_full_tile_width(), 1.0))
	_move_by(point - _place(under))


func _move_by(pixels: Vector2) -> void:
	var map: Vector2 = Vector2(runner.simulation.world_data.size)
	var middle: Vector2 = Grid.grid_to_screen(map / 2.0)
	var scale_factor: float = _get_tile_width() / Grid.TILE_SIZE.x
	var moved: Vector2 = Grid.grid_to_screen(_get_middle()) - middle - pixels / scale_factor
	# No farther than to the edges of the map.
	var half := Vector2(map.x + map.y, (map.x + map.y) / 2.0) * Grid.HALF_TILE.x / 2.0
	var limit: Vector2 = (half - size / 2.0 / scale_factor).max(Vector2.ZERO)
	_shift = Grid.screen_to_grid(middle + moved.clamp(-limit, limit)) - map / 2.0


func _get_tile_width() -> float:
	return tile_width if tile_width > 0.0 else _get_full_tile_width() * _zoom


## With the whole map in view.
func _get_full_tile_width() -> float:
	return size.x * 2.0 / (runner.simulation.world_data.size.x + runner.simulation.world_data.size.y)


func _get_marker_side() -> float:
	return small_marker_side if tile_width == 0.0 and _get_tile_width() < small_marker_below else marker_side


## Whether an area of tiles may be in view, also if only its marker is.
func _is_shown(area: Rect2i) -> bool:
	var width: float = area.size.x + area.size.y
	var reach: Vector2 = Vector2(width, width / 2.0) * _get_tile_width() / 4.0 + Vector2(marker_side, marker_side)
	var center: Vector2 = grid_to_view(Vector2(area.position) + Vector2(area.size) / 2.0)
	return Rect2(-reach, size + 2.0 * reach).has_point(center)
