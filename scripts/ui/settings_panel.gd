class_name SettingsPanel
extends Control
## Volumes and fullscreen. Every change applies and is saved at once.

const SLIDER_SIZE := Vector2(260.0, 28.0)
const PERCENT_WIDTH := 64.0
const STEP := 5.0

var _sliders: Dictionary[StringName, HSlider] = {}

@onready var _list: GridContainer = %List
@onready var _fullscreen: Button = %Fullscreen


func _ready() -> void:
	for bus: StringName in GameSettings.BUS_NAMES:
		_add_slider(bus)
	_fullscreen.pressed.connect(_toggle_fullscreen)
	(%Back as Button).pressed.connect(hide)
	(%Title as TitleBar).closed.connect(hide)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause_menu"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	for bus: StringName in _sliders:
		_sliders[bus].value = GameSettings.get_volume(bus) * 100.0
	_show_fullscreen()
	show()


func _toggle_fullscreen() -> void:
	GameSettings.set_fullscreen(not GameSettings.is_fullscreen())
	_show_fullscreen()


func _show_fullscreen() -> void:
	_fullscreen.text = "Fullscreen: %s" % ("On" if GameSettings.is_fullscreen() else "Off")


func _add_slider(bus: StringName) -> void:
	var title := Label.new()
	title.text = GameSettings.BUS_NAMES[bus]
	_list.add_child(title)
	var slider := HSlider.new()
	slider.custom_minimum_size = SLIDER_SIZE
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.step = STEP
	_list.add_child(slider)
	_sliders[bus] = slider
	var percent := Label.new()
	percent.custom_minimum_size.x = PERCENT_WIDTH
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent.text = "0%"
	_list.add_child(percent)
	slider.value_changed.connect(func(value: float) -> void:
		percent.text = "%d%%" % roundi(value)
		if not is_equal_approx(GameSettings.get_volume(bus), value / 100.0):
			GameSettings.set_volume(bus, value / 100.0))
