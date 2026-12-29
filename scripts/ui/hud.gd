class_name Hud
extends Control
## The player's items, the objective, the simulation speed and whether building
## is free.

const ICON_SIZE := 34.0

@export var runner: SimulationRunner
@export var overview: FactoryOverview

var _icons: Dictionary[StringName, ItemIcon] = {}
var _counts: Dictionary[StringName, Label] = {}

@onready var _items: HBoxContainer = %Items
@onready var _items_panel: PanelContainer = %ItemsPanel
@onready var _speed: Label = %Speed
@onready var _free_building: Label = %FreeBuilding
@onready var _sleeping: Label = %Sleeping


func _ready() -> void:
	for item: ItemDefinition in ItemCatalog.get_all():
		_icons[item.id] = ItemIcon.new(item, ICON_SIZE)
		_items.add_child(_icons[item.id])
		var count := Label.new()
		count.custom_minimum_size.x = 42.0
		_items.add_child(count)
		_counts[item.id] = count
	runner.simulation.player_inventory.changed.connect(_update_items)
	runner.speed_changed.connect(_update_speed)
	runner.free_building_changed.connect(_free_building.set_visible)
	(%ObjectivePanel as ObjectivePanel).setup(runner.simulation.progress, overview)
	_update_items()
	_update_speed(runner.speed)


## Items the player has never had stay hidden.
func _update_items() -> void:
	var seen: Dictionary[StringName, bool] = runner.simulation.progress.seen_items
	_items_panel.visible = not seen.is_empty()
	for item_id: StringName in _counts:
		_icons[item_id].visible = seen.has(item_id)
		_counts[item_id].visible = seen.has(item_id)
		_counts[item_id].text = _get_short_text(runner.simulation.player_inventory.get_count(item_id))


## Keeps large amounts short enough for the top bar.
func _get_short_text(count: int) -> String:
	if count >= 10000:
		return "%dk" % (count / 1000)
	if count >= 1000:
		return "%.1fk" % (count / 100 / 10.0)
	return str(count)


func _update_speed(speed: int) -> void:
	_speed.text = "Speed: %dx" % speed
	_speed.visible = speed != SimulationRunner.NORMAL_SPEED


func _process(_delta: float) -> void:
	_sleeping.visible = runner.simulation.is_sleeping
