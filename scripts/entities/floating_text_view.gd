class_name FloatingTextView
extends Node2D
## Texts such as "+1 wood" that rise from what the player gathers and fade out.

const SECONDS := 1.2
const RISE := 26.0
## Above the middle of the tile.
const START_HEIGHT := 34.0
const FONT_SIZE := 16
const LINE_HEIGHT := 18.0


class Text:
	var content: String
	var place: Vector2
	var age: float = 0.0


@export var runner: SimulationRunner

var _texts: Array[Text] = []


func _ready() -> void:
	runner.simulation.item_gathered.connect(_on_item_gathered)
	runner.simulation.ruin_searched.connect(_on_ruin_searched)
	runner.simulation.prop_dismantled.connect(_on_prop_dismantled)
	runner.simulation.combat.picked_up.connect(_on_picked_up)


func _process(delta: float) -> void:
	if _texts.is_empty():
		return
	for text: Text in _texts:
		text.age += delta
	_texts = _texts.filter(func(text: Text) -> bool: return text.age < SECONDS)
	queue_redraw()


func get_contents() -> Array[String]:
	var contents: Array[String] = []
	for text: Text in _texts:
		contents.append(text.content)
	return contents


func _draw() -> void:
	var font: Font = ThemeDB.get_project_theme().default_font
	for text: Text in _texts:
		var share: float = text.age / SECONDS
		var alpha: float = 1.0 - share * share
		var width: float = font.get_string_size(text.content, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		var start: Vector2 = (text.place - Vector2(width / 2.0, RISE * share)).round()
		draw_string_outline(font, start, text.content, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, Color(Color.BLACK, alpha))
		draw_string(font, start, text.content, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(UiColors.TEXT, alpha))


func _add(item_id: StringName, amount: int, place: Vector2) -> void:
	var text := Text.new()
	text.content = "+%d %s" % [amount, ItemCatalog.find(item_id).display_name.to_lower()]
	text.place = place
	_texts.append(text)


func _on_item_gathered(item_id: StringName) -> void:
	_add(item_id, 1, Grid.tile_to_screen(runner.simulation.gathering.target) - Vector2(0.0, START_HEIGHT))


func _on_picked_up(drop: Combat.Drop) -> void:
	var place: Vector2 = Grid.tile_to_screen(drop.tile) - Vector2(0.0, START_HEIGHT)
	for item_id: StringName in drop.items:
		_add(item_id, drop.items[item_id], place)
		place.y -= LINE_HEIGHT


func _on_ruin_searched(ruin: RuinData.Ruin) -> void:
	_add_all(ruin.definition.items, ruin.get_footprint())


func _on_prop_dismantled(prop: PropData.Prop) -> void:
	_add_all(prop.definition.items, prop.get_footprint())


func _add_all(items: Dictionary[StringName, int], footprint: Rect2i) -> void:
	var place: Vector2 = Grid.get_footprint_center(footprint) - Vector2(0.0, START_HEIGHT)
	for item_id: StringName in items:
		_add(item_id, items[item_id], place)
		place.y -= LINE_HEIGHT
