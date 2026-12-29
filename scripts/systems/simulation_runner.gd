class_name SimulationRunner
extends Node
## Owns the simulation and ticks it at a steady rate. T toggles fast speed.

signal speed_changed(speed: int)

const NORMAL_SPEED := 1
const FAST_SPEED := 10

var simulation := Simulation.new(WorldData.new())
var speed: int = NORMAL_SPEED

## Fraction of a tick carried over between frames.
var _pending_ticks: float = 0.0


func _physics_process(delta: float) -> void:
	_pending_ticks += delta * speed * Simulation.TICKS_PER_SECOND
	while _pending_ticks >= 1.0:
		_pending_ticks -= 1.0
		simulation.tick()


## How far time is between the last tick and the next one, from 0 to 1.
func get_tick_fraction() -> float:
	return _pending_ticks


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_speed"):
		speed = NORMAL_SPEED if speed == FAST_SPEED else FAST_SPEED
		speed_changed.emit(speed)
