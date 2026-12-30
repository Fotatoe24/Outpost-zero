class_name SmokeView
extends Node2D
## Smoke from the chimneys of working machines, and after the ending from those of
## the old factories at night. Only displays the simulation.

const COLOR := Color("9b9da2")
const ALPHA := 0.7
## How long a puff lasts, and the time between two from one chimney.
const SECONDS := 2.4
const INTERVAL := 0.6
## How far a puff goes, and its side at the start and the end, in pixels.
const RISE := Vector2(12.0, -34.0)
const START_SIDE := 4.0
const END_SIDE := 10.0
## Buildings this far outside the screen still show their smoke, in pixels.
const MARGIN := 128.0

@export var runner: SimulationRunner
@export var world_manager: WorldManager

## A white dot. Rectangles without a texture are all drawn one by one.
var _dot: ImageTexture
var _time: float = 0.0
## Machines with a chimney.
var _machines: Array[MachineState] = []
var _is_outdated: bool = true
## Machine ID -> when each puff that can still be seen came out, oldest first.
var _puffs: Dictionary[int, PackedFloat64Array] = {}


func _ready() -> void:
	var image: Image = Image.create(1, 1, false, Image.FORMAT_RGB8)
	image.fill(Color.WHITE)
	_dot = ImageTexture.create_from_image(image)
	var buildings: BuildingData = runner.simulation.buildings
	buildings.building_added.connect(_on_building_changed)
	buildings.building_upgraded.connect(_on_building_changed)
	buildings.building_removed.connect(_on_building_changed)
	buildings.building_removed.connect(func(building: PlacedBuilding) -> void: _puffs.erase(building.id))


func _process(delta: float) -> void:
	_time += delta
	if _is_outdated:
		_is_outdated = false
		_machines.clear()
		for machine: MachineState in runner.simulation.machines.values():
			if not machine.building.get_smoke_points().is_empty():
				_machines.append(machine)
	for machine: MachineState in _machines:
		_update(machine)
	queue_redraw()


func get_puff_count(id: int) -> int:
	return _puffs[id].size() if _puffs.has(id) else 0


## The ruins the player has found that work again at night.
static func get_awake_ruins(simulation: Simulation) -> Array[RuinData.Ruin]:
	if not simulation.story.is_over or simulation.clock.get_darkness() == 0.0:
		return []
	return simulation.ruins.get_all().filter(func(ruin: RuinData.Ruin) -> bool:
		return ruin.definition.glow_radius > 0.0 and simulation.exploration.is_any_explored(ruin.get_footprint()))


func _on_building_changed(_building: PlacedBuilding) -> void:
	_is_outdated = true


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
	var area: Rect2 = Grid.get_visible_area(self, MARGIN)
	for id: int in _puffs:
		var building: PlacedBuilding = runner.simulation.buildings.get_by_id(id)
		if not world_manager.is_chunk_loaded(Grid.tile_to_chunk(building.tile)):
			continue
		var corner: Vector2 = Building.get_sprite_corner(building)
		if not area.has_point(corner):
			continue
		for point: Vector2 in building.get_smoke_points():
			for born: float in _puffs[id]:
				_draw_puff(corner + point, clampf((_time - born) / SECONDS, 0.0, 1.0), ALPHA)
	var darkness: float = runner.simulation.clock.get_darkness()
	for ruin: RuinData.Ruin in get_awake_ruins(runner.simulation):
		var center: Vector2 = Grid.get_footprint_center(ruin.get_footprint())
		if not area.has_point(center):
			continue
		var image: Vector2 = ruin.definition.sprite.get_size()
		var corner: Vector2 = center + Grid.get_footprint_outline(ruin.definition.footprint)[2] - Vector2(image.x / 2.0, image.y)
		for point: Vector2 in ruin.definition.smoke_points:
			# Always as many, because they never stop.
			var age: float = fmod(_time, INTERVAL)
			while age < SECONDS:
				_draw_puff(corner + point, age / SECONDS, ALPHA * darkness)
				age += INTERVAL


## `share` is how much of its time has passed.
func _draw_puff(start: Vector2, share: float, alpha: float) -> void:
	var side: float = roundf(lerpf(START_SIDE, END_SIDE, share))
	var middle: Vector2 = start + Vector2(RISE.x * share * share, RISE.y * share)
	var square := Rect2((middle - Vector2.ONE * side / 2.0).round(), Vector2.ONE * side)
	draw_texture_rect(_dot, square, false, Color(COLOR, alpha * (1.0 - share)))
