class_name Minimap
extends Control
## The map around the player, under the clock. Makes room for a machine's window.

@export var runner: SimulationRunner
@export var picture: MapPicture
@export var machine_panel: MachinePanel

@onready var _view: MapView = %View


func _ready() -> void:
	_view.runner = runner
	_view.picture = picture


func _process(_delta: float) -> void:
	visible = not machine_panel.visible
