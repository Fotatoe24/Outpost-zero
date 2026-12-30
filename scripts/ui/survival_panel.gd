class_name SurvivalPanel
extends Control
## The player's needs, the time of day, warnings, and the message after dying.
## F eats, G drinks, H uses medicine, and a click on the health bar a medkit.

## A new warning is shown.
signal warned
## The player ate or drank with F or G.
signal consumed(need: Survival.Need)

const ICONS: Dictionary[Survival.Need, Texture2D] = {
	Survival.Need.HEALTH: preload("res://assets/sprites/icon_health.png"),
	Survival.Need.FOOD: preload("res://assets/sprites/item_food.png"),
	Survival.Need.WATER: preload("res://assets/sprites/item_clean_water.png"),
	Survival.Need.WARMTH: preload("res://assets/sprites/icon_warmth.png"),
}
const COLORS: Dictionary[Survival.Need, Color] = {
	Survival.Need.HEALTH: Color("c04248"),
	Survival.Need.FOOD: UiColors.ORANGE,
	Survival.Need.WATER: Color("3f8099"),
	Survival.Need.WARMTH: UiColors.GOLD,
}
const WARNINGS: Dictionary[Survival.Need, String] = {
	Survival.Need.HEALTH: "Health is low. Keep food, water and warmth above 30.",
	Survival.Need.FOOD: "Hungry: press F to eat. No food? Pick berries with E.",
	Survival.Need.WATER: "Thirsty: press G to drink. No water? Build a Water Collector.",
	Survival.Need.WARMTH: "Cold: go to a lit campfire or a shelter.",
}
const MEDKIT_WARNING := "Health is low. Click the health bar to use a medkit."
const HEALTH_TOOLTIP := "Health\nClick: use a medkit (%d)"
const RUIN_ICON := preload("res://assets/sprites/icon_ruin.png")
const LOSING_HEALTH := "Losing health! "
const NIGHT_NOTICE := "Night is coming. Stay near a lit campfire."
## The name of the weather, the minutes until it comes, and how to prepare.
const WEATHER_NOTICE := "%s in %d %s. %s"
const THREAT_ICON := preload("res://assets/sprites/icon_threat.png")
## The direction, and when.
const ATTACK_NOTICE := "Attack from the %s in %s. Prepare your defenses."
const SLEEP_HINT := "Hold E to sleep until morning."
const FIGHT_HINT := "Hold E to fight."
## The building, and the item.
const REPAIR_HINT := "Hold E to repair the %s."
const NO_REPAIR_HINT := "The %s is damaged. Repairs need a %s."
const DAMAGED_ICON := preload("res://assets/sprites/status_damaged.png")
const TOXIC_ICON := preload("res://assets/sprites/barrels_toxic.png")
## Their name.
const TOXIC_WARNING := "%s hurt you! Step away, or hold E to dismantle them."
const RADIATION_ICON := preload("res://assets/sprites/Update2_Dangerous_Places/icon_radiation.png")
const BANDAGE_ICON := preload("res://assets/sprites/Update2_Dangerous_Places/item_bandage.png")
const CRITICAL_WARNING := "Radiation is draining your health! Get away, and take rad pills with H."
const RADIATION_WARNING := "Radiation! It builds up while you stay here."
const IRRADIATED_NOTICE := "Irradiated: health recovers slowly. Rad pills help, with H."
const INJURED_NOTICE := "Injured: you walk slower until you use a bandage with H."
## The name of the vehicle.
const DRIVE_HINT := "Press E to drive the %s."
const TRUCK_HINT := "Press E to look at the %s."
const WRECK_HINT := "This %s is broken. Press E to look at it."
const DISMANTLE_HINT := "Hold E to dismantle the %s."
const SEARCH_HINT := "Hold E to search the %s."
## Its name, which search it is, and how many there are.
const SEARCHES_HINT := "Hold E to search the %s (%d of %d)."
const FIX_HINT := "Hold E to repair the %s."
## Its name, and the items.
const NO_PARTS_HINT := "The %s can be repaired with %s."
const FIXED_NOTICE := "The %s works again"
const TECHNOLOGY_NOTICE := "The lab's notes explain %s. It is researched now."
const NOTICE_SECONDS := 10.0
const DEATH_SECONDS := 8.0
const ICON_SIDE := 24.0
const BAR_WIDTH := 60.0
const BLINKS_PER_SECOND := 2.0

