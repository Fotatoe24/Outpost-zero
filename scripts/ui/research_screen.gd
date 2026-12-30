class_name ResearchScreen
extends Control
## Y screen: the technology tree. Clicking an available technology makes the
## Research Station work on it.

@export var runner: SimulationRunner
@export var build_bar: BuildBar
@export var overview: FactoryOverview
@export var machine_panel: MachinePanel
@export var placer: BuildingPlacer

@onready var _message: Label = %Message
@onready var _tree: TechnologyTree = %Tree


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
	_tree.setup(runner.simulation.research)
	_tree.technology_pressed.connect(_on_technology_pressed)
	machine_panel.research_requested.connect(open)
	runner.simulation.research.finished.connect(_on_finished)
	hide()


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_research"):
		if visible:
			hide()
		else:
			open()
	elif visible and (event.is_action_pressed("toggle_overview") or event.is_action_pressed("toggle_journal")):
		hide()
	elif visible and event.is_action_pressed("cancel_build"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	overview.hide()
	machine_panel.close()
	placer.cancel()
	_refresh()
	show()


func _refresh() -> void:
	_tree.refresh()
	var simulation: Simulation = runner.simulation
	var current: TechnologyDefinition = simulation.research.current
	if not simulation.has_research_station():
		_message.text = "Build a Research Station to start"
	elif current == null:
		_message.text = "Click an available technology to research it"
	elif simulation.research.is_ready():
		_message.text = "%s: all items delivered" % current.display_name
	else:
		var missing: Dictionary[StringName, int] = simulation.research.get_missing_items(current)
		_message.text = "Bring %s" % Diagnostics.describe_items(missing)


func _on_technology_pressed(technology: TechnologyDefinition) -> void:
	runner.simulation.choose_technology(technology)
	_refresh()


func _on_finished(technology: TechnologyDefinition) -> void:
	build_bar.show_status("Researched: %s" % technology.display_name)
