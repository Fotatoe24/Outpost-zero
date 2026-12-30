class_name EnemyView
extends Sprite2D
## One enemy. Only looks at the simulation.

const FRAME_SIDE := 64.0
const ROWS := 2
const HIT_COLOR := Color(3.0, 1.6, 1.4)
const HIT_SECONDS := 0.12
## Those on the same tile stand beside each other, up to this many pixels apart.
const SPREAD := Vector2(12.0, 6.0)

var _enemy: Enemy
var _aside: Vector2
var _time: float = 0.0
var _hits: int = 0
var _hit_time: float = 0.0


func setup(enemy: Enemy) -> void:
	_enemy = enemy
	_hits = enemy.hits
	texture = enemy.definition.sheet
	hframes = enemy.definition.frame_count
	vframes = ROWS
	centered = false
	offset = Vector2(-FRAME_SIDE / 2.0, -FRAME_SIDE)
	var number: int = Grid.hash_tile(enemy.home)
	_aside = Vector2((number % 21) / 10.0 - 1.0, (number / 21 % 21) / 10.0 - 1.0) * SPREAD
	_time = number % 100 / 100.0


## Call once per frame.
func animate(simulation: Simulation, tick_fraction: float, delta: float) -> void:
	visible = simulation.exploration.is_explored(_enemy.get_tile())
	if not visible:
		return
	_time += delta
	position = Grid.grid_to_screen(_enemy.last_position.lerp(_enemy.position, tick_fraction)) + _aside
	var is_moving: bool = _enemy.is_moving()
	var direction: Vector2 = _enemy.position - _enemy.last_position if is_moving else _enemy.facing
	var on_screen: Vector2 = Grid.grid_to_screen(direction) - Grid.grid_to_screen(Vector2.ZERO)
	var row: int = frame_coords.y
	if not direction.is_zero_approx():
		row = 1 if on_screen.y < -0.01 else 0
		flip_h = on_screen.x < -0.01
	# Legs also move while biting, and rotors always.
	var moves: bool = is_moving or _enemy.definition.flies() or _enemy.wait_ticks > 0
	var column: int = int(_time * _enemy.definition.frames_per_second) % hframes if moves else 0
	frame_coords = Vector2i(column, row)
	if _enemy.hits != _hits:
		_hits = _enemy.hits
		_hit_time = HIT_SECONDS
	_hit_time = maxf(_hit_time - delta, 0.0)
	modulate = HIT_COLOR if _hit_time > 0.0 else Color.WHITE
