class_name TechnologyCard
extends Button
## One technology in the research screen: its name, state, effect, cost and time.

const CARD_SIZE := Vector2(340.0, 84.0)
const SMALL_FONT_SIZE := 15
const FONT_SIZE := 18
const COST_ICON_SIZE := 24.0
const MARGIN := 4
const STATE_COLORS: Dictionary[Research.State, Color] = {
	Research.State.LOCKED: Color("8c8c8c"),
	Research.State.AVAILABLE: Color("ffffff"),
	Research.State.IN_PROGRESS: Color("ffd84a"),
	Research.State.DONE: Color("7be07b"),
}

var technology: TechnologyDefinition

var _research: Research
var _state := Label.new()
var _layout := VBoxContainer.new()
var _style := StyleBoxFlat.new()
## Item ID -> label with the amount.
var _amounts: Dictionary[StringName, Label] = {}


func _init(p_technology: TechnologyDefinition, research: Research) -> void:
	technology = p_technology
	_research = research
	name = String(technology.id)
	var width: float = technology.columns * (CARD_SIZE.x + TechnologyTree.COLUMN_GAP) - TechnologyTree.COLUMN_GAP
	custom_minimum_size = Vector2(width, CARD_SIZE.y)
	size = custom_minimum_size
	focus_mode = Control.FOCUS_NONE
	_style.bg_color = Color("26262a")
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(3)
	for style_name: StringName in [&"normal", &"hover", &"pressed"]:
		add_theme_stylebox_override(style_name, _style)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, MARGIN)
	_layout.offset_left = 2 * MARGIN
	_layout.offset_right = -2 * MARGIN
	_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout.add_theme_constant_override("separation", 0)
	add_child(_layout)
	var header: HBoxContainer = _add_row()
	var title := Label.new()
	title.text = technology.display_name
	title.add_theme_font_size_override("font_size", FONT_SIZE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_state.add_theme_font_size_override("font_size", SMALL_FONT_SIZE)
	header.add_child(_state)
	var effect := Label.new()
	effect.text = technology.effect
	effect.add_theme_font_size_override("font_size", SMALL_FONT_SIZE)
	effect.modulate = Color("c8c8c8")
	_layout.add_child(effect)
	var costs: HBoxContainer = _add_row()
	for item_id: StringName in technology.cost:
		costs.add_child(ItemIcon.new(ItemCatalog.find(item_id), COST_ICON_SIZE))
		_amounts[item_id] = Label.new()
		_amounts[item_id].add_theme_font_size_override("font_size", FONT_SIZE)
		costs.add_child(_amounts[item_id])
	var time := Label.new()
	time.add_theme_font_size_override("font_size", FONT_SIZE)
	time.text = "%d s" % roundi(technology.seconds)
	time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	costs.add_child(time)


func refresh() -> void:
	var state: Research.State = _research.get_state(technology)
	_state.text = _get_state_text(state)
	_state.modulate = STATE_COLORS[state]
	_style.border_color = STATE_COLORS[state].darkened(0.3)
	_layout.modulate = Color(1.0, 1.0, 1.0, 0.6 if state == Research.State.LOCKED else 1.0)
	var is_counting: bool = state != Research.State.DONE and _research.is_started(technology)
	for item_id: StringName in _amounts:
		var needed: int = technology.cost[item_id]
		var received: int = _research.get_items(technology).get_count(item_id)
		_amounts[item_id].text = "%d/%d" % [received, needed] if is_counting else str(needed)


## Where lines from earlier and to later technologies end.
func get_line_start() -> Vector2:
	return position + Vector2(size.x, size.y / 2.0)


func get_line_end() -> Vector2:
	return position + Vector2(0.0, size.y / 2.0)


func _get_state_text(state: Research.State) -> String:
	var percent: int = 100 * _research.get_ticks(technology) / Research.get_duration(technology)
	match state:
		Research.State.LOCKED:
			return "Locked"
		Research.State.DONE:
			return "Done"
		Research.State.IN_PROGRESS:
			return "In progress, %d%%" % percent
	return "Paused, %d%%" % percent if _research.is_started(technology) else "Available"


func _add_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout.add_child(row)
	return row
