class_name MachineSounds
extends Node2D
## Loops the sounds of the working machines nearest to where the camera looks.


## One of the few sounds that can play at once.
class Voice:
	var player := AudioStreamPlayer2D.new()
	## ID of the machine it belongs to, or 0 if it is free.
	var machine_id: int = 0
	## From 0 to 1. It is on its way out if it isn't wanted.
	var strength: float = 0.0
	var is_wanted: bool = false


@export var runner: SimulationRunner
@export var player: Player

var settings: AudioSettings = load("res://data/audio.tres")

var _voices: Array[Voice] = []
var _until_refresh: float = 0.0


func _ready() -> void:
	for index: int in settings.max_loops:
		var voice := Voice.new()
		voice.player.bus = &"Effects"
		voice.player.max_distance = settings.loop_distance * Grid.TILE_SIZE.x
		voice.player.attenuation = settings.loop_attenuation
		add_child(voice.player)
		_voices.append(voice)


func _process(delta: float) -> void:
	_until_refresh -= delta
	if _until_refresh <= 0.0:
		_until_refresh = settings.loop_refresh_seconds
		_choose_machines()
	for voice: Voice in _voices:
		if voice.machine_id != 0:
			voice.strength = move_toward(voice.strength, float(voice.is_wanted), delta / settings.loop_fade_seconds)
			voice.player.volume_db = settings.loop_volume_db + linear_to_db(maxf(voice.strength, 0.0001))
			if voice.strength == 0.0 and not voice.is_wanted:
				voice.player.stop()
				voice.machine_id = 0


## A machine that is no longer among the nearest fades out before another one
## takes its voice, so there are never more than allowed.
func _choose_machines() -> void:
	var wanted: Array[MachineState] = _get_nearest_working()
	for voice: Voice in _voices:
		voice.is_wanted = false
		for machine: MachineState in wanted:
			if machine.building.id == voice.machine_id and machine.definition.loop_sound == voice.player.stream:
				voice.is_wanted = true
				wanted.erase(machine)
				break
	for voice: Voice in _voices:
		if voice.machine_id == 0 and not wanted.is_empty():
			_start(voice, wanted.pop_front())


func _get_nearest_working() -> Array[MachineState]:
	var center: Vector2 = player.get_camera_point()
	var distances: Dictionary[MachineState, float] = {}
	for machine: MachineState in runner.simulation.machines.values():
		if machine.definition.loop_sound != null and machine.status == MachineState.Status.WORKING:
			var distance: float = center.distance_to(Grid.get_footprint_center(machine.building.get_footprint()))
			if distance < settings.loop_distance * Grid.TILE_SIZE.x:
				distances[machine] = distance
	var nearest: Array[MachineState] = distances.keys()
	nearest.sort_custom(func(a: MachineState, b: MachineState) -> bool:
		if distances[a] == distances[b]:
			return a.building.id < b.building.id
		return distances[a] < distances[b])
	return nearest.slice(0, settings.max_loops)


## Each starts somewhere else in the loop, so that equal machines don't sound
## like a single loud one.
func _start(voice: Voice, machine: MachineState) -> void:
	voice.machine_id = machine.building.id
	voice.is_wanted = true
	voice.strength = 0.0
	voice.player.position = Grid.get_footprint_center(machine.building.get_footprint())
	voice.player.stream = machine.definition.loop_sound
	voice.player.pitch_scale = 1.0 + randf_range(-1.0, 1.0) * settings.loop_pitch_variation
	voice.player.volume_db = -80.0
	voice.player.play(randf() * machine.definition.loop_sound.get_length())
