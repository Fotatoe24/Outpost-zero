class_name StatRow
extends HBoxContainer
## A name, a bar and a value, such as "Busy [==  ] 33%".

const NAME_WIDTH := 62.0
const VALUE_WIDTH := 104.0

@export var title: String:
	set(value):
		title = value
		_title.text = value
@export var color := UiColors.GOLD:
	set(value):
		color = value
		_bar.color = value

var _title := Label.new()
var _bar := ColorBar.new()
var _value := Label.new()


func _init(p_title: String = "", p_color: Color = UiColors.GOLD) -> void:
	title = p_title
	color = p_color
	_title.theme_type_variation = &"DimLabel"
	_title.custom_minimum_size.x = NAME_WIDTH
	add_child(_title)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_bar)
	_value.theme_type_variation = &"StrongLabel"
	_value.custom_minimum_size.x = VALUE_WIDTH
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_value)


## `share` fills the bar, from 0 to 1.
func show_value(text: String, share: float) -> void:
	_value.text = text
	_bar.value = share


func get_text() -> String:
	return _value.text
