class_name MapView
extends Control
## Draws the map in the same directions as the world, with signs for what the
## player has found.

@export var runner: SimulationRunner
@export var picture: MapPicture
## Pixels per tile, from its left to its right corner. 0 shows the whole map.
@export var tile_width: float = 0.0
@export var marker_side: float = 20.0
## For maps larger than this many tiles, where there are more of them.
@export var small_marker_side: float = 12.0
@export var small_marker_from: int = 256


func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


## Where a grid position is shown.
func grid_to_view(grid_position: Vector2) -> Vector2:
	var middle: Vector2 = runner.simulation.player_position if tile_width > 0.0 else Vector2(runner.simulation.world_data.size) / 2.0
	var offset: Vector2 = Grid.grid_to_screen(grid_position) - Grid.grid_to_screen(middle)
	return (size / 2.0 + offset * _get_tile_width() / Grid.TILE_SIZE.x).round()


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
	var simulation: Simulation = runner.simulation
	for patch: Rect2i in simulation.world_data.patches:
		if _is_shown(patch) and simulation.exploration.is_any_explored(patch):
			var deposit: DepositDefinition = DepositCatalog.get_all()[simulation.world_data.patches[patch]]
			var kind: MapMarker.Kind = MapMarker.Kind.RICH_PATCH if deposit.drill_speed > 1.0 else MapMarker.Kind.PATCH
			_draw_marker(kind, patch, ItemCatalog.find(deposit.item_id).icon)
	for ruin: RuinData.Ruin in simulation.ruins.get_all():
		if _is_shown(ruin.get_footprint()) and simulation.exploration.is_any_explored(ruin.get_footprint()):
			_draw_marker(MapMarker.Kind.SEARCHED_RUIN if ruin.is_searched else MapMarker.Kind.RUIN, ruin.get_footprint())
	MapMarker.draw_on(self, MapMarker.Kind.PLAYER, grid_to_view(simulation.player_position), _get_marker_side())


func _draw_marker(kind: MapMarker.Kind, area: Rect2i, icon: Texture2D = null) -> void:
	MapMarker.draw_on(self, kind, grid_to_view(Vector2(area.position) + Vector2(area.size) / 2.0), _get_marker_side(), icon)


func _get_tile_width() -> float:
	return tile_width if tile_width > 0.0 else size.x * 2.0 / (runner.simulation.world_data.size.x + runner.simulation.world_data.size.y)


func _get_marker_side() -> float:
	return small_marker_side if tile_width == 0.0 and runner.simulation.world_data.size.x > small_marker_from else marker_side


## Whether an area of tiles may be in view, also if only its marker is.
func _is_shown(area: Rect2i) -> bool:
	var width: float = area.size.x + area.size.y
	var reach: Vector2 = Vector2(width, width / 2.0) * _get_tile_width() / 4.0 + Vector2(marker_side, marker_side)
	var center: Vector2 = grid_to_view(Vector2(area.position) + Vector2(area.size) / 2.0)
	return Rect2(-reach, size + 2.0 * reach).has_point(center)
