class_name AudioSettings
extends Resource
## How machines and surroundings sound. The instance is data/audio.tres.

@export_group("Machines")
## How many machines can be heard at once. The nearest ones are chosen.
@export var max_loops: int = 4
## Tiles from the middle of the screen at which machines fall silent.
@export var loop_distance: float = 14.0
## How quickly they get quieter on the way. 1 is steady.
@export var loop_attenuation: float = 1.5
@export var loop_volume_db: float = 0.0
## Seconds to fade in and out.
@export var loop_fade_seconds: float = 0.4
@export var loop_pitch_variation: float = 0.0
## Seconds between choosing the machines anew.
@export var loop_refresh_seconds: float = 0.2

@export_group("Ambient")
@export var ambient_day: AudioStream
@export var ambient_night: AudioStream
@export var ambient_volume_db: float = 0.0

@export_group("Settings")
## Volumes until the player changes them, from 0 to 1.
@export var default_volumes: Dictionary[StringName, float] = {}
