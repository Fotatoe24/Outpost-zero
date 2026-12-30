class_name CombatView
extends Node2D
## Signs over damaged buildings, and items that rats dropped. Only looks at the
## simulation.

const BROKEN_ICON := preload("res://assets/sprites/status_damaged.png")
const BAR_SIZE := Vector2(30.0, 4.0)
const BAR_COLOR := Color("1b1e24")
## Below the icon that says why a machine stopped.
const BAR_BELOW := 4.0
const ICON_STEP := 10.0

@export var runner: SimulationRunner
@export var world_manager: WorldManager


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var simulation: Simulation = runner.simulation
	for drop: Combat.Drop in simulation.combat.drops:
		if simulation.exploration.is_explored(drop.tile):
			_draw_drop(drop)
	for building: PlacedBuilding in simulation.get_damaged_buildings():
		if world_manager.is_chunk_loaded(Grid.tile_to_chunk(building.tile)):
			_draw_health(building)


func _draw_drop(drop: Combat.Drop) -> void:
	var place: Vector2 = Grid.tile_to_screen(drop.tile) - Vector2(ICON_STEP * (drop.items.size() - 1) / 2.0, 0.0)
	for item_id: StringName in drop.items:
		var icon: Texture2D = ItemCatalog.find(item_id).icon
		draw_texture(icon, (place - icon.get_size() / 2.0).round())
		place.x += ICON_STEP


## A sign while it is broken, or else a bar.
func _draw_health(building: PlacedBuilding) -> void:
	var place: Vector2 = StatusIconView.get_icon_position(building, BROKEN_ICON)
	if building.is_broken():
		draw_texture(BROKEN_ICON, place)
		return
	var bar := Rect2((place + BROKEN_ICON.get_size() * Vector2(0.5, 1.0) + Vector2(0.0, BAR_BELOW) - BAR_SIZE * Vector2(0.5, 1.0)).round(), BAR_SIZE)
	draw_rect(bar.grow(1.0), BAR_COLOR)
	bar.size.x *= 1.0 - float(building.damage) / building.definition.max_health
	draw_rect(bar, UiColors.ORANGE)
