class_name MapScreen
extends Control
## M screen: the map with everything found so far, the player's markers, and trips
## to other shelters. Also tells what a searched ruin held.

## Between the mouse and the tip beside it.
const TIP_DISTANCE := Vector2(16.0, 12.0)
const TRAVEL_PROBLEMS: Dictionary[Simulation.TravelProblem, String] = {
	Simulation.TravelProblem.NO_SHELTER: "To travel, stand next to another shelter.",
	Simulation.TravelProblem.ALREADY_THERE: "You are here.",
	Simulation.TravelProblem.NIGHT: "You can only travel by day.",
	Simulation.TravelProblem.TOO_FAR_TODAY: "Too far to get there before night.",
}

@export var runner: SimulationRunner
@export var build_bar: BuildBar
@export var overview: FactoryOverview
@export var machine_panel: MachinePanel
@export var research_screen: ResearchScreen
@export var placer: BuildingPlacer
@export var picture: MapPicture

@onready var _message: Label = %Message
@onready var _hint: Label = %Hint
@onready var _legend: HFlowContainer = %Legend
@onready var _view: MapView = %View
@onready var _tip: Control = %Tip
@onready var _tip_title: Label = %TipTitle
@onready var _tip_text: Label = %TipText
@onready var _marker_panel: MarkerPanel = %MarkerPanel


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
	_view.runner = runner
	_view.picture = picture
	_view.clicked.connect(_on_clicked)
	_view.right_clicked.connect(_on_right_clicked)
	_marker_panel.runner = runner
	_add_legend("You", MapMarker.Kind.PLAYER)
	_add_legend("Building", MapMarker.Kind.BUILDING)
	for deposit: DepositDefinition in DepositCatalog.get_all():
		if deposit.drill_speed == 1.0:
			_add_legend(deposit.display_name, MapMarker.Kind.PATCH, ItemCatalog.find(deposit.item_id).icon)
	_add_legend("Rich deposit", MapMarker.Kind.RICH_PATCH)
	_add_legend("Ruin", MapMarker.Kind.RUIN)
	_add_legend("Searched ruin", MapMarker.Kind.SEARCHED_RUIN)
	_add_legend("Vehicle", MapMarker.Kind.VEHICLE)
	_add_legend("Shelter", MapMarker.Kind.SHELTER)
	_add_legend("Marker", MapMarker.Kind.MARKER)
	_add_legend("Last death", MapMarker.Kind.DEATH)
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
	elif visible and ["toggle_overview", "toggle_research", "toggle_journal"].any(
		func(action: String) -> bool: return event.is_action_pressed(action)
	):
		hide()
	elif visible and event.is_action_pressed("cancel_build"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	overview.hide()
	machine_panel.close()
	research_screen.hide()
	placer.cancel()
	_marker_panel.hide()
	_view.reset()
	_refresh()
	show()


func _refresh() -> void:
	var simulation: Simulation = runner.simulation
	_message.text = "Explored %d%%   Ruins searched %d / %d" % [
		floori(simulation.exploration.get_share() * 100.0),
		simulation.ruins.get_searched_count(), simulation.ruins.get_all().size(),
	]
	_hint.text = "Drag, zoom with the wheel, right click to place a marker (%d / %d)" % [
		simulation.markers.get_count(), simulation.exploration_settings.max_markers,
	]
	_update_tip()


## Says what is under the mouse, and how far away.
func _update_tip() -> void:
	var mouse: Vector2 = _view.get_mouse()
	var spot: MapView.Spot = null
	if _view.has_mouse() and not _view.is_dragging() and not _marker_panel.visible:
		spot = _view.get_spot_at(mouse)
	_tip.visible = spot != null
	var is_link: bool = spot != null and (spot.shelter != null or spot.marker != null)
	_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_link else Control.CURSOR_ARROW
	if spot == null:
		return
	_tip_title.text = spot.name
	_tip_text.text = "%d tiles away" % roundi(runner.simulation.player_position.distance_to(spot.get_center()))
	if spot.shelter != null:
		_tip_text.text += "\n" + _describe_trip(spot.shelter)
	_tip.reset_size()
	var place: Vector2 = mouse + TIP_DISTANCE
	if place.x + _tip.size.x > _view.size.x:
		place.x = mouse.x - TIP_DISTANCE.x - _tip.size.x
	if place.y + _tip.size.y > _view.size.y:
		place.y = mouse.y - TIP_DISTANCE.y - _tip.size.y
	_tip.position = place.max(Vector2.ZERO).round()


func _describe_trip(shelter: PlacedBuilding) -> String:
	var problem: Simulation.TravelProblem = runner.simulation.get_travel_problem(shelter)
	if problem != Simulation.TravelProblem.NONE:
		return TRAVEL_PROBLEMS[problem]
	return "Click to travel there (%.1f min)" % (runner.simulation.get_travel_ticks(shelter) / (60.0 * Simulation.TICKS_PER_SECOND))


func _on_clicked(_tile: Vector2i, spot: MapView.Spot) -> void:
	if spot == null:
		return
	if spot.marker != null:
		_marker_panel.open(spot.marker)
	elif spot.shelter != null:
		if runner.simulation.start_travel(spot.shelter):
			hide()
		else:
			build_bar.show_error(_describe_trip(spot.shelter))


func _on_right_clicked(tile: Vector2i, spot: MapView.Spot) -> void:
	var simulation: Simulation = runner.simulation
	if spot != null and spot.marker != null:
		_marker_panel.open(spot.marker)
	elif not simulation.world_data.has_tile(tile):
		return
	elif simulation.markers.get_count() >= simulation.exploration_settings.max_markers:
		build_bar.show_error("There can't be more than %d markers. Click one to remove it." % simulation.exploration_settings.max_markers)
	else:
		_marker_panel.open_new(tile)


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
