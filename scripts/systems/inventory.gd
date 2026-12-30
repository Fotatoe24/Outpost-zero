class_name Inventory
extends RefCounted
## Item counts with an optional limit, either on the total or for each item.

signal changed

const UNLIMITED := -1

var capacity: int
## Item ID -> limit. If not empty, no other items are allowed.
var item_limits: Dictionary[StringName, int] = {}
## Whether each item has the whole capacity for itself, so that none can take
## the space of another.
var is_shared: bool = true

var _counts: Dictionary[StringName, int] = {}
## Of all items together. Needed so often that it is kept up to date.
var _total: int = 0


func _init(p_capacity: int = UNLIMITED, p_item_limits: Dictionary[StringName, int] = {}) -> void:
	capacity = p_capacity
	item_limits = p_item_limits


func get_count(item_id: StringName) -> int:
	return _counts.get(item_id, 0)


func get_total() -> int:
	return _total


func get_item_ids() -> Array[StringName]:
	return _counts.keys()


## The inventory must not be empty.
func get_first_item() -> StringName:
	return _counts.keys()[0]


func has_space_for(amount: int) -> bool:
	return capacity == UNLIMITED or get_total() + amount <= capacity


## Whether one more of this item fits.
func has_space_for_item(item_id: StringName) -> bool:
	if not item_limits.is_empty():
		return get_count(item_id) < item_limits.get(item_id, 0)
	if not is_shared:
		return capacity == UNLIMITED or get_count(item_id) < capacity
	return has_space_for(1)


## Adds as many as fit and returns how many that was.
func add(item_id: StringName, amount: int) -> int:
	var added: int = amount
	if not item_limits.is_empty():
		added = clampi(item_limits.get(item_id, 0) - get_count(item_id), 0, amount)
	elif capacity != UNLIMITED:
		added = clampi(capacity - (get_total() if is_shared else get_count(item_id)), 0, amount)
	if added > 0:
		_counts[item_id] = get_count(item_id) + added
		_total += added
		changed.emit()
	return added


## Removes as many as there are and returns how many that was.
func remove(item_id: StringName, amount: int) -> int:
	var removed: int = mini(amount, get_count(item_id))
	if removed > 0:
		_counts[item_id] -= removed
		_total -= removed
		if _counts[item_id] == 0:
			_counts.erase(item_id)
		changed.emit()
	return removed


## Moves up to `amount` items. Whatever doesn't fit stays here.
func move_to(target: Inventory, item_id: StringName, amount: int) -> void:
	var added: int = target.add(item_id, mini(amount, get_count(item_id)))
	remove(item_id, added)


func move_all_to(target: Inventory) -> void:
	for item_id: StringName in _counts.keys():
		move_to(target, item_id, get_count(item_id))


func clear() -> void:
	_counts.clear()
	_total = 0
	changed.emit()


func copy_from(other: Inventory) -> void:
	_counts = other._counts.duplicate()
	_total = other._total
	changed.emit()


func to_dictionary() -> Dictionary:
	var saved: Dictionary = {}
	for item_id: StringName in _counts:
		saved[String(item_id)] = _counts[item_id]
	return saved


## Replaces the contents with saved ones. Returns false if they are invalid.
## More than the capacity is accepted, so lowering a limit never breaks saves.
func read(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	var counts: Dictionary[StringName, int] = {}
	for key: Variant in saved:
		var amount: Variant = saved[key]
		if not key is String or ItemCatalog.find(key) == null:
			return false
		if not JsonValues.is_whole_number(amount) or amount < 1:
			return false
		if not item_limits.is_empty() and not item_limits.has(StringName(key)):
			return false
		counts[StringName(key)] = int(amount)
	_counts = counts
	_total = 0
	for count: int in _counts.values():
		_total += count
	changed.emit()
	return true
