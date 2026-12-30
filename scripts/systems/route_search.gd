class_name RouteSearch
extends RefCounted
## Looks for a way that is two tiles wide, a little in every tick, because ways can
## be long. It goes over the corners of tiles: at one, all four tiles around it are
## free.

enum State { SEARCHING, FOUND, FAILED }

const STRAIGHT := 10
const DIAGONAL := 14
## Corners looked at around the goal to find out whether it is walled in.
const ENCLOSED := 150

var _from: Vector2i
var _goal: Vector2i
var _most: int
## Says whether nothing can drive on a tile.
var _is_closed: Callable
## Vehicles to keep away from: position -> distance from its middle.
var _obstacles: Dictionary[Vector2, float]
## Tile -> what _is_closed said.
var _tiles: Dictionary[Vector2i, bool] = {}
## A*, with the open corners sorted by how long the way through them is at least.
var _open: Dictionary[int, Array] = {}
var _length: int
var _costs: Dictionary[Vector2i, int] = {}
var _came_from: Dictionary[Vector2i, Vector2i] = {}
var _done: Dictionary[Vector2i, bool] = {}


## Fails after looking at `most` corners.
func _init(from: Vector2i, goal: Vector2i, most: int, is_closed: Callable, obstacles: Dictionary[Vector2, float]) -> void:
	_from = from
	_goal = goal
	_most = most
	_is_closed = is_closed
	_obstacles = obstacles
	_length = _get_estimate(from)
	_costs[from] = 0
	if from == goal or (is_open(goal) and not _is_enclosed()):
		_open[_length] = [from]


## Whether a truck can be at a corner.
func is_open(corner: Vector2i) -> bool:
	for tile: Vector2i in [corner, corner + Vector2i.LEFT, corner + Vector2i.UP, corner - Vector2i.ONE]:
		if not _tiles.has(tile):
			_tiles[tile] = _is_closed.call(tile)
		if _tiles[tile]:
			return false
	for position: Vector2 in _obstacles:
		if position.distance_to(corner) < _obstacles[position]:
			return false
	return true


## Looks at up to `count` more corners.
func run(count: int) -> State:
	for index: int in count:
		if _open.is_empty() or _done.size() >= _most:
			return State.FAILED
		while not _open.has(_length):
			_length += 1
		var corner: Vector2i = _open[_length].pop_back()
		if _open[_length].is_empty():
			_open.erase(_length)
		if _done.has(corner):
			continue
		_done[corner] = true
		if corner == _goal:
			return State.FOUND
		for step: Vector2i in _get_steps(corner):
			var next: Vector2i = corner + step
			var cost: int = _costs[corner] + (STRAIGHT if step.x == 0 or step.y == 0 else DIAGONAL)
			if not _done.has(next) and cost < _costs.get(next, cost + 1):
				_costs[next] = cost
				_came_from[next] = corner
				var whole: int = cost + _get_estimate(next)
				if not _open.has(whole):
					_open[whole] = []
				_open[whole].append(next)
	return State.SEARCHING


## The corners from the start to the goal, once it is found. The start is the first.
func get_path() -> Array[Vector2i]:
	var path: Array[Vector2i] = [_goal]
	while path[-1] != _from:
		path.append(_came_from[path[-1]])
	path.reverse()
	return path


## Without cutting corners.
func _get_steps(corner: Vector2i) -> Array[Vector2i]:
	var steps: Array[Vector2i] = []
	for direction: Vector2i in Grid.DIRECTIONS:
		if is_open(corner + direction):
			steps.append(direction)
	for x: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		for y: Vector2i in [Vector2i.UP, Vector2i.DOWN]:
			if steps.has(x) and steps.has(y) and is_open(corner + x + y):
				steps.append(x + y)
	return steps


## Whether only a few corners can be reached from the goal, without the start.
## Otherwise all the land around the start would be searched.
func _is_enclosed() -> bool:
	var waiting: Array[Vector2i] = [_goal]
	var seen: Dictionary[Vector2i, bool] = {_goal: true}
	var index: int = 0
	while index < waiting.size():
		if index >= ENCLOSED:
			return false
		for direction: Vector2i in Grid.DIRECTIONS:
			var next: Vector2i = waiting[index] + direction
			if next == _from:
				return false
			if not seen.has(next) and is_open(next):
				seen[next] = true
				waiting.append(next)
		index += 1
	return true


func _get_estimate(corner: Vector2i) -> int:
	var way: Vector2i = (_goal - corner).abs()
	return STRAIGHT * absi(way.x - way.y) + DIAGONAL * mini(way.x, way.y)
