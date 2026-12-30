class_name Hud
extends Control
## The player's items and their weight, worn gear, the objective, the most important keys, the simulation
## speed and whether building is free.

@export var runner: SimulationRunner
@export var overview: FactoryOverview

var _slots: Dictionary[StringName, ItemSlot] = {}

@onready var _items: HBoxContainer = %Items
@onready var _weight: Control = %Weight
@onready var _weight_text: Label = %WeightText
@onready var _worn: Control = %Worn
@onready var _worn_text: Label = %WornText
@onready var _speed: Label = %Speed
@onready var _free_building: Label = %FreeBuilding
@onready var _sleeping: Label = %Sleeping


func _ready() -> void:
	for item: ItemDefinition in ItemCatalog.get_all():
		# Gear is in its own screen, because it would take too much room here.
		if item.gear == null:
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
	_items.visible = _slots.keys().any(func(id: StringName) -> bool: return seen.has(id))
	for item_id: StringName in _slots:
		_slots[item_id].visible = seen.has(item_id)
		_slots[item_id].show_count(runner.simulation.player_inventory.get_count(item_id))


func _update_speed(speed: int) -> void:
	_speed.text = "Speed: %dx" % speed
	_speed.visible = speed != SimulationRunner.NORMAL_SPEED


func _process(_delta: float) -> void:
	_sleeping.visible = runner.simulation.is_sleeping
	var gear: Gear = runner.simulation.gear
	_weight.visible = gear.has_weight and _items.visible
	if _weight.visible:
		_weight_text.text = "%d / %d kg" % [ceili(gear.get_weight()), roundi(gear.get_capacity())]
		_weight_text.modulate = Color.WHITE
		if gear.is_overloaded():
			_weight_text.text += ", walking slower"
			_weight_text.modulate = UiColors.RED
	_show_worn(gear)


## What needs a repair soon.
func _show_worn(gear: Gear) -> void:
	var texts: Array[String] = []
	for slot: StringName in Gear.SLOTS:
		var piece: Gear.Piece = gear.get_worn(slot)
		if piece != null and gear.is_low(piece):
			texts.append("%s %d%%" % [piece.item.display_name, floori(piece.get_condition())])
	_worn.visible = not texts.is_empty()
	_worn_text.text = ", ".join(texts)
