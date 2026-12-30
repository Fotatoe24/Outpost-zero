class_name BeltItemView
extends Node2D
## Draws the items on belts in loaded chunks. Only displays the simulation.

## Belt surfaces are this many pixels above the ground.
const HEIGHT := 8.0
## Items this far outside the screen are still drawn, in pixels.
const MARGIN := 64.0

@export var runner: SimulationRunner
@export var world_manager: WorldManager


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# Items are drawn between their last two positions, for smooth movement.
	var remaining: float = 1.0 - runner.get_tick_fraction()
	var belts: BeltSystem = runner.simulation.belts
	var area: Rect2 = Grid.get_visible_area(self, MARGIN)
	for belt: BeltState in belts.belts.values():
		if belt.items.is_empty() or not area.has_point(Grid.tile_to_screen(belt.building.tile)):
			continue
		if not world_manager.is_chunk_loaded(Grid.tile_to_chunk(belt.building.tile)):
			continue
		for item: BeltState.Item in belt.items:
			var icon: Texture2D = ItemCatalog.find(item.id).icon
			var point: Vector2 = get_item_point(belts, belt, item, item.position - item.moved * remaining)
			draw_texture(icon, (point - icon.get_size() / 2.0).round())


## Where to draw an item that is `belt_position` along a belt. A negative
## position means it is still leaving the belt it came from.
static func get_item_point(
	belts: BeltSystem, belt: BeltState, item: BeltState.Item, belt_position: float
) -> Vector2:
	var distance: float = belt_position / BeltState.LENGTH
	if distance < 0.0 and belts.belts.has(belt.last_feeder):
		belt = belts.belts[belt.last_feeder]
		distance += 1.0
	var out: Vector2 = Grid.DIRECTIONS[belt.building.rotation]
	var entry: Vector2 = Grid.DIRECTIONS[item.entry]
	var point: Vector2 = Vector2(belt.building.tile) + Vector2(0.5, 0.5)
	var corner_entry: int = belts.get_corner_entry(belt.building.id)
	if corner_entry >= 0 and (corner_entry == item.entry or belt_position < 0.0):
		# A quarter circle of half a tile around the inside corner of the tile.
		entry = Grid.DIRECTIONS[corner_entry]
		var angle: float = distance * PI / 2.0
		point += (out - entry) * 0.5 + (entry * sin(angle) - out * cos(angle)) * 0.5
	else:
		# Straight to the center, then straight to the edge the belt points at.
		point += (entry if distance < 0.5 else out) * (distance - 0.5)
	return Grid.grid_to_screen(point) - Vector2(0.0, HEIGHT)
