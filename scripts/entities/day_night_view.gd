class_name DayNightView
extends CanvasModulate
## Darkens the world at night. The interface is on its own layer.

const DAY_COLOR := Color.WHITE
const NIGHT_COLOR := Color(0.32, 0.36, 0.58)

@export var runner: SimulationRunner
## Helpers such as the build preview, which stay bright.
@export var always_bright: Array[CanvasItem] = []


func _ready() -> void:
	var bright := CanvasItemMaterial.new()
	bright.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	for item: CanvasItem in always_bright:
		item.material = bright
		for child: Node in item.get_children():
			if child is CanvasItem:
				(child as CanvasItem).use_parent_material = true


func _process(_delta: float) -> void:
	color = DAY_COLOR.lerp(NIGHT_COLOR, runner.simulation.clock.get_darkness())
