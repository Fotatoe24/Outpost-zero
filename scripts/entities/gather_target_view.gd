class_name GatherTargetView
extends Node2D
## Outlines what the player can gather, with a progress bar above it.

const COLOR := Color("7be07b")
const BAR_BACK_COLOR := Color(0.0, 0.0, 0.0, 0.7)
## So that it stays in view above pylons, in pixels.
const HIGHEST_BAR := 90.0
const BAR_SIZE := Vector2(32.0, 5.0)

@export var runner: SimulationRunner

## Draws above everything else in the world.
var _bar := Node2D.new()
## Of what is outlined, in tiles.
var _size := Vector2i.ONE


func _ready() -> void:
	_bar.z_index = 1
	_bar.draw.connect(_draw_bar)
	add_child(_bar)


func _process(_delta: float) -> void:
	var gathering: Gathering = runner.simulation.gathering
	visible = gathering.target != Gathering.NO_TILE
	if visible:
		var footprint: Rect2i = gathering.get_target_footprint()
		position = Grid.get_footprint_center(footprint)
		if footprint.size != _size:
			_size = footprint.size
			queue_redraw()
		_bar.queue_redraw()


func _draw() -> void:
	var outline: PackedVector2Array = Grid.get_footprint_outline(_size)
	draw_colored_polygon(outline, Color(COLOR, 0.15))
	outline.append(outline[0])
	draw_polyline(outline, COLOR, 2.0)


func _draw_bar() -> void:
	if not runner.simulation.is_gathering:
		return
	var gathering: Gathering = runner.simulation.gathering
	var share: float = minf((gathering.progress + runner.get_tick_fraction()) / gathering.duration, 1.0)
	var top: float = -Grid.HALF_TILE.y
	var gatherable: GatherableData.Gatherable = runner.simulation.gatherables.get_at(gathering.target)
	var ruin: RuinData.Ruin = gathering.get_target_ruin()
	if ruin != null:
		top = Grid.TILE_SIZE.y - ruin.definition.sprite.get_height()
	elif gathering.get_target_prop() != null:
		var front: float = Grid.get_footprint_outline(_size)[2].y
		top = maxf(front - gathering.get_target_prop().get_height(), -HIGHEST_BAR)
	elif gatherable != null:
		top = Grid.HALF_TILE.y - gatherable.definition.sprites[gatherable.variant].get_height()
	var corner := Vector2(-BAR_SIZE.x / 2.0, top - BAR_SIZE.y)
	_bar.draw_rect(Rect2(corner - Vector2.ONE, BAR_SIZE + Vector2(2.0, 2.0)), BAR_BACK_COLOR)
	_bar.draw_rect(Rect2(corner, Vector2(BAR_SIZE.x * share, BAR_SIZE.y)), COLOR)
