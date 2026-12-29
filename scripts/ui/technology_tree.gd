class_name TechnologyTree
extends Control
## All technology cards in columns, with lines from each to what it leads to.
## A card that covers several columns would need too many, so it says what it needs.

signal technology_pressed(technology: TechnologyDefinition)

const COLUMN_GAP := 38.0
const ROW_GAP := 5.0
## Room on the right for lines within the last column.
const SIDE := 14.0
const TITLE_HEIGHT := 28.0
const LINE_COLOR := Color("5c5e68")
const DONE_LINE_COLOR := UiColors.GREEN

var _research: Research
var _cards: Dictionary[StringName, TechnologyCard] = {}


func setup(research: Research) -> void:
	_research = research
	var last := Vector2i.ZERO
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		var card := TechnologyCard.new(technology, research)
		card.position = Vector2(technology.place) * (TechnologyCard.CARD_SIZE + Vector2(COLUMN_GAP, ROW_GAP))
		card.position.y += TITLE_HEIGHT
		card.pressed.connect(technology_pressed.emit.bind(technology))
		add_child(card)
		_cards[technology.id] = card
		last = last.max(technology.place + Vector2i(technology.columns - 1, 0))
	for column: int in last.x + 1:
		var title := Label.new()
		title.theme_type_variation = &"AccentLabel"
		title.text = "Tier %d" % (column + 1)
		title.position.x = column * (TechnologyCard.CARD_SIZE.x + COLUMN_GAP)
		add_child(title)
	var count := Vector2(last + Vector2i.ONE)
	custom_minimum_size = count * TechnologyCard.CARD_SIZE + (count - Vector2.ONE) * Vector2(COLUMN_GAP, ROW_GAP)
	custom_minimum_size += Vector2(SIDE, TITLE_HEIGHT)


func refresh() -> void:
	for card: TechnologyCard in _cards.values():
		card.refresh()
	queue_redraw()


func _draw() -> void:
	for card: TechnologyCard in _cards.values():
		if card.technology.columns > 1:
			continue
		for id: StringName in card.technology.requires:
			var from: TechnologyCard = _cards[id]
			var color: Color = DONE_LINE_COLOR if _research.is_done(from.technology) else LINE_COLOR
			draw_polyline(_get_line(from, card), color, 3.0, true)


## Within a column around the side, past other columns between their rows, and
## otherwise straight.
func _get_line(from: TechnologyCard, to: TechnologyCard) -> PackedVector2Array:
	var start: Vector2 = from.get_line_start()
	var end: Vector2 = to.get_line_end()
	var distance: int = to.technology.place.x - from.technology.place.x
	if distance == 0:
		end = to.get_line_start()
		var side := Vector2(SIDE - 4.0, 0.0)
		return [start, start + side, end + side, end]
	if distance == 1:
		return [start, end]
	var y: float = to.position.y + to.size.y + ROW_GAP / 2.0
	return [start, Vector2(start.x + COLUMN_GAP, y), Vector2(end.x - COLUMN_GAP, y), end]
