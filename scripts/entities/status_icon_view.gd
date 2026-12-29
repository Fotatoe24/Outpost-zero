class_name StatusIconView
extends Node2D
## Draws an icon above every stopped machine in loaded chunks.

const ICONS: Dictionary[MachineState.Status, Texture2D] = {
	MachineState.Status.NO_POWER: preload("res://assets/sprites/status_no_power.png"),
	MachineState.Status.NO_INPUT: preload("res://assets/sprites/status_no_input.png"),
	MachineState.Status.NOTHING_TO_GATHER: preload("res://assets/sprites/status_no_input.png"),
	MachineState.Status.OUTPUT_FULL: preload("res://assets/sprites/status_output_full.png"),
}

@export var runner: SimulationRunner
@export var world_manager: WorldManager


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	for machine: MachineState in Diagnostics.get_stopped_machines(runner.simulation):
		if ICONS.has(machine.status) and world_manager.is_chunk_loaded(Grid.tile_to_chunk(machine.building.tile)):
			var icon: Texture2D = ICONS[machine.status]
			draw_texture(icon, get_icon_position(machine.building, icon))


## Top left corner of an icon centered just above a building's sprite.
static func get_icon_position(building: PlacedBuilding, icon: Texture2D) -> Vector2:
	var definition: BuildingDefinition = building.definition
	var top: Vector2 = Grid.get_footprint_center(building.get_footprint())
	top += Grid.get_footprint_outline(definition.footprint)[2]
	top.y -= definition.sprites[building.rotation].get_height()
	return top - Vector2(icon.get_width() / 2.0, icon.get_height())
