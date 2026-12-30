class_name StoryLine
extends Label
## Small lines of the story above the other messages, one after another. Waits
## while something more important is there.

## Longer ones continue on the next line, as in MessagePanel.
const MOST_WIDTH := MessagePanel.MOST_TEXT_WIDTH


class Line:
	var text: String
	var seconds: float


var _runner: SimulationRunner
var _build_bar: BuildBar
## Still to be shown, the first one now.
var _lines: Array[Line] = []
## Seconds the first one is still shown.
var _left: float = 0.0


func setup(runner: SimulationRunner, build_bar: BuildBar) -> void:
	_runner = runner
	_build_bar = build_bar
	var story: Story = runner.simulation.story
	story.note_found.connect(func(_note: StoryText) -> void: _add(story.settings.note_message, story.settings.note_seconds))
	hide()


func _process(delta: float) -> void:
	if _lines.is_empty():
		return
	if _must_wait():
		# It starts over afterwards.
		hide()
	elif not visible:
		_start()
	else:
		_left -= delta
		if _left <= 0.0:
			_lines.pop_front()
			hide()


func _add(line_text: String, seconds: float) -> void:
	if not GameSettings.has_story():
		return
	var line := Line.new()
	line.text = line_text
	line.seconds = seconds
	_lines.append(line)


func _start() -> void:
	text = _lines[0].text
	_left = _lines[0].seconds
	var width: float = get_theme_font("font").get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")
	).x
	custom_minimum_size.x = minf(ceilf(width) + 1.0, MOST_WIDTH)
	show()


## Warnings about health come first, and nobody could read it behind a screen.
func _must_wait() -> bool:
	return _build_bar.is_warning_urgent() or _build_bar.is_screen_open() or _runner.simulation.is_travelling()
