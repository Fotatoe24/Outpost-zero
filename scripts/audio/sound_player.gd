class_name SoundPlayer
extends AudioStreamPlayer
## Plays one SoundDefinition, however often it is triggered.

var definition: SoundDefinition

## When it was last played, in milliseconds.
var _last_played: int = -1_000_000


func _init(p_definition: SoundDefinition) -> void:
	definition = p_definition
	name = String(definition.id)
	bus = &"Effects"
	volume_db = definition.volume_db
	max_polyphony = definition.max_polyphony
	stream = definition.stream
	if definition.pitch_variation > 0.0:
		var varied := AudioStreamRandomizer.new()
		varied.add_stream(-1, definition.stream)
		varied.random_pitch = 1.0 + definition.pitch_variation
		stream = varied


## Does nothing if it was played a moment ago.
func trigger() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_played >= definition.min_gap * 1000.0:
		_last_played = now
		play()
