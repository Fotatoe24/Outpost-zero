class_name CargoInventory
extends Inventory
## An inventory that only holds a certain weight, of any items.

## Against the rounding of sums of weights.
const TOLERANCE := 0.001

## Can get smaller than what is inside, which then stays.
var most_kg: float


func _init(p_most_kg: float) -> void:
	super()
	most_kg = p_most_kg


func get_weight() -> float:
	var weight: float = 0.0
	for item_id: StringName in get_item_ids():
		weight += get_count(item_id) * ItemCatalog.find(item_id).weight
	return weight


func has_space_for_item(item_id: StringName) -> bool:
	return get_weight() + ItemCatalog.find(item_id).weight <= most_kg + TOLERANCE


func add(item_id: StringName, amount: int) -> int:
	var weight: float = ItemCatalog.find(item_id).weight
	if weight > 0.0:
		amount = clampi(floori((most_kg + TOLERANCE - get_weight()) / weight), 0, amount)
	return super(item_id, amount)
