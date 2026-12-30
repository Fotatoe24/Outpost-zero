class_name Minimap
extends Control
## The map around the player, under the clock. Makes room for the window of a machine or vehicle.

@export var runner: SimulationRunner
@export var picture: MapPicture
@export var machine_panel: MachinePanel
@export var vehicle_panel: VehiclePanel
@export var filter_panel: FilterPanel

@onready var _view: MapView = %View


func _ready() -> void:
	_view.runner = runner
	_view.picture = picture


func _process(_delta: float) -> void:
	visible = not machine_panel.visible and not vehicle_panel.visible and not filter_panel.visible
