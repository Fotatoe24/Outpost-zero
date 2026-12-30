class_name JournalScreen
extends Control
## J screen: every log and note found so far, and what the survivor wrote, under
## the name of who wrote it.

const TEXT_WIDTH := 600.0

@export var runner: SimulationRunner
@export var overview: FactoryOverview
@export var machine_panel: MachinePanel
@export var research_screen: ResearchScreen
@export var map_screen: MapScreen
@export var log_panel: LogPanel
@export var placer: BuildingPlacer
@export var ending: EndingScreen

@onready var _message: Label = %Message
## Only for games that are finished.
@onready var _ending_button: Button = %WatchEnding
@onready var _scroll: ScrollContainer = %Scroll
@onready var _list: VBoxContainer = %List


func _ready() -> void:
	(%Title as TitleBar).closed.connect(hide)
	_ending_button.pressed.connect(_watch_ending)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_journal"):
		if visible:
			hide()
		else:
			open()
	elif visible and ["toggle_overview", "toggle_research", "toggle_map"].any(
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
	map_screen.hide()
	log_panel.close()
	placer.cancel()
	_refresh()
	_scroll.scroll_vertical = 0
	show()


func _refresh() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var story: Story = runner.simulation.story
	_message.text = "Logs %s   Notes %s" % [story.describe_logs(), story.describe_notes()]
	_ending_button.visible = story.is_over or runner.simulation.progress.has_counted(ObjectiveProgress.CALLED_FOR_HELP)
	for author: String in story.settings.authors:
		var texts: Array[StoryText] = story.get_journal(author)
		if texts.is_empty():
			continue
		_add_label(author, &"TitleLabel")
		for text: StoryText in texts:
			if not text.title.is_empty():
				_add_label(text.title, &"AccentLabel")
			_add_label(text.text)
	if _list.get_child_count() == 0:
		_add_label("Nothing yet. Search ruins to find what others left behind.", &"DimLabel")


func _watch_ending() -> void:
	hide()
	ending.play()


func _add_label(text: String, variation: StringName = &"") -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = TEXT_WIDTH
	_list.add_child(label)
