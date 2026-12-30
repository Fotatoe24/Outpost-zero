class_name RadioStatic
extends AudioStreamPlayer
## The soft noise of a radio, made here instead of recorded.

const MIX_RATE := 11025
const LOOP_SECONDS := 2.0
const FADE_SECONDS := 0.4
## How much of the last sample stays in the next one. More sounds duller.
const SMOOTHNESS := 0.7
## Crackles per second, which are this much louder than the rest.
const CRACKLES := 9.0
const CRACKLE_STRENGTH := 0.5
const SILENT_DB := -80.0

var _tween: Tween


func _init() -> void:
	bus = &"Effects"


## `share` is how loud it is, from 0 to 1.
func start(loudest_db: float, share: float) -> void:
	if stream == null:
		stream = _create_noise()
	volume_db = SILENT_DB
	play()
	_fade_to(loudest_db + linear_to_db(maxf(share, 0.0001)))


func fade_out() -> void:
	if playing:
		_fade_to(SILENT_DB)
		_tween.tween_callback(stop)


func _fade_to(volume: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, ^"volume_db", volume, FADE_SECONDS).set_ease(
		Tween.EASE_OUT if volume > SILENT_DB else Tween.EASE_IN
	).set_trans(Tween.TRANS_EXPO)


## Always the same.
static func _create_noise() -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 1
	var count := int(MIX_RATE * LOOP_SECONDS)
	var data := PackedByteArray()
	data.resize(count * 2)
	var sample: float = 0.0
	var crackle: float = 0.0
	for index: int in count:
		if random.randf() < CRACKLES / MIX_RATE:
			crackle = CRACKLE_STRENGTH
		crackle *= 0.99
		sample = lerpf(random.randf_range(-1.0, 1.0), sample, SMOOTHNESS)
		data.encode_s16(index * 2, int(clampf(sample * (0.5 + crackle), -1.0, 1.0) * 32767.0))
	var noise := AudioStreamWAV.new()
	noise.format = AudioStreamWAV.FORMAT_16_BITS
	noise.mix_rate = MIX_RATE
	noise.data = data
	noise.loop_mode = AudioStreamWAV.LOOP_FORWARD
	noise.loop_end = count
	return noise
