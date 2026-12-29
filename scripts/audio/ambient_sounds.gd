class_name AmbientSounds
extends Node
## Blends from the sounds of the day to those of the night and back, together
## with the light.

const SILENT_DB := -80.0

@export var runner: SimulationRunner

var settings: AudioSettings = load("res://data/audio.tres")

var _day := AudioStreamPlayer.new()
var _night := AudioStreamPlayer.new()


func _ready() -> void:
	_day.stream = settings.ambient_day
	_night.stream = settings.ambient_night
	for player: AudioStreamPlayer in [_day, _night]:
		player.bus = &"Ambient"
		add_child(player)
	_process(0.0)
	_day.play()
	_night.play()


## The squares of both add up to 1, so the sum is always equally loud.
func _process(_delta: float) -> void:
	var angle: float = runner.simulation.clock.get_darkness() * PI / 2.0
	_day.volume_db = _get_volume(cos(angle))
	_night.volume_db = _get_volume(sin(angle))


func _get_volume(strength: float) -> float:
	return maxf(settings.ambient_volume_db + linear_to_db(maxf(strength, 0.0001)), SILENT_DB)
