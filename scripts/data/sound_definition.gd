class_name SoundDefinition
extends Resource
## A sound played when something happens. Instances live in data/sounds, named
## after what they are for.

@export var id: StringName
@export var stream: AudioStream
@export var volume_db: float = 0.0
## Each time it plays a little higher or lower, by up to this share.
@export var pitch_variation: float = 0.0
## Seconds before it can be heard again.
@export var min_gap: float = 0.0
## How many can overlap.
@export var max_polyphony: int = 4
