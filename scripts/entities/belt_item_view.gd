class_name BeltItemView
extends Node2D
## Draws the items on belts in loaded chunks. Only displays the simulation.

## Belt surfaces are this many pixels above the ground.
const HEIGHT := 8.0

@export var runner: SimulationRunner
@export var world_manager: WorldManager


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# Items are drawn between their last two positions, for smooth movement.
	var remaining: float = 1.0 - runner.get_tick_fraction()
	for belt: BeltState in runner.simulation.belts.belts.values():
		if belt.items.is_empty() or not world_manager.is_chunk_loaded(Grid.tile_to_chunk(belt.building.tile)):
			continue
		for item: BeltState.Item in belt.items:
			var icon: Texture2D = ItemCatalog.find(item.id).icon
			var point: Vector2 = get_item_point(belt, item, item.position - item.moved * remaining)
			draw_texture(icon, (point - icon.get_size() / 2.0).round())


## Items travel from the edge they entered by to the center, then to the edge
## the belt points at.
static func get_item_point(belt: BeltState, item: BeltState.Item, belt_position: float) -> Vector2:
	var from_center: float = belt_position / BeltState.LENGTH - 0.5
	var direction: int = item.entry if from_center < 0.0 else belt.building.rotation
	var center: Vector2 = Vector2(belt.building.tile) + Vector2(0.5, 0.5)
	var point: Vector2 = center + Vector2(Grid.DIRECTIONS[direction]) * from_center
	return Grid.grid_to_screen(point) - Vector2(0.0, HEIGHT)