@export var runner: SimulationRunner
@export var build_bar: BuildBar
@export var player: Player

## Where the player was, to notice entering another region.
var _region: RegionDefinition
## The warning or hint shown now.
var _message: String = ""
## Shown while the notice timer runs.
var _notice: String = ""
var _notice_icon: Texture2D
## Hints are no reason to worry, so they make no sound.
var _is_hint: bool = false
var _is_urgent: bool = false
## Null for hints without one.
var _icon: Texture2D
var _bars: Dictionary[Survival.Need, ColorBar] = {}

@onready var _grid: GridContainer = %Needs
@onready var _weather: Control = %Weather
@onready var _weather_name: Label = %WeatherName
@onready var _weather_time: Label = %WeatherTime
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
	# Before that, it would hide the collapse.
	player.got_up.connect(_show_death)
	runner.simulation.night_noticed.connect(_show_notice.bind(NIGHT_NOTICE, ICONS[Survival.Need.WARMTH]))
	runner.simulation.ailments.injured.connect(_show_notice.bind(INJURED_NOTICE, BANDAGE_ICON))
	runner.simulation.ailments.irradiated.connect(_show_notice.bind(IRRADIATED_NOTICE, RADIATION_ICON))
	runner.simulation.prop_repaired.connect(func(prop: PropData.Prop) -> void:
		build_bar.show_status(FIXED_NOTICE % prop.definition.display_name.to_lower()))
	runner.simulation.technology_found.connect(func(technology: TechnologyDefinition) -> void:
		build_bar.show_status(TECHNOLOGY_NOTICE % technology.display_name))
	runner.simulation.weather.warned.connect(_on_weather_warned)
	runner.simulation.combat.warned.connect(_on_attack_warned)


func _process(_delta: float) -> void:
	var simulation: Simulation = runner.simulation
	_day.text = "Day %d" % simulation.clock.get_day()
	_time.text = simulation.clock.get_time_text()
	_show_weather(simulation)
	_show_medkits(simulation)
	var is_blinked_off: bool = fmod(Time.get_ticks_msec() / 1000.0 * BLINKS_PER_SECOND, 1.0) > 0.5
	for need: Survival.Need in _bars:
		_bars[need].value = simulation.survival.get_value(need)
		var is_dimmed: bool = is_blinked_off and simulation.survival.is_low(need)
		(_bars[need].get_parent() as Control).modulate.a = 0.35 if is_dimmed else 1.0
	if simulation.get_region() != _region:
		_region = simulation.get_region()
		if not _region.notice.is_empty():
			build_bar.show_status(_region.notice)
	var message: String = _get_message(simulation)
	if message != _message:
		_message = message
		build_bar.show_warning(message, _icon, _is_urgent)
		if not message.is_empty() and not _is_hint:
			warned.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("eat"):
		_consume(Survival.Need.FOOD, "Not hungry", "No food. Pick berries with E.")
	elif event.is_action_pressed("drink"):
		_consume(Survival.Need.WATER, "Not thirsty", "No water. Build a Water Collector.")
	elif event.is_action_pressed("heal") and runner.simulation.vehicles.driven == null:
		_use_medicine()


func _consume(need: Survival.Need, full_message: String, missing_message: String) -> void:
	var simulation: Simulation = runner.simulation
	if not simulation.can_consume(need):
		build_bar.show_error(full_message)
		return
	var item: ItemDefinition = simulation.consume(need)
	if item == null:
		build_bar.show_error(missing_message)
		return
	consumed.emit(need)
	if item.health_change < 0.0:
		build_bar.show_status("%s: %d health" % [item.display_name, roundi(item.health_change)])


