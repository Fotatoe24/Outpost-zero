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


func _init(
	p_id: int, p_definition: BuildingDefinition, p_tile: Vector2i, p_rotation: int, p_is_free: bool
) -> void:
	id = p_id
	definition = p_definition
	tile = p_tile
	rotation = p_rotation
	is_free = p_is_free


func get_footprint() -> Rect2i:
	return Rect2i(tile, definition.footprint)


## Null if it has them all.
func get_next_upgrade() -> UpgradeDefinition:
	return definition.upgrades[upgrades.size()] if upgrades.size() < definition.upgrades.size() else null


## The normal sprites, or those of the latest upgrade that has its own.
func get_sprites() -> Array[Texture2D]:
	var sprites: Array[Texture2D] = definition.sprites
	for index: int in upgrades.size():
		if not definition.upgrades[index].sprites.is_empty():
			sprites = definition.upgrades[index].sprites
	return sprites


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
