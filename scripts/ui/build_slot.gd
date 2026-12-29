class_name BuildSlot
extends Button
## A building in the build bar: its picture, the key that picks it, and a lock
## while it needs research.

const SIDE := 54.0
const MARGIN := 5.0
const LOCKED_COLOR := Color(1.0, 1.0, 1.0, 0.3)

var definition: BuildingDefinition

var _picture := TextureRect.new()
var _lock := LockIcon.new()


func _init(p_definition: BuildingDefinition, number: int) -> void:
	definition = p_definition
	name = String(definition.id)
	theme_type_variation = &"Slot"
	custom_minimum_size = Vector2(SIDE, SIDE)
	toggle_mode = true
	# Without focus, the movement keys can't reach the buttons.
	focus_mode = Control.FOCUS_NONE
	_picture.texture = BuildingPicture.get_frame(definition.sprites[0], definition.frame_count)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	add_child(_picture)
	_lock.position = Vector2.ONE * (SIDE - LockIcon.SIDE) / 2.0
	add_child(_lock)
	var badge := PanelContainer.new()
	badge.theme_type_variation = &"KeyBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = Vector2(2.0, 2.0)
	var key := Label.new()
	key.theme_type_variation = &"BadgeLabel"
	key.text = str(number)
	badge.add_child(key)
	add_child(badge)


func is_locked() -> bool:
	return _lock.visible


func show_locked(locked: bool) -> void:
	_lock.visible = locked
	_picture.self_modulate = LOCKED_COLOR if locked else Color.WHITE
	theme_type_variation = &"LockedSlot" if locked else &"Slot"
