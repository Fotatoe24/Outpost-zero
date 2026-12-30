class_name MarkerPanel
extends Control
## Asks for the name of a marker on the map, new or not. Can also remove it.

@export var runner: SimulationRunner

## Null for a new one.
var _marker: MapMarkers.Marker
var _tile: Vector2i

@onready var _title: TitleBar = %Title
@onready var _name: LineEdit = %Name
@onready var _save: Button = %Save
@onready var _remove: Button = %Remove


func _ready() -> void:
	_name.text_changed.connect(_update_save.unbind(1))
	_name.text_submitted.connect(_on_saved.unbind(1))
	_save.pressed.connect(_on_saved)
	_remove.pressed.connect(_on_removed)
	(%Cancel as Button).pressed.connect(hide)
	_title.closed.connect(hide)
	hide()


## Before the text field gets the key, which would only stop typing.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("pause_menu"):
		hide()
		get_viewport().set_input_as_handled()


func open_new(tile: Vector2i) -> void:
	_marker = null
	_tile = tile
	_open("New marker", "Marker %d" % (runner.simulation.markers.get_count() + 1))


func open(marker: MapMarkers.Marker) -> void:
	_marker = marker
	_open("Marker", marker.name)


func _open(title: String, text: String) -> void:
	_title.title = title
	_remove.visible = _marker != null
	_name.max_length = runner.simulation.exploration_settings.marker_name_length
	_name.text = text
	_update_save()
	show()
	_name.grab_focus()
	_name.select_all()


func _update_save() -> void:
	_save.disabled = _name.text.strip_edges().is_empty()


func _on_saved() -> void:
	if _save.disabled:
		return
	var text: String = _name.text.strip_edges()
	if _marker == null:
		runner.simulation.markers.add(_tile, text)
	else:
		_marker.name = text
	hide()


func _on_removed() -> void:
	runner.simulation.markers.remove(_marker)
	hide()
