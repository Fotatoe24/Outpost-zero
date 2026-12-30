class_name StoryLine
extends Label
## Small lines of the story above the other messages, one after another: what the
## radio says, that a note was found, and news about workers. Waits while something more important is
## there.

## Longer ones continue on the next line, as in MessagePanel.
const MOST_WIDTH := MessagePanel.MOST_TEXT_WIDTH
## Room for a word, so that longer ones are broken into about equal parts.
const BREAK_WIDTH := 30.0
## How often a line flickers, and how much of it at most.
const FLICKER_SECONDS := 0.08
const FLICKER := 0.6


class Line:
	var text: String
	var seconds: float
	## Of the radio, from 0 to 1. Nothing else has any.
	var static_share: float = 0.0


var _runner: SimulationRunner
var _build_bar: BuildBar
## Still to be shown, the first one now.
var _lines: Array[Line] = []
## Seconds the first one is still shown.
var _left: float = 0.0
var _until_flicker: float = 0.0
var _static := RadioStatic.new()


## Only for players who want the story.
func _add_story(line_text: String, seconds: float, static_share: float = 0.0) -> void:
	if GameSettings.has_story():
		add(line_text, seconds, static_share)


func setup(runner: SimulationRunner, build_bar: BuildBar) -> void:
	_runner = runner
	_build_bar = build_bar
	var story: Story = runner.simulation.story
	story.note_found.connect(func(_note: StoryText) -> void: _add_story(story.settings.note_message, story.settings.note_seconds))
	story.line_spoken.connect(func(line: String, clarity: float) -> void:
		_add_story(line, story.settings.radio_seconds, lerpf(1.0, story.settings.least_static, clarity)))
	add_child(_static)
	hide()


func _process(delta: float) -> void:
	if _lines.is_empty():
		return
	if _must_wait():
		# It starts over afterwards.
		_stop()
	elif not visible:
		_start()
	else:
		_left -= delta
		if _left <= 0.0:
			_lines.pop_front()
			_stop()
		else:
			_flicker(delta)


## Shown after the others, with or without the story.
func add(line_text: String, seconds: float, static_share: float = 0.0) -> void:
	var line := Line.new()
	line.text = line_text
	line.seconds = seconds
	line.static_share = static_share
	_lines.append(line)


func _start() -> void:
	text = _lines[0].text
	_left = _lines[0].seconds
	var width: float = get_theme_font("font").get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")
	).x
	if width >= MOST_WIDTH:
		width = width / ceilf(width / MOST_WIDTH) + BREAK_WIDTH
	custom_minimum_size.x = minf(ceilf(width) + 1.0, MOST_WIDTH)
	modulate.a = 1.0
	show()
	if _lines[0].static_share > 0.0:
		_static.start(_runner.simulation.story.settings.static_volume_db, _lines[0].static_share)


func _stop() -> void:
	if visible:
		hide()
		_static.fade_out()


## The more static, the more.
func _flicker(delta: float) -> void:
	_until_flicker -= delta
	if _until_flicker <= 0.0:
		_until_flicker = FLICKER_SECONDS
		modulate.a = 1.0 - randf() * FLICKER * _lines[0].static_share


## Warnings about health come first, and nobody could read it behind a screen.
func _must_wait() -> bool:
	return _build_bar.is_warning_urgent() or _build_bar.is_screen_open() or _runner.simulation.is_travelling()
