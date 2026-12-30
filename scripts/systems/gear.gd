class_name Gear
extends RefCounted
## What the player wears, how worn it is, and how much the player can carry.
## New pieces are ordinary items. One that was used and taken off is kept here
## instead of in the inventory, because items have no condition.

## Something was put on, taken off, repaired or worn out, or a setting changed.
signal changed

const AXE := &"axe"
const PICKAXE := &"pickaxe"
const BODY := &"body"
const BACK := &"back"
## In the order shown.
const SLOTS: Array[StringName] = [AXE, PICKAXE, BODY, BACK]
const TOOLS: Array[StringName] = [AXE, PICKAXE]


class Piece:
	var item: ItemDefinition
	## Uses or hits since it was new or repaired.
	var uses: int = 0

	func _init(p_item: ItemDefinition, p_uses: int = 0) -> void:
		item = p_item
		uses = mini(p_uses, get_max_uses())

	func get_max_uses() -> int:
		return item.gear.uses_per_percent * 100

	## From 0 to 100.
	func get_condition() -> float:
		return 100.0 if uses == 0 else 100.0 - float(uses) / item.gear.uses_per_percent


var settings: GearSettings = load("res://data/gear.tres")
## Whether carrying too much makes the player slower, and whether gear wears
## down. Off until turned on.
var has_weight: bool = false:
	set(value):
		has_weight = value
		changed.emit()
var has_wear: bool = false:
	set(value):
		has_wear = value
		changed.emit()

var _inventory: Inventory
## Slot -> what is worn there. Empty slots are missing.
var _worn: Dictionary[StringName, Piece] = {}
## Used pieces that were taken off.
var _kept: Array[Piece] = []
## Ticks of harm since the last hit.
var _harm_ticks: int = 0
## In kg, or below 0 if it has to be added up again.
var _weight: float = -1.0


func _init(inventory: Inventory) -> void:
	_inventory = inventory
	_inventory.changed.connect(_forget_weight)
	changed.connect(_forget_weight)


## Null if nothing is worn there.
func get_worn(slot: StringName) -> Piece:
	return _worn.get(slot)


func get_kept() -> Array[Piece]:
	return _kept


## Puts on a new piece from the inventory. Returns false if there is none.
func wear(item_id: StringName) -> bool:
	var item: ItemDefinition = ItemCatalog.find(item_id)
	if item == null or item.gear == null or _inventory.remove(item_id, 1) == 0:
		return false
	_put_on(Piece.new(item))
	return true


## Puts on one of the used pieces.
func wear_kept(piece: Piece) -> void:
	_kept.erase(piece)
	_put_on(piece)


func take_off(slot: StringName) -> void:
	if _worn.has(slot):
		_put_away(slot)
		changed.emit()


## How much faster a tool makes gathering. `tool` is a slot, or empty for what
## needs none.
func get_tool_speed(tool: StringName) -> float:
	var piece: Piece = _worn.get(tool)
	return lerpf(1.0, piece.item.gear.speed, _get_strength(piece)) if piece != null else 1.0


## How long warmth lasts compared to normal.
func get_warmth_time() -> float:
	var time: float = 1.0
	for piece: Piece in _worn.values():
		time *= lerpf(1.0, piece.item.gear.warmth_time, _get_strength(piece))
	return time


## Share of the damage that gets through to the player.
func get_harm_share() -> float:
	var share: float = 1.0
	for piece: Piece in _worn.values():
		share *= lerpf(1.0, piece.item.gear.harm_share, _get_strength(piece))
	return share


## Share of the radiation that gets through to the player.
func get_radiation_share() -> float:
	var share: float = 1.0
	for piece: Piece in _worn.values():
		share *= lerpf(1.0, piece.item.gear.radiation_share, _get_strength(piece))
	return share


## Call for every item gathered and every prop dismantled.
func use_tool(tool: StringName) -> void:
	if not tool.is_empty():
		_wear_down(tool)


## Call in every tick in which something hurts the player.
func take_harm() -> void:
	_harm_ticks += 1
	if _harm_ticks >= roundi(settings.hit_seconds * Simulation.TICKS_PER_SECOND):
		_harm_ticks = 0
		_wear_down(BODY)


## What the player carries, in kg. What is worn doesn't count.
func get_weight() -> float:
	if _weight < 0.0:
		_weight = 0.0
		for item_id: StringName in _inventory.get_item_ids():
			_weight += _inventory.get_count(item_id) * ItemCatalog.find(item_id).weight
		for piece: Piece in _kept:
			_weight += piece.item.weight
	return _weight


## What the player can carry without getting slower, in kg.
func get_capacity() -> float:
	var piece: Piece = _worn.get(BACK)
	return lerpf(settings.carry_kg, piece.item.gear.carry_kg, _get_strength(piece)) if piece != null else settings.carry_kg


