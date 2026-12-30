class_name SmokeView
extends Node2D
## Smoke from the chimneys of working machines. Only displays the simulation.

const COLOR := Color("9b9da2")
const ALPHA := 0.7
## How long a puff lasts, and the time between two from one chimney.
const SECONDS := 2.4
const INTERVAL := 0.6
## How far a puff goes, and its side at the start and the end, in pixels.
const RISE := Vector2(12.0, -34.0)
const START_SIDE := 4.0
const END_SIDE := 10.0

@export var runner: SimulationRunner
@export var world_manager: WorldManager

var _time: float = 0.0
## Machine ID -> when each puff that can still be seen came out, oldest first.
var _puffs: Dictionary[int, PackedFloat64Array] = {}


func _ready() -> void:
	runner.simulation.buildings.building_removed.connect(func(building: PlacedBuilding) -> void: _puffs.erase(building.id))


func _process(delta: float) -> void:
	_time += delta
	for machine: MachineState in runner.simulation.machines.values():
		if not machine.building.get_smoke_points().is_empty():
			_update(machine)
	queue_redraw()


func get_puff_count(id: int) -> int:
	return _puffs[id].size() if _puffs.has(id) else 0


func _update(machine: MachineState) -> void:
	var id: int = machine.building.id
	var is_working: bool = machine.status == MachineState.Status.WORKING
	if not is_working and not _puffs.has(id):
		return
	var puffs: PackedFloat64Array = _puffs.get(id, PackedFloat64Array())
	if not puffs.is_empty() and _time - puffs[0] >= SECONDS:
		puffs.remove_at(0)
	if is_working and (puffs.is_empty() or _time - puffs[-1] >= INTERVAL):
		puffs.append(_time)
	if puffs.is_empty():
		_puffs.erase(id)
	else:
		_puffs[id] = puffs


func _draw() -> void:
	for id: int in _puffs:
		var building: PlacedBuilding = runner.simulation.buildings.get_by_id(id)
		if not world_manager.is_chunk_loaded(Grid.tile_to_chunk(building.tile)):
			continue
		var corner: Vector2 = Building.get_sprite_corner(building)
		for point: Vector2 in building.get_smoke_points():
			for born: float in _puffs[id]:
				var share: float = clampf((_time - born) / SECONDS, 0.0, 1.0)
				var side: float = roundf(lerpf(START_SIDE, END_SIDE, share))
				var middle: Vector2 = corner + point + Vector2(RISE.x * share * share, RISE.y * share)
				draw_rect(
					Rect2((middle - Vector2.ONE * side / 2.0).round(), Vector2.ONE * side), Color(COLOR, ALPHA * (1.0 - share))
				)
