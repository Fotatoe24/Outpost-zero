class_name GearOptions
extends HBoxContainer
## Buttons that switch weight and wear on or off.

signal changed

var has_weight: bool = true
var has_wear: bool = true

var _weight: Button
var _wear: Button


func _ready() -> void:
	_weight = _add_button("Carrying too much makes you slower")
	_wear = _add_button("Tools and clothes wear down, until you repair them at a Workbench")
	_weight.pressed.connect(_choose.bind(true))
	_wear.pressed.connect(_choose.bind(false))
	show_chosen(has_weight, has_wear)


func show_chosen(p_has_weight: bool, p_has_wear: bool) -> void:
	has_weight = p_has_weight
	has_wear = p_has_wear
	_weight.text = "Weight: %s" % ("On" if has_weight else "Off")
	_wear.text = "Gear wear: %s" % ("On" if has_wear else "Off")


func _choose(is_weight: bool) -> void:
	show_chosen(has_weight != is_weight, has_wear == is_weight)
	changed.emit()


func _add_button(tip: String) -> Button:
	var button := Button.new()
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(button)
	return button
