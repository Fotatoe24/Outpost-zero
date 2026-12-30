class_name WalkingBot
extends FactoryBot
## Base for tests that build a factory too large to be used from one place. Walks
## to whatever it builds or uses.

## Tiles of a line of conveyors that are surely on the screen.
const DRAG_LENGTH := 7


## Gets what a building costs, then builds it.
func _build_paid(id: StringName, tile: Vector2i) -> void:
	await _get_items(BuildingCatalog.find(id).cost)
	await _build(id, tile)


func _build(id: StringName, tile: Vector2i) -> void:
	await _look_after_player()
	await _approach(tile, BuildingCatalog.find(id).footprint)
	await super(id, tile)
	_expect(_is_built(tile) and _simulation.buildings.get_at(tile).definition.id == id, "%s built at %s" % [id, tile])


func _change_setting(tile: Vector2i, text: String) -> void:
	await _approach(tile)
	await super(tile, text)


func _remove(tile: Vector2i) -> void:
	await _approach(tile)
	await _move_mouse(_get_click_point(tile))
	await _press(KEY_X)
	_expect(not _is_built(tile), "removed %s" % tile)


## Conveyors through all corners. The last tile is what they lead into, which may
## be there already. Long lines are placed in parts, walking along.
func _lay(corners: Array[Vector2i]) -> void:
	var tiles: Array[Vector2i] = [corners[0]]
	for corner: Vector2i in corners.slice(1):
		while tiles.back() != corner:
			tiles.append(tiles.back() + (corner - tiles.back()).sign())
	await _get_items({&"scrap": tiles.size()})
	var from: int = 0
	while from < tiles.size() - 1:
		var to: int = mini(from + DRAG_LENGTH, tiles.size() - 1)
		# A part must not start on a corner, because that is only turned by the part
		# that placed it.
		while to < tiles.size() - 1 and tiles[to + 1] - tiles[to] != tiles[to] - tiles[to - 1]:
			to -= 1
		await _approach(tiles[(from + to) / 2])
		await _drag_conveyors(tiles.slice(from, to + 1))
		from = to
	for index: int in tiles.size() - 1:
		var building: PlacedBuilding = _simulation.buildings.get_at(tiles[index])
		var direction: int = Grid.DIRECTIONS.find(tiles[index + 1] - tiles[index])
		_expect(building != null and building.definition.is_belt() and building.rotation == direction, "conveyor at %s" % tiles[index])


## Walks to where a building can be used and seen, or placed.
func _approach(tile: Vector2i, footprint := Vector2i.ZERO) -> void:
	var area := Rect2i(tile, Vector2i.ONE if footprint == Vector2i.ZERO else footprint)
	if footprint == Vector2i.ZERO and _is_built(tile):
		area = _simulation.buildings.get_at(tile).get_footprint()
	await _walk_path(_find_path(func(from: Vector2i) -> bool:
		var distance: float = Grid.get_distance(Vector2(from) + Vector2(0.5, 0.5), area)
		return distance > 0.4 and distance < 2.6))


## A visible part of a building, or the middle of an empty tile.
func _get_click_point(tile: Vector2i) -> Vector2:
	var manager: BuildingManager = _main.get_node("BuildingManager")
	var placer: BuildingPlacer = _main.get_node("BuildingPlacer")
	var building: PlacedBuilding = _simulation.buildings.get_at(tile)
	var center: Vector2 = Grid.tile_to_screen(tile)
	if building != null and not placer.is_active():
		for up: int in range(0, 60, 6):
			for side: int in [0, 8, -8, 16, -16]:
				var point: Vector2 = Grid.get_footprint_center(building.get_footprint()) + Vector2(side, 8 - up)
				if manager.get_building_at_point(point) == building:
					return root.get_canvas_transform() * point
	return root.get_canvas_transform() * center


func _click_tile(tile: Vector2i) -> void:
	await _click(_get_click_point(tile))


func _click_slot(tile: Vector2i, item_id: StringName, is_insert: bool, is_all: bool) -> void:
	await _approach(tile)
	await super(tile, item_id, is_insert, is_all)
