class_name SupplyIconView
extends Node2D
## Shows what the player eats and drinks from a shelter, as small icons that rise
## above the player and fade out.

const SECONDS := 2.0
const ICON_SIZE := Vector2(16.0, 16.0)
## Above the player's feet.
const START_HEIGHT := 66.0
const RISE := 20.0


class Icon:
	var texture: Texture2D
	var age: float = 0.0


@export var runner: SimulationRunner
@export var player: Player

var _icons: Array[Icon] = []


func _ready() -> void:
	runner.simulation.supply_used.connect(_on_supply_used)


func _process(delta: float) -> void:
	if _icons.is_empty():
		return
	for icon: Icon in _icons:
		icon.age += delta
	_icons = _icons.filter(func(icon: Icon) -> bool: return icon.age < SECONDS)
	queue_redraw()


## Side by side if there are several at once.
func _draw() -> void:
	var left: float = player.global_position.x - ICON_SIZE.x * _icons.size() / 2.0
	for index: int in _icons.size():
		var share: float = _icons[index].age / SECONDS
		var corner := Vector2(left + ICON_SIZE.x * index, player.global_position.y - START_HEIGHT - RISE * share)
		draw_texture_rect(_icons[index].texture, Rect2(corner, ICON_SIZE), false, Color(1.0, 1.0, 1.0, 1.0 - share * share))


func _on_supply_used(item: ItemDefinition) -> void:
	var icon := Icon.new()
	icon.texture = item.icon
	_icons.append(icon)
