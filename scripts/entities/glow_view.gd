class_name GlowView
extends Node2D
## A soft glow around working machines at night. Drawn as a picture that brightens
## what is below, because only a few real lights can shine on the same ground.
## After the ending, the old factories glow, too.

const STRENGTH := 0.24

@export var runner: SimulationRunner
@export var world_manager: WorldManager


func _ready() -> void:
	var adding := CanvasItemMaterial.new()
	adding.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	adding.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = adding
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _process(_delta: float) -> void:
	visible = runner.simulation.clock.get_darkness() > 0.0
	if visible:
		queue_redraw()


## The machines that glow now.
func get_glowing() -> Array[MachineState]:
	var glowing: Array[MachineState] = []
	if runner.simulation.clock.get_darkness() > 0.0:
		for machine: MachineState in runner.simulation.machines.values():
			if machine.definition.glow_radius > 0.0 and machine.status == MachineState.Status.WORKING:
				if world_manager.is_chunk_loaded(Grid.tile_to_chunk(machine.building.tile)):
					glowing.append(machine)
	return glowing


func _draw() -> void:
	var color := Color(Building.LIGHT_COLOR, STRENGTH * runner.simulation.clock.get_darkness())
	for machine: MachineState in get_glowing():
		_draw_glow(machine.building.get_footprint(), machine.definition.glow_radius, color)
	for ruin: RuinData.Ruin in SmokeView.get_awake_ruins(runner.simulation):
		_draw_glow(ruin.get_footprint(), ruin.definition.glow_radius, color)


func _draw_glow(footprint: Rect2i, radius: float, color: Color) -> void:
	var size := Vector2(Grid.TILE_SIZE) * radius * 2.0
	var center: Vector2 = Grid.get_footprint_center(footprint)
	draw_texture_rect(Building.get_light_texture(), Rect2(center - size / 2.0, size), false, color)
