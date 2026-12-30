class_name Hud
extends Control
## The player's items, the objective, the most important keys, the simulation
## speed and whether building is free.

@export var runner: SimulationRunner
@export var overview: FactoryOverview

var _slots: Dictionary[StringName, ItemSlot] = {}

@onready var _items: HBoxContainer = %Items
@onready var _speed: Label = %Speed
@onready var _free_building: Label = %FreeBuilding
@onready var _sleeping: Label = %Sleeping


func _ready() -> void:
	for item: ItemDefinition in ItemCatalog.get_all():
		_slots[item.id] = ItemSlot.new(item, false)
		_items.add_child(_slots[item.id])
	runner.simulation.player_inventory.changed.connect(_update_items)
	runner.speed_changed.connect(_update_speed)
	runner.free_building_changed.connect(_free_building.set_visible)
	(%ObjectivePanel as ObjectivePanel).setup(runner.simulation.progress, runner.simulation.story, overview)
	_update_items()
	_update_speed(runner.speed)


## Items the player has never had stay hidden.
func _update_items() -> void:
	var seen: Dictionary[StringName, bool] = runner.simulation.progress.seen_items
	_items.visible = not seen.is_empty()
	for item_id: StringName in _slots:
		_slots[item_id].visible = seen.has(item_id)
		_slots[item_id].show_count(runner.simulation.player_inventory.get_count(item_id))


func _update_speed(speed: int) -> void:
	_speed.text = "Speed: %dx" % speed
	_speed.visible = speed != SimulationRunner.NORMAL_SPEED


func _process(_delta: float) -> void:
	_sleeping.visible = runner.simulation.is_sleeping