func _use_medkit() -> void:
	var item: ItemDefinition = runner.simulation.use_medkit()
	if item != null:
		build_bar.show_status("You used: %s" % item.display_name)
	elif not runner.simulation.needs_medkit():
		build_bar.show_error("You need no medkit")
	else:
		build_bar.show_error("No medkit. A Chemistry Lab can make some.")


func _use_medicine() -> void:
	var ailments: Ailments = runner.simulation.ailments
	var item: ItemDefinition = runner.simulation.use_medicine()
	if item != null:
		build_bar.show_status("You used: %s" % item.display_name)
		if not item.cures_injury:
			consumed.emit(Survival.Need.WATER)
	elif ailments.is_injured:
		build_bar.show_error("No bandage. Make one from cloth at a Workbench.")
	elif ailments.get_radiation() >= ailments.settings.treat_from:
		build_bar.show_error("No rad pills. Hospitals have some, or make them in a Chemistry Lab.")
	else:
		build_bar.show_error("You need no medicine")


func _get_message(simulation: Simulation) -> String:
	var warning: int = simulation.survival.get_warning()
	_is_hint = false
	_is_urgent = simulation.survival.is_losing_health()
	var harmful: PropData.Prop = simulation.props.get_harmful_at(simulation.player_position)
	if harmful != null:
		_is_urgent = true
		_icon = TOXIC_ICON
		return TOXIC_WARNING % harmful.definition.display_name
	if _is_urgent:
		_icon = ICONS[Survival.Need.HEALTH]
		return LOSING_HEALTH + WARNINGS[warning]
	if simulation.ailments.is_critical():
		_is_urgent = true
		_icon = RADIATION_ICON
		return CRITICAL_WARNING
	if not _notice_timer.is_stopped():
		_icon = _notice_icon
		return _notice
	if warning >= 0:
		_icon = ICONS[warning]
		_is_urgent = warning == Survival.Need.HEALTH
		return MEDKIT_WARNING if _is_urgent and simulation.has_medkit() else WARNINGS[warning]
	# Beside a ruin, its hint says more, and the edges of the screen still glow.
	if simulation.gathering.get_target_ruin() == null and simulation.radiation.get_rate(simulation.player_position) > 0.0:
		_icon = RADIATION_ICON
		return RADIATION_WARNING
	var defenses: Defenses = simulation.defenses
	if defenses.near_enemy != null:
		_is_hint = true
		_icon = THREAT_ICON
		return FIGHT_HINT
	if defenses.near_damaged != null:
		_is_hint = true
		_icon = DAMAGED_ICON
		var building_name: String = defenses.near_damaged.definition.display_name
		if defenses.can_repair():
			return REPAIR_HINT % building_name
		return NO_REPAIR_HINT % [building_name, ItemCatalog.find(simulation.combat.settings.repair_item).display_name]
	if simulation.can_sleep() and not simulation.is_sleeping:
		_is_hint = true
		_icon = null
		return SLEEP_HINT
	var vehicle: Vehicle = simulation.get_vehicle_to_enter()
	if vehicle != null:
		_is_hint = true
		_icon = null
		if vehicle.route != null:
			return TRUCK_HINT % vehicle.definition.display_name.to_lower()
		return (WRECK_HINT if vehicle.is_wreck() else DRIVE_HINT) % vehicle.definition.display_name.to_lower()
	if simulation.vehicles.driven != null:
		return ""
	var ruin: RuinData.Ruin = simulation.gathering.get_target_ruin()
	if ruin != null and not simulation.is_gathering:
		_is_hint = true
		_icon = RUIN_ICON
		var ruin_name: String = ruin.definition.display_name.to_lower()
		if ruin.definition.searches > 1:
			return SEARCHES_HINT % [ruin_name, ruin.searches + 1, ruin.definition.searches]
		return SEARCH_HINT % ruin_name
	var prop: PropData.Prop = simulation.gathering.get_target_prop()
	if prop != null and (not simulation.is_gathering or simulation.gathering.lacks_parts()):
		_is_hint = true
		_icon = null
		var prop_name: String = prop.definition.display_name.to_lower()
		if simulation.gathering.lacks_parts():
			return NO_PARTS_HINT % [prop_name, Diagnostics.describe_items(prop.definition.repair_cost)]
		return (FIX_HINT if prop.definition.can_be_repaired() else DISMANTLE_HINT) % prop_name
	return ""


