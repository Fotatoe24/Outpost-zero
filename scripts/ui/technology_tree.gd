class_name TechnologyTree
extends Control
## All technology cards in columns, with lines from each to what it leads to.

signal technology_pressed(technology: TechnologyDefinition)

const COLUMN_GAP := 44.0
const ROW_GAP := 8.0
const TITLE_HEIGHT := 28.0
const LINE_COLOR := Color("6a6a70")
const DONE_LINE_COLOR := Color("7be07b")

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
		last = last.max(technology.place)
	for column: int in last.x + 1:
		var title := Label.new()
		title.text = "Tier %d" % (column + 1)
		title.position.x = column * (TechnologyCard.CARD_SIZE.x + COLUMN_GAP)
		add_child(title)
	var count := Vector2(last + Vector2i.ONE)
	custom_minimum_size = count * TechnologyCard.CARD_SIZE + (count - Vector2.ONE) * Vector2(COLUMN_GAP, ROW_GAP)
	custom_minimum_size.y += TITLE_HEIGHT


func refresh() -> void:
	for card: TechnologyCard in _cards.values():
		card.refresh()
	queue_redraw()


func _draw() -> void:
	for card: TechnologyCard in _cards.values():
		for id: StringName in card.technology.requires:
			var from: TechnologyCard = _cards[id]
			var color: Color = DONE_LINE_COLOR if _research.is_done(from.technology) else LINE_COLOR
			draw_line(from.get_line_start(), card.get_line_end(), color, 3.0, true)
