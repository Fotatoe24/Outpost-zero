class_name DetectorClicks
extends AudioStreamPlayer
## The detector the player carries clicks at random, faster the nearer something
## is that radiates. The click is made here instead of recorded.

const MIX_RATE := 22050
const CLICK_SECONDS := 0.012
const VOLUME_DB := -12.0

@export var runner: SimulationRunner

## How many there have been.
var count: int = 0

var _until_next: float = 0.0


func _ready() -> void:
	bus = &"Effects"
	volume_db = VOLUME_DB
	max_polyphony = 4
	stream = _create_click()


func _process(delta: float) -> void:
	var rate: float = get_rate()
	if rate == 0.0:
		_until_next = 0.0
		return
	_until_next -= delta * rate
	if _until_next <= 0.0:
		_until_next = -log(maxf(randf(), 0.001))
		count += 1
		play()


## Clicks per second.
func get_rate() -> float:
	var simulation: Simulation = runner.simulation
	if not simulation.has_detector() or simulation.is_travelling():
		return 0.0
	var settings: AilmentSettings = simulation.ailments.settings
	var strength: float = simulation.radiation.get_signal(simulation.player_position, settings.detector_range)
	if strength == 0.0:
		return 0.0
	return lerpf(settings.clicks_per_second.x, settings.clicks_per_second.y, strength * strength)


## Always the same.
static func _create_click() -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 1
	var length := int(MIX_RATE * CLICK_SECONDS)
	var data := PackedByteArray()
	data.resize(length * 2)
	for index: int in length:
		var share: float = float(index) / length
		data.encode_s16(index * 2, int(random.randf_range(-1.0, 1.0) * exp(-share * 7.0) * 32000.0))
	var click := AudioStreamWAV.new()
	click.format = AudioStreamWAV.FORMAT_16_BITS
	click.mix_rate = MIX_RATE
	click.data = data
	return click
