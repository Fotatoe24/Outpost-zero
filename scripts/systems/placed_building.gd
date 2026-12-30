class_name PlacedBuilding
extends RefCounted
## Simulation record of one placed building.

var id: int
var definition: BuildingDefinition
## Footprint tile with the lowest X and Y (the back corner).
var tile: Vector2i
## Index into BuildingDefinition.sprites.
var rotation: int
## Placed with free building, so removing it refunds nothing.
var is_free: bool
## One entry per upgrade it has: whether that was bought with free building.
var upgrades: Array[bool] = []
## What is missing from its full health. Change it through Combat.
var damage: int = 0
## Gates: whether someone can go through now. Set by Defenses.
var is_open: bool = false

## Needed in every tick, so they are only worked out again after an upgrade.
var _power_use: int = 0
var _power_output: int = 0
## Number of upgrades that these are for.
var _power_upgrades: int = -1


func _init(
	p_id: int, p_definition: BuildingDefinition, p_tile: Vector2i, p_rotation: int, p_is_free: bool
) -> void:
	id = p_id
	definition = p_definition
	tile = p_tile
	rotation = p_rotation
	is_free = p_is_free


## Whether it has no health left, and does nothing until it is repaired.
func is_broken() -> bool:
	return damage >= definition.max_health


func get_footprint() -> Rect2i:
	return Rect2i(tile, definition.footprint)


## In tiles.
func get_center() -> Vector2:
	return Vector2(tile) + Vector2(definition.footprint) / 2.0


## Null if it has them all.
func get_next_upgrade() -> UpgradeDefinition:
	return definition.upgrades[upgrades.size()] if upgrades.size() < definition.upgrades.size() else null


## The normal sprites, or those of the latest upgrade that has its own.
func get_sprites() -> Array[Texture2D]:
	return _get_upgraded(&"sprites", definition.sprites)


## Null if it looks the same while working.
func get_working_sprite() -> Texture2D:
	return _get_upgraded(&"working_sprite", definition.working_sprite)


## Tops of its chimneys, in pixels from the top left corner of a frame.
func get_smoke_points() -> Array[Vector2]:
	return _get_upgraded(&"smoke_points", definition.smoke_points)


## Seconds per cycle, where `normal` is without upgrades.
func get_cycle_seconds(normal: float) -> float:
	return normal / _get_upgraded(&"speed", 1.0)


func get_power_use() -> int:
	_update_power()
	return _power_use


func get_power_output() -> int:
	_update_power()
	return _power_output


func is_hand_loaded() -> bool:
	for index: int in upgrades.size():
		if definition.upgrades[index].connects_conveyors:
			return false
	return definition.hand_loaded


## Item ID -> amount the player gets for removing it.
func get_refund() -> Dictionary[StringName, int]:
	var refund: Dictionary[StringName, int] = {}
	var costs: Array[Dictionary] = []
	if not is_free:
		costs.append(definition.cost)
	for index: int in upgrades.size():
		if not upgrades[index]:
			costs.append(definition.upgrades[index].cost)
	for cost: Dictionary in costs:
		for item_id: StringName in cost:
			refund[item_id] = refund.get(item_id, 0) + cost[item_id]
	return refund


func _update_power() -> void:
	if _power_upgrades != upgrades.size():
		_power_upgrades = upgrades.size()
		_power_use = _get_upgraded(&"power_use_kw", definition.power_use_kw)
		_power_output = _get_upgraded(&"power_output_kw", definition.power_output_kw)


## The value of the latest upgrade that sets a property, or else the normal one.
func _get_upgraded(property: StringName, normal: Variant) -> Variant:
	for index: int in range(upgrades.size() - 1, -1, -1):
		var value: Variant = definition.upgrades[index].get(property)
		if value:
			return value
	return normal
