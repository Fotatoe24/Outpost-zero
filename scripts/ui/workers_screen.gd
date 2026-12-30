class_name WorkersScreen
extends Control
## P screen: everyone who works here, with their job and what they are doing.
## Clicking a name shows where they are, and Assign gives them a job. Also tells
## who came, left or stopped.

const PORTRAIT_SIDE := 42.0
const NAME_WIDTH := 96.0
const TEXT_WIDTH := 400.0
const ASSIGN_SIZE := Vector2(96.0, 36.0)
const CHOICE_SIZE := Vector2(560.0, 52.0)


## What changes in a row of the list.
class Row:
	var portrait: TextureRect
	var job: Label
	var status: Label


@export var runner: SimulationRunner
@export var player: Player
@export var build_bar: BuildBar
@export var overview: FactoryOverview
@export var machine_panel: MachinePanel
@export var research_screen: ResearchScreen
@export var map_screen: MapScreen
@export var journal_screen: JournalScreen
@export var log_panel: LogPanel
@export var placer: BuildingPlacer
@export var assigner: WorkerAssigner

var _workers: Workers
var _settings: WorkerSettings
var _rows: Dictionary[Worker, Row] = {}

@onready var _list_page: Control = %ListPage
@onready var _count: Label = %Count
@onready var _nobody: Label = %Nobody
@onready var _list: VBoxContainer = %List
@onready var _choice_page: Control = %ChoicePage
@onready var _question: Label = %Question
@onready var _choices: VBoxContainer = %Choices
@onready var _items: HFlowContainer = %Items


func _ready() -> void:
	_workers = runner.simulation.workers
	_settings = _workers.settings
	(%Title as TitleBar).closed.connect(hide)
	(%Back as Button).pressed.connect(_show_list)
	_workers.changed.connect(_on_changed)
	_workers.arrived.connect(_on_arrived)
	_workers.went_hungry.connect(func(worker: Worker) -> void: _tell(_settings.hungry_message, worker))
	_workers.left.connect(func(worker: Worker) -> void: _tell(_settings.leaving_message, worker))
	_workers.job_lost.connect(func(worker: Worker, _job: WorkerJob) -> void: _tell(_settings.job_lost_message, worker))
	assigner.item_needed.connect(_ask_for_item)
	hide()


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_workers"):
		if visible:
			hide()
		else:
			open()
	elif visible and ["toggle_overview", "toggle_research", "toggle_map", "toggle_journal"].any(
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
	journal_screen.hide()
	log_panel.close()
	placer.cancel()
	assigner.cancel()
	_show_list()
	show()


func _show_list() -> void:
	_choice_page.hide()
	_list_page.show()
	_fill_list()


func _fill_list() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	for worker: Worker in _workers.get_all():
		_add_row(worker)
	_nobody.visible = _rows.is_empty()
	_nobody.text = _settings.nobody_text if _workers.is_on else _settings.turned_off_text
	_count.text = "%d / %d" % [_rows.size(), _settings.people.size()]
	_refresh()


func _refresh() -> void:
	for worker: Worker in _rows:
		var row: Row = _rows[worker]
		row.job.text = _workers.describe_job(worker)
		row.status.text = _workers.describe_status(worker)
		row.status.modulate = UiColors.RED if Worker.PROBLEMS.has(worker.status) else UiColors.DIM


func _add_row(worker: Worker) -> void:
	var row := Row.new()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	row.portrait = TextureRect.new()
	row.portrait.texture = WorkerView.get_portrait(worker, _settings)
	row.portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	row.portrait.custom_minimum_size = Vector2.ONE * PORTRAIT_SIDE
	box.add_child(row.portrait)
	var name_button := _create_button(worker.person.name, Vector2(NAME_WIDTH, ASSIGN_SIZE.y))
	name_button.tooltip_text = "Show on the ground"
	name_button.pressed.connect(_find.bind(worker))
	box.add_child(name_button)
	var texts := VBoxContainer.new()
	texts.custom_minimum_size.x = TEXT_WIDTH
	texts.add_theme_constant_override("separation", 0)
	row.job = Label.new()
	texts.add_child(row.job)
	row.status = Label.new()
	texts.add_child(row.status)
	box.add_child(texts)
	var assign := _create_button("Assign", ASSIGN_SIZE)
	assign.pressed.connect(_ask_for_job.bind(worker))
	box.add_child(assign)
	_list.add_child(box)
	_rows[worker] = row


func _find(worker: Worker) -> void:
	hide()
	player.show_point(Grid.grid_to_screen(worker.position))


func _ask_for_job(worker: Worker) -> void:
	_open_choice(_settings.job_question.format({"name": worker.person.name}))
	for job: WorkerJob in _settings.jobs:
		_add_choice(job.display_name, job.description, func() -> void:
			hide()
			assigner.start(worker, job))
	_add_choice(_settings.no_job_text, _settings.no_job_description, func() -> void:
		_workers.assign(worker, null)
		_show_list())


func _ask_for_item(worker: Worker, items: Array[StringName]) -> void:
	_open_choice(_settings.item_question.format({"name": worker.person.name}))
	for item_id: StringName in items:
		var slot := ItemSlot.new(ItemCatalog.find(item_id), true)
		slot.show_count(1)
		slot.clicked.connect(func(_button: MouseButton, _is_all: bool) -> void:
			hide()
			assigner.choose_item(item_id))
		_items.add_child(slot)
	show()


func _open_choice(question: String) -> void:
	for parent: Node in [_choices, _items]:
		for child: Node in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	_question.text = question
	_list_page.hide()
	_choice_page.show()


func _add_choice(title: String, description: String, on_pressed: Callable) -> void:
	var button := _create_button("%s\n%s" % [title, description], CHOICE_SIZE)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(on_pressed)
	_choices.add_child(button)


func _create_button(text: String, side: Vector2) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = side
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	return button


## Whoever is chosen for may be gone.
func _on_changed() -> void:
	if visible:
		_show_list()


func _on_arrived(worker: Worker) -> void:
	_tell(_settings.arrival_message if GameSettings.has_story() else _settings.plain_arrival_message, worker)


func _tell(message: String, worker: Worker) -> void:
	build_bar.show_news(message.format({"name": worker.person.name, "line": worker.person.arrival_line}), _settings.message_seconds)
