class_name SimulationRunner
extends Node
## Owns the simulation and ticks it at a steady rate. In debug builds, T
## toggles fast speed, F2 toggles free building and F3 finds the next log.

signal speed_changed(speed: int)
signal free_building_changed(is_free: bool)

const NORMAL_SPEED := 1
const FAST_SPEED := 10

var simulation := Simulation.new(WorldData.new())
var speed: int = NORMAL_SPEED
## Stops time, while the screen turns black before a trip.
var is_held: bool = false
## Players of a released game must not have this.
var allows_testing: bool = OS.is_debug_build()

## Fraction of a tick carried over between frames.
var _pending_ticks: float = 0.0


func _physics_process(delta: float) -> void:
	simulation.playtime += delta
	if is_held:
		return
	var is_travelling: bool = simulation.is_travelling()
	_pending_ticks += delta * get_current_speed() * Simulation.TICKS_PER_SECOND
	while _pending_ticks >= 1.0:
		_pending_ticks -= 1.0
		simulation.tick()
		# What is left was meant to pass at the speed of the trip.
		if is_travelling and not simulation.is_travelling():
			_pending_ticks = 0.0


## Sleeping and travelling pass time quickly, but not on top of the fast speed.
func get_current_speed() -> int:
	if simulation.is_travelling():
		return maxi(speed, simulation.player_settings.travel_speed)
	return maxi(speed, simulation.survival_settings.sleep_speed) if simulation.is_sleeping else speed


## How far time is between the last tick and the next one, from 0 to 1.
func get_tick_fraction() -> float:
	return _pending_ticks


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_speed") and allows_testing:
		speed = NORMAL_SPEED if speed == FAST_SPEED else FAST_SPEED
		speed_changed.emit(speed)
	elif event.is_action_pressed("toggle_free_building") and allows_testing:
		simulation.free_building = not simulation.free_building
		free_building_changed.emit(simulation.free_building)
	elif event.is_action_pressed("test_log") and allows_testing:
		if not simulation.story.find_next_log():
			simulation.story.find_last_log()