## What is going on, or else what comes within a day, in minutes and seconds at
## normal speed.
func _show_weather(simulation: Simulation) -> void:
	var weather: Weather = simulation.weather
	var event: Weather.Event = weather.current
	if event != null:
		_weather_name.text = event.definition.display_name
		_weather_time.text = "%s left" % _format_time(weather.get_seconds_left(simulation.get_region()))
	else:
		event = weather.get_forecast(simulation.clock.ticks)
		if event != null:
			_weather_name.text = event.definition.display_name
			_weather_time.text = "in %s" % _format_time(
				float(event.start - simulation.clock.ticks) / Simulation.TICKS_PER_SECOND
			)
	_weather.visible = event != null


func _show_medkits(simulation: Simulation) -> void:
	var count: int = 0
	for item_id: StringName in simulation.player_inventory.get_item_ids():
		if ItemCatalog.find(item_id).restores_health():
			count += simulation.player_inventory.get_count(item_id)
	var tooltip: String = HEALTH_TOOLTIP % count
	var row: Control = _bars[Survival.Need.HEALTH].get_parent()
	if row.tooltip_text != tooltip:
		row.tooltip_text = tooltip


static func _format_time(seconds: float) -> String:
	var whole: int = maxi(ceili(seconds), 0)
	return "%d:%02d" % [whole / 60, whole % 60]


func _on_weather_warned(event: Weather.Event, is_soon: bool) -> void:
	var definition: WeatherDefinition = event.definition
	var settings: WeatherSettings = runner.simulation.weather.settings
	var minutes: int = roundi((settings.notice_seconds if is_soon else settings.forecast_seconds) / 60.0)
	var unit: String = "minute" if minutes == 1 else "minutes"
	_show_notice(WEATHER_NOTICE % [definition.display_name, minutes, unit, definition.tip], definition.icon)


func _on_attack_warned(attack: Combat.Attack, is_soon: bool) -> void:
	var settings: CombatSettings = runner.simulation.combat.settings
	var time: String = "%d day" % roundi(settings.forecast_days)
	if is_soon:
		time = "%d minute" % roundi(settings.notice_seconds / 60.0)
	_show_notice(ATTACK_NOTICE % [attack.side, time], THREAT_ICON)


func _show_notice(text: String, icon: Texture2D) -> void:
	_notice = text
	_notice_icon = icon
	_notice_timer.start(NOTICE_SECONDS)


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
	var bar := ColorBar.new()
	bar.max_value = 100.0
	bar.custom_minimum_size.x = BAR_WIDTH
	bar.color = COLORS[need]
	row.add_child(bar)
	_grid.add_child(row)
	_bars[need] = bar
	if need == Survival.Need.HEALTH:
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.gui_input.connect(_on_health_input)


func _on_health_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_use_medkit()


func _on_player_died(lost: Dictionary[StringName, int], is_at_shelter: bool) -> void:
	var parts: Array[String] = []
	for item_id: StringName in lost:
		parts.append("%d %s" % [lost[item_id], ItemCatalog.find(item_id).display_name.to_lower()])
	var place: String = "at your shelter" if is_at_shelter else "where you started"
	_lost.text = "You woke up %s.\nLost: %s" % [place, ", ".join(parts) if not parts.is_empty() else "nothing"]


func _show_death() -> void:
	_death.show()
	_death_timer.start(DEATH_SECONDS)
