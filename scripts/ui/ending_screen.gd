class_name EndingScreen
extends CanvasLayer
## What the player sees once the Beacon has finished, also without the rest of
## the story. The game is paused until the player goes on. Any key skips to the
## results. In debug builds, F4 plays it.

## Keys pressed for something else at the start don't skip it.
const GRACE_SECONDS := 1.0
## Between two lights at first.
const LIGHT_SECONDS := 2.0
const TEXT_FADE_SECONDS := 0.5

@export var runner: SimulationRunner
@export var pause_menu: PauseMenu

## Seconds since it began.
var _time: float = 0.0
var _players: Array[AudioStreamPlayer] = []

@onready var _settings: StorySettings = runner.simulation.story.settings
@onready var _view: EndingView = %View
@onready var _black: ColorRect = %Black
@onready var _text: Label = %Text
@onready var _results: Control = %Results
@onready var _rows: GridContainer = %Rows


func _ready() -> void:
	(%KeepPlaying as Button).pressed.connect(_close)
	(%MainMenu as Button).pressed.connect(_leave)
	runner.simulation.help_called.connect(play)
	_view.most_lights = _get_outpost_count()
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("test_ending") and runner.allows_testing and not visible and not get_tree().paused:
		play()
		get_viewport().set_input_as_handled()


## Before everything else, so that nothing behind it gets any key.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var is_press: bool = event.is_pressed() and not event.is_echo()
	if not is_over():
		if is_press and _time >= GRACE_SECONDS and (event is InputEventKey or event is InputEventMouseButton):
			_time = _settings.results_at
			_refresh()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		if event.is_action_pressed("pause_menu"):
			_close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if visible and not is_over():
		_time += delta
		_refresh()


func play() -> void:
	runner.simulation.story.end()
	_time = 0.0
	get_tree().paused = true
	_refresh()
	show()


## Whether the results are shown.
func is_over() -> bool:
	return _time >= _settings.results_at


func _close() -> void:
	hide()
	get_tree().paused = false


func _leave() -> void:
	hide()
	pause_menu.leave()


func _refresh() -> void:
	_view.modulate.a = clampf(_time / _settings.night_seconds, 0.0, 1.0)
	_view.lights = _get_lights()
	_black.visible = _time >= _settings.black_at
	_show_text()
	_play_machines(_time >= _settings.machines_at and _time < _settings.black_at)
	if is_over() and not _results.visible:
		_fill_results()
	_results.visible = is_over()


func _show_text() -> void:
	var names_end: float = _get_race_start() + _settings.race_seconds
	_text.modulate.a = 0.0
	if _time >= _settings.outposts_at and _time < _settings.resume_at - TEXT_FADE_SECONDS:
		_text.text = _settings.outpost_online % _get_outpost()
		_text.modulate.a = 1.0 if _time < names_end else _get_alpha(_settings.outposts_at, _settings.resume_at - TEXT_FADE_SECONDS)
		return
	for part: Array in [
		[_settings.answered, _settings.answered_at, _settings.lights_at],
		[_settings.resume, _settings.resume_at, _settings.black_at],
		[_settings.thanks, _settings.thanks_at, _settings.results_at],
	]:
		if _time >= part[1] and _time < part[2]:
			_text.text = part[0]
			_text.modulate.a = _get_alpha(part[1], part[2])


## Of a text shown between these times.
func _get_alpha(from: float, to: float) -> float:
	return clampf(minf(_time - from, to - _time) / TEXT_FADE_SECONDS, 0.0, 1.0)


## The number of the outpost that is named now.
func _get_outpost() -> int:
	var named: int = _settings.first_outpost + int((_time - _settings.outposts_at) / _settings.outpost_seconds)
	var last_named: int = _settings.first_outpost + _settings.outposts_named - 1
	if _time < _get_race_start():
		return mini(named, last_named)
	# Faster and faster.
	var share: float = clampf((_time - _get_race_start()) / _settings.race_seconds, 0.0, 1.0)
	return roundi(lerpf(last_named, _settings.last_outpost, share * share))


func _get_race_start() -> float:
	return _settings.outposts_at + _settings.outposts_named * _settings.outpost_seconds


func _get_outpost_count() -> int:
	return _settings.last_outpost - _settings.first_outpost + 1


## One, then another, then many, and in the end one for every outpost.
func _get_lights() -> int:
	if _time < _settings.lights_at:
		return 0
	if _time < _settings.lights_at + LIGHT_SECONDS:
		return 1
	var share: float = inverse_lerp(_settings.lights_at + LIGHT_SECONDS, _settings.outposts_at, _time)
	var many: int = roundi(lerpf(2.0, _settings.lights_before_names, clampf(share, 0.0, 1.0) ** 2))
	return many if _time < _settings.outposts_at else maxi(many, _get_outpost() - _settings.first_outpost + 1)


## Every machine that can be heard in the game, all at once.
func _play_machines(is_on: bool) -> void:
	if not is_on:
		for player: AudioStreamPlayer in _players:
			player.queue_free()
		_players.clear()
	elif _players.is_empty():
		var sounds: Dictionary[AudioStream, bool] = {}
		for definition: BuildingDefinition in BuildingCatalog.get_all():
			if definition.loop_sound != null:
				sounds[definition.loop_sound] = true
		for sound: AudioStream in sounds:
			var player := AudioStreamPlayer.new()
			player.stream = sound
			player.bus = &"Effects"
			add_child(player)
			player.play()
			_players.append(player)


func _fill_results() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var simulation: Simulation = runner.simulation
	var minutes: int = int(simulation.playtime) / 60
	_add_row("Days survived", str(simulation.clock.get_day()))
	_add_row("Playtime", "%d h %d min" % [minutes / 60, minutes % 60])
	_add_row("Items made", str(simulation.progress.get_total_made()))
	_add_row("Deaths", str(simulation.progress.get_count(ObjectiveProgress.DIED)))
	_add_row("Logs found", simulation.story.describe_logs())
	_add_row("Notes found", simulation.story.describe_notes())


func _add_row(title: String, value: String) -> void:
	var name_label := Label.new()
	name_label.text = title
	name_label.theme_type_variation = &"DimLabel"
	_rows.add_child(name_label)
	var value_label := Label.new()
	value_label.text = value
	value_label.theme_type_variation = &"StrongLabel"
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_child(value_label)