func is_overloaded() -> bool:
	return has_weight and get_weight() > get_capacity()


## How fast the player walks with what they carry, compared to normal.
func get_walk_share() -> float:
	if not is_overloaded():
		return 1.0
	var excess: float = (get_weight() / get_capacity() - 1.0) / (settings.slowest_at - 1.0)
	return lerpf(1.0, settings.slowest_walk, minf(excess, 1.0))


## Whether a worn piece needs to be repaired soon.
func is_low(piece: Piece) -> bool:
	return has_wear and piece.get_condition() < settings.low_condition


## Item ID -> amount for repairing everything worn. Empty if nothing needs it.
func get_repair_cost() -> Dictionary[StringName, int]:
	var amounts: Dictionary[StringName, float] = {}
	for piece: Piece in _worn.values():
		if has_wear and piece.uses > 0:
			var damage: float = float(piece.uses) / piece.get_max_uses()
			var inputs: Dictionary[StringName, int] = piece.item.gear.recipe.inputs
			for item_id: StringName in inputs:
				amounts[item_id] = amounts.get(item_id, 0.0) + inputs[item_id] * settings.repair_share * damage
	var cost: Dictionary[StringName, int] = {}
	for item_id: StringName in amounts:
		# Rounded, because adding up shares can end just above a whole number.
		cost[item_id] = ceili(snappedf(amounts[item_id], 0.0001))
	return cost


## Makes everything worn as good as new. Returns the slots that needed it.
func repair_all() -> Array[StringName]:
	var repaired: Array[StringName] = []
	for slot: StringName in _worn:
		if _worn[slot].uses > 0:
			_worn[slot].uses = 0
			repaired.append(slot)
	changed.emit()
	return repaired


func copy_from(other: Gear) -> void:
	_worn = other._worn
	_kept = other._kept
	_harm_ticks = other._harm_ticks
	has_weight = other.has_weight
	has_wear = other.has_wear


func to_dictionary() -> Dictionary:
	var worn: Array[Dictionary] = []
	# In the same order however they were put on.
	for slot: StringName in SLOTS:
		if _worn.has(slot):
			worn.append(_save_piece(_worn[slot]))
	return {
		"has_weight": has_weight, "has_wear": has_wear, "worn": worn,
		"kept": _kept.map(_save_piece), "harm_ticks": _harm_ticks
	}


## Returns false if the saved values are invalid.
func read(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("has_weight") is bool or not saved.get("has_wear") is bool:
		return false
	if not saved.get("worn") is Array or not saved.get("kept") is Array:
		return false
	var saved_ticks: Variant = saved.get("harm_ticks")
	if not JsonValues.is_whole_number(saved_ticks) or saved_ticks < 0:
		return false
	_harm_ticks = int(saved_ticks)
	for entry: Variant in saved["worn"]:
		var piece: Piece = _read_piece(entry)
		if piece == null or _worn.has(piece.item.gear.slot):
			return false
		_worn[piece.item.gear.slot] = piece
	for entry: Variant in saved["kept"]:
		var piece: Piece = _read_piece(entry)
		if piece == null:
			return false
		_kept.append(piece)
	has_weight = saved["has_weight"]
	has_wear = saved["has_wear"]
	return true


func _save_piece(piece: Piece) -> Dictionary:
	return {"item": String(piece.item.id), "uses": piece.uses}


## Null if it is invalid. More uses than possible are accepted, so that changing
## the numbers never breaks saves.
func _read_piece(saved: Variant) -> Piece:
	if not saved is Dictionary or not saved.get("item") is String:
		return null
	var item: ItemDefinition = ItemCatalog.find(saved["item"])
	if item == null or item.gear == null or not JsonValues.is_whole_number(saved.get("uses")) or saved["uses"] < 0:
		return null
	return Piece.new(item, int(saved["uses"]))


func _put_on(piece: Piece) -> void:
	var slot: StringName = piece.item.gear.slot
	if _worn.has(slot):
		_put_away(slot)
	_worn[slot] = piece
	changed.emit()


## New ones are ordinary items again.
func _put_away(slot: StringName) -> void:
	var piece: Piece = _worn[slot]
	_worn.erase(slot)
	if piece.uses == 0:
		_inventory.add(piece.item.id, 1)
	else:
		_kept.append(piece)


func _wear_down(slot: StringName) -> void:
	var piece: Piece = _worn.get(slot)
	if not has_wear or piece == null or piece.uses >= piece.get_max_uses():
		return
	piece.uses += 1
	if piece.uses == piece.get_max_uses():
		changed.emit()


func _get_strength(piece: Piece) -> float:
	return settings.worn_out_strength if has_wear and piece.uses > 0 and piece.uses >= piece.get_max_uses() else 1.0


func _forget_weight() -> void:
	_weight = -1.0
