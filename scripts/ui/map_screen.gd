class_name MapScreen
extends Control
## M screen: the whole map with everything found so far. Also tells what a
## searched ruin held.

@export var runner: SimulationRunner
@export var build_bar: BuildBar
@export var overview: FactoryOverview
@export var machine_panel: MachinePanel
@export var research_screen: ResearchScreen
@export var placer: BuildingPlacer
@export var picture: MapPicture

@onready var _message: Label = %Message
@onready var _legend: HBoxContainer = %Legend
@onready var _view: MapView = %View


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
	_view.runner = runner
	_view.picture = picture
	_add_legend("You", MapMarker.Kind.PLAYER)
	_add_legend("Building", MapMarker.Kind.BUILDING)
	for deposit: DepositDefinition in DepositCatalog.get_all():
		if deposit.drill_speed == 1.0:
			_add_legend(deposit.display_name, MapMarker.Kind.PATCH, ItemCatalog.find(deposit.item_id).icon)
	_add_legend("Rich deposit", MapMarker.Kind.RICH_PATCH)
	_add_legend("Ruin", MapMarker.Kind.RUIN)
	_add_legend("Searched ruin", MapMarker.Kind.SEARCHED_RUIN)
	runner.simulation.ruin_searched.connect(_on_ruin_searched)
	hide()


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_map"):
		if visible:
			hide()
		else:
			open()
	elif visible and (event.is_action_pressed("toggle_overview") or event.is_action_pressed("toggle_research")):
		hide()
	elif visible and event.is_action_pressed("cancel_build"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	overview.hide()
	machine_panel.close()
	research_screen.hide()
	placer.cancel()
	_refresh()
	show()


func _refresh() -> void:
	var simulation: Simulation = runner.simulation
	_message.text = "Explored %d%%   Ruins searched %d / %d" % [
		floori(simulation.exploration.get_share() * 100.0),
		simulation.ruins.get_searched_count(), simulation.ruins.get_all().size(),
	]


func _add_legend(text: String, kind: MapMarker.Kind, icon: Texture2D = null) -> void:
	var entry := HBoxContainer.new()
	entry.add_child(MapMarker.new(kind, icon))
	var label := Label.new()
	label.text = text
	entry.add_child(label)
	_legend.add_child(entry)


func _on_ruin_searched(ruin: RuinData.Ruin) -> void:
	var found: Array[String] = []
	if not ruin.definition.items.is_empty():
		found.append("found %s" % Diagnostics.describe_items(ruin.definition.items))
	if ruin.definition.reveal_radius > 0:
		found.append("the map (M) shows %d tiles around it" % ruin.definition.reveal_radius)
	build_bar.show_status("%s: %s" % [ruin.definition.display_name, ", ".join(found)])
