class_name SurvivalPanel
extends Control
## The player's needs, the time of day, warnings, and the message after dying.
## 1 eats and 2 drinks.

## A new warning is shown.
signal warned

const ICONS: Dictionary[Survival.Need, Texture2D] = {
	Survival.Need.HEALTH: preload("res://assets/sprites/icon_health.png"),
	Survival.Need.FOOD: preload("res://assets/sprites/item_food.png"),
	Survival.Need.WATER: preload("res://assets/sprites/item_clean_water.png"),
	Survival.Need.WARMTH: preload("res://assets/sprites/icon_warmth.png"),
}
const COLORS: Dictionary[Survival.Need, Color] = {
	Survival.Need.HEALTH: Color("e0524a"),
	Survival.Need.FOOD: Color("d99a3d"),
	Survival.Need.WATER: Color("4aa3e0"),
	Survival.Need.WARMTH: Color("f0743a"),
}
const WARNINGS: Dictionary[Survival.Need, String] = {
	Survival.Need.HEALTH: "Health is low. Keep food, water and warmth above 30.",
	Survival.Need.FOOD: "Hungry: press 1 to eat. No food? Pick berries with E.",
	Survival.Need.WATER: "Thirsty: press 2 to drink. No water? Build a Water Collector.",
	Survival.Need.WARMTH: "Cold: go to a lit campfire or a shelter.",
}
const LOSING_HEALTH := "Losing health! "
const NIGHT_NOTICE := "Night is coming. Stay near a lit campfire."
const SLEEP_HINT := "Hold E to sleep until morning."
const NOTICE_SECONDS := 10.0
const DEATH_SECONDS := 8.0
const ICON_SIDE := 26.0
const BAR_SIZE := Vector2(84.0, 16.0)
const BLINKS_PER_SECOND := 2.0

@export var runner: SimulationRunner
@export var build_bar: BuildBar

## The warning or hint shown now.
var _message: String = ""
var _bars: Dictionary[Survival.Need, ProgressBar] = {}

@onready var _grid: GridContainer = %Needs
@onready var _day: Label = %Day
@onready var _time: Label = %Time
@onready var _death: Control = %Death
@onready var _lost: Label = %Lost
@onready var _death_timer: Timer = %DeathTimer
@onready var _notice_timer: Timer = %NoticeTimer


func _ready() -> void:
	for need: Survival.Need in Survival.NAMES:
		_add_bar(need)
	_death.hide()
	_death_timer.timeout.connect(_death.hide)
	runner.simulation.player_died.connect(_on_player_died)
	runner.simulation.night_noticed.connect(_notice_timer.start.bind(NOTICE_SECONDS))


func _process(_delta: float) -> void:
	var simulation: Simulation = runner.simulation
	_day.text = "Day %d" % simulation.clock.get_day()
	_time.text = simulation.clock.get_time_text()
	var is_blinked_off: bool = fmod(Time.get_ticks_msec() / 1000.0 * BLINKS_PER_SECOND, 1.0) > 0.5
	for need: Survival.Need in _bars:
		_bars[need].value = simulation.survival.get_value(need)
		var is_dimmed: bool = is_blinked_off and simulation.survival.is_low(need)
		(_bars[need].get_parent() as Control).modulate.a = 0.35 if is_dimmed else 1.0
	var message: String = _get_message(simulation)
	if message != _message:
		_message = message
		build_bar.show_warning(message)
		if not message.is_empty() and message != SLEEP_HINT:
			warned.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("eat"):
		_consume(Survival.Need.FOOD, "Not hungry", "No food. Pick berries with E.")
	elif event.is_action_pressed("drink"):
		_consume(Survival.Need.WATER, "Not thirsty", "No water. Build a Water Collector.")


func _consume(need: Survival.Need, full_message: String, missing_message: String) -> void:
	var simulation: Simulation = runner.simulation
	if not simulation.can_consume(need):
		build_bar.show_error(full_message)
		return
	var item: ItemDefinition = simulation.consume(need)
	if item == null:
		build_bar.show_error(missing_message)
	elif item.health_change < 0.0:
		build_bar.show_status("%s: %d health" % [item.display_name, roundi(item.health_change)])


func _get_message(simulation: Simulation) -> String:
	var warning: int = simulation.survival.get_warning()
	if simulation.survival.is_losing_health():
		return LOSING_HEALTH + WARNINGS[warning]
	if not _notice_timer.is_stopped():
		return NIGHT_NOTICE
	if warning >= 0:
		return WARNINGS[warning]
	if simulation.can_sleep() and not simulation.is_sleeping:
		return SLEEP_HINT
	return ""


func _add_bar(need: Survival.Need) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = Survival.NAMES[need].capitalize()
	var icon := TextureRect.new()
	icon.texture = ICONS[need]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(ICON_SIDE, ICON_SIDE)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = BAR_SIZE
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = COLORS[need]
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	_grid.add_child(row)
	_bars[need] = bar


func _on_player_died(lost: Dictionary[StringName, int], is_at_shelter: bool) -> void:
	var parts: Array[String] = []
	for item_id: StringName in lost:
		parts.append("%d %s" % [lost[item_id], ItemCatalog.find(item_id).display_name.to_lower()])
	var place: String = "at your shelter" if is_at_shelter else "where you started"
	_lost.text = "You woke up %s.\nLost: %s" % [place, ", ".join(parts) if not parts.is_empty() else "nothing"]
	_death.show()
	_death_timer.start(DEATH_SECONDS)
