class_name GameSettings
extends RefCounted
## What the player set in the settings, kept in a file of its own.

const VOLUMES := "volumes"
const DISPLAY := "display"
const GAME := "game"
## Audio buses with a volume, in the order shown.
const BUS_NAMES: Dictionary[StringName, String] = {
	&"Master": "Master volume", &"Effects": "Effects volume", &"Ambient": "Ambient volume"
}

## Tests use another one.
static var path: String = "user://settings.cfg"

static var _file := ConfigFile.new()


## Reads the file, if there is one, and applies everything.
static func load_and_apply() -> void:
	_file = ConfigFile.new()
	_file.load(path)
	for bus: StringName in BUS_NAMES:
		_apply_volume(bus)
	_apply_fullscreen()


## From 0 to 1.
static func get_volume(bus: StringName) -> float:
	var usual: float = (load("res://data/audio.tres") as AudioSettings).default_volumes[bus]
	var volume: Variant = _file.get_value(VOLUMES, bus, usual)
	return clampf(volume, 0.0, 1.0) if volume is float else usual


static func set_volume(bus: StringName, volume: float) -> void:
	_file.set_value(VOLUMES, bus, volume)
	_file.save(path)
	_apply_volume(bus)


static func is_fullscreen() -> bool:
	var is_full: Variant = _file.get_value(DISPLAY, "fullscreen", false)
	return is_full if is_full is bool else false


static func set_fullscreen(is_full: bool) -> void:
	_file.set_value(DISPLAY, "fullscreen", is_full)
	_file.save(path)
	_apply_fullscreen()


static func has_screen_shake() -> bool:
	var is_on: Variant = _file.get_value(DISPLAY, "screen_shake", true)
	return is_on if is_on is bool else true


static func set_screen_shake(is_on: bool) -> void:
	_file.set_value(DISPLAY, "screen_shake", is_on)
	_file.save(path)


## Whether logs, notes and the radio are shown. The ending always is.
static func has_story() -> bool:
	var is_on: Variant = _file.get_value(GAME, "story", true)
	return is_on if is_on is bool else true


static func set_story(is_on: bool) -> void:
	_file.set_value(GAME, "story", is_on)
	_file.save(path)


static func _apply_volume(bus: StringName) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(get_volume(bus), 0.0001)))
	AudioServer.set_bus_mute(index, get_volume(bus) == 0.0)


## Leaves other window modes, such as maximized, alone.
static func _apply_fullscreen() -> void:
	var is_full: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if is_fullscreen() != is_full:
		var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
		if is_fullscreen():
			mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(mode)
