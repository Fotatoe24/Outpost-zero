class_name Hud
extends Control
## The player's items and their weight, worn gear, the fuel of the vehicle they
## drive, radiation, injuries and the effect of a meal, the objective, the most important keys, the
## simulation speed and whether building is free.

## Share of the tank from which its bar is red.
const LOW_FUEL := 0.2

@export var runner: SimulationRunner
@export var overview: FactoryOverview

var _slots: Dictionary[StringName, ItemSlot] = {}

@onready var _items: HBoxContainer = %Items
@onready var _weight: Control = %Weight
@onready var _weight_text: Label = %WeightText
@onready var _worn: Control = %Worn
@onready var _worn_text: Label = %WornText
@onready var _radiation: Control = %Radiation
@onready var _radiation_bar: ColorBar = %RadiationBar
@onready var _radiation_text: Label = %RadiationText
@onready var _vehicle: Control = %Vehicle
@onready var _fuel_bar: ColorBar = %FuelBar
@onready var _fuel_text: Label = %FuelText
@onready var _injured: Control = %Injured
@onready var _injured_text: Label = %InjuredText
@onready var _well_fed: Control = %WellFed
@onready var _well_fed_text: Label = %WellFedText
@onready var _speed: Label = %Speed
@onready var _free_building: Label = %FreeBuilding
@onready var _sleeping: Label = %Sleeping


func _ready() -> void:
	for item: ItemDefinition in ItemCatalog.get_all():
		# Gear and vehicle parts are in windows of their own, because they would take
		# too much room here.
		if not item.is_rare():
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
	_show_vehicle(runner.simulation.vehicles.driven)
	_show_ailments(runner.simulation.ailments)
	_show_well_fed(runner.simulation.survival)


## What needs a repair soon.
func _show_worn(gear: Gear) -> void:
	var texts: Array[String] = []
	for slot: StringName in Gear.SLOTS:
		var piece: Gear.Piece = gear.get_worn(slot)
		if piece != null and gear.is_low(piece):
			texts.append("%s %d%%" % [piece.item.display_name, floori(piece.get_condition())])
	_worn.visible = not texts.is_empty()
	_worn_text.text = ", ".join(texts)


func _show_vehicle(vehicle: Vehicle) -> void:
	_vehicle.visible = vehicle != null
	if vehicle != null:
		_fuel_bar.value = vehicle.fuel / vehicle.definition.fuel_capacity
		_fuel_bar.color = UiColors.RED if _fuel_bar.value < LOW_FUEL else UiColors.GOLD
		_fuel_text.text = "%s / %d Fuel" % [Diagnostics.format_number(vehicle.fuel), vehicle.definition.fuel_capacity]


## Radiation stays hidden until the player has met some.
func _show_ailments(ailments: Ailments) -> void:
	_radiation.visible = ailments.was_exposed
	_radiation_bar.value = ailments.get_radiation()
	_radiation_bar.color = UiColors.RED if ailments.is_irradiated() else UiColors.GOLD
	_radiation_text.text = "%d%s" % [floori(ailments.get_radiation()), ", irradiated" if ailments.is_irradiated() else ""]
	_injured.visible = ailments.is_injured
	_injured_text.text = "Injured, walking %d%% slower" % roundi((1.0 - ailments.settings.injured_walk) * 100.0)


func _show_well_fed(survival: Survival) -> void:
	var seconds: int = ceili(survival.get_well_fed_seconds())
	_well_fed.visible = seconds > 0
	_well_fed_text.text = "Well fed, %d%% faster: %d:%02d" % [
		roundi((survival.settings.well_fed_speed - 1.0) * 100.0), seconds / 60, seconds % 60
	]
