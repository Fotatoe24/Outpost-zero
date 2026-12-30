class_name Horn
extends AudioStreamPlayer
## The horn of the vehicle the player drives. The sound is made here instead of
## recorded.

const MIX_RATE := 22050
const SECONDS := 0.45
const FADE_SECONDS := 0.03
const TONES: Array[float] = [392.0, 494.0]
const VOLUME_DB := -10.0

@export var player: Player

## How often it was used.
var count: int = 0


func _ready() -> void:
	bus = &"Effects"
	volume_db = VOLUME_DB
	stream = _create_sound()
	player.honked.connect(func() -> void:
		count += 1
		play()
	)


## Two tones with soft edges.
static func _create_sound() -> AudioStreamWAV:
	var length := int(MIX_RATE * SECONDS)
	var data := PackedByteArray()
	data.resize(length * 2)
	for index: int in length:
		var time: float = float(index) / MIX_RATE
		var level: float = 0.0
		for tone: float in TONES:
			for overtone: int in [1, 2, 3]:
				level += sin(TAU * tone * overtone * time) / overtone
		var fade: float = clampf(minf(time, SECONDS - time) / FADE_SECONDS, 0.0, 1.0)
		data.encode_s16(index * 2, int(clampf(level / 3.7, -1.0, 1.0) * fade * 32000.0))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = MIX_RATE
	sound.data = data
	return sound
