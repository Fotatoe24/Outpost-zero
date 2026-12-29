class_name Hud
extends Control
## The player's items, the simulation speed and whether building is free.

const ICON_SIZE := Vector2(32.0, 32.0)

@export var runner: SimulationRunner

var _counts: Dictionary[StringName, Label] = {}

@onready var _items: HBoxContainer = %Items
@onready var _speed: Label = %Speed
@onready var _free_building: Label = %FreeBuilding


func _ready() -> void:
	for item: ItemDefinition in ItemCatalog.get_all():
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = ICON_SIZE
		icon.tooltip_text = item.display_name
		_items.add_child(icon)
		var count := Label.new()
		count.custom_minimum_size.x = 44.0
		_items.add_child(count)
		_counts[item.id] = count
	runner.simulation.player_inventory.changed.connect(_update_items)
	runner.speed_changed.connect(_update_speed)
	runner.free_building_changed.connect(_free_building.set_visible)
	_update_items()
	_update_speed(runner.speed)


func _update_items() -> void:
	for item_id: StringName in _counts:
		_counts[item_id].text = str(runner.simulation.player_inventory.get_count(item_id))


func _update_speed(speed: int) -> void:
	_speed.text = "Speed: %dx" % speed
	_speed.visible = speed != SimulationRunner.NORMAL_SPEED
