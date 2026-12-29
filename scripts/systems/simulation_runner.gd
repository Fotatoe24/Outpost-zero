class_name SimulationRunner
extends Node
## Owns the simulation and ticks it at a steady rate. In debug builds, T
## toggles fast speed and F2 toggles free building.

signal speed_changed(speed: int)
signal free_building_changed(is_free: bool)

const NORMAL_SPEED := 1
const FAST_SPEED := 10

var simulation := Simulation.new(WorldData.new())
var speed: int = NORMAL_SPEED
## Players of a released game must not have this.
var allows_testing: bool = OS.is_debug_build()

## Fraction of a tick carried over between frames.
var _pending_ticks: float = 0.0


func _physics_process(delta: float) -> void:
	simulation.playtime += delta
	_pending_ticks += delta * get_current_speed() * Simulation.TICKS_PER_SECOND
	while _pending_ticks >= 1.0:
		_pending_ticks -= 1.0
		simulation.tick()


## Sleeping passes time quickly, but not on top of the fast speed.
func get_current_speed() -> int:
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
