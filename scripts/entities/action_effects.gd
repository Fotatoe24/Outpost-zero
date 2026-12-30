class_name ActionEffects
extends Node2D
## Shows what the player's actions do: splinters and sparks, shaking, dust, new
## buildings that pop up, and sleeping. Also tells the player's animator about building, eating and drinking.

## How far above the ground things are hit, in pixels.
const HIT_HEIGHT := 12.0
## How far above a shelter the sleep effect is, in pixels.
const SLEEP_HEIGHT := 4.0
## Placing buildings of this many tiles or more shakes the screen.
const HEAVY_TILES := 4

@export var runner: SimulationRunner
@export var player: Player
@export var placer: BuildingPlacer
@export var survival_panel: SurvivalPanel
@export var world_manager: WorldManager
@export var gatherable_manager: GatherableManager
@export var ruin_manager: RuinManager
@export var prop_manager: PropManager

var _sleep := EffectSprite.new(AnimationCatalog.find(&"fx_sleep"))


func _ready() -> void:
	_sleep.hide()
	add_child(_sleep)
	player.animator.struck.connect(_on_struck)
	runner.simulation.defenses.player_hit.connect(_on_player_hit)
	runner.simulation.defenses.player_repairs.connect(_hammer)
	player.animator.hammered.connect(_show.bind(&"fx_spark"))
	placer.placed.connect(_on_placed)
	runner.simulation.buildings.building_upgraded.connect(_hammer)
	survival_panel.consumed.connect(_on_consumed)


func _process(_delta: float) -> void:
	var simulation: Simulation = runner.simulation
	var shelter: PlacedBuilding = simulation.get_near_shelter() if simulation.is_sleeping else null
	_sleep.visible = shelter != null
	if shelter != null:
		var front: Vector2 = Grid.get_footprint_outline(shelter.definition.footprint)[2]
		var top: float = front.y - shelter.get_sprites()[0].get_height()
		_sleep.position = Grid.get_footprint_center(shelter.get_footprint()) + Vector2(0.0, top - SLEEP_HEIGHT)


func _show(point: Vector2, id: StringName) -> void:
	var effect := EffectSprite.new(AnimationCatalog.find(id))
	effect.position = point
	add_child(effect)


func _on_struck(tile: Vector2i, effect: StringName) -> void:
	var ruin: RuinData.Ruin = runner.simulation.ruins.get_at(tile)
	var prop: PropData.Prop = runner.simulation.props.get_at(tile)
	if ruin != null:
		ruin_manager.shake(ruin)
		_show_nearest(ruin.get_footprint(), effect)
	elif prop != null:
		prop_manager.shake(prop)
		_show_nearest(prop.get_footprint(), effect)
	elif runner.simulation.gatherables.get_at(tile) != null:
		gatherable_manager.shake(tile)
		_show(Grid.tile_to_screen(tile) + Vector2(0.0, -HIT_HEIGHT), effect)
	else:
		world_manager.shake_deposit(tile)
		_show(Grid.tile_to_screen(tile), effect)


## On the part of something large that is nearest to the player.
func _show_nearest(footprint: Rect2i, effect: StringName) -> void:
	var area := Rect2(footprint).grow(-0.5)
	var nearest: Vector2 = Grid.screen_to_grid(player.global_position).clamp(area.position, area.end)
	_show(Grid.grid_to_screen(nearest) + Vector2(0.0, -HIT_HEIGHT), effect)


func _on_placed(building: PlacedBuilding) -> void:
	_show(Grid.get_footprint_center(building.get_footprint()), &"fx_dust")
	_hammer(building)
	placer.building_manager.pop(building)
	if building.get_footprint().get_area() >= HEAVY_TILES:
		player.shake_camera()


func _on_player_hit(enemy: Enemy) -> void:
	player.animator.play_once(&"hammer", Grid.grid_to_screen(enemy.position))


func _hammer(building: PlacedBuilding) -> void:
	player.animator.play_once(&"hammer", Grid.get_footprint_center(building.get_footprint()))


func _on_consumed(need: Survival.Need) -> void:
	player.animator.play_once(&"eat" if need == Survival.Need.FOOD else &"drink")
