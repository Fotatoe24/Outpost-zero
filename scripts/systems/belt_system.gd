class_name BeltSystem
extends RefCounted
## Moves items along belts, from machines onto belts, and into buildings.
##
## Belts are updated from the end of each line backwards, so a whole line moves
## together. Every item is moved by exactly one append and one removal in the
## same step, so none can disappear or duplicate.

signal item_delivered(machine: MachineState, item_id: StringName)


## A belt and what it is connected to.
class Link:
	var belt: BeltState
	## What the belt points at. At most one of these is set.
	var next: Link
	var target: MachineState
	## Belts that point at this one, except from the front.
	var feeders: Array[Link] = []
	## A machine right behind this belt that puts its products on it.
	var source: MachineState


## Building ID -> state, in ID order.
var belts: Dictionary[int, BeltState] = {}

var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
## Every belt, each one after the belt it points at.
var _links: Array[Link] = []
## Machine ID -> belts leading away from it, in ID order.
var _outputs: Dictionary[int, Array] = {}
## Belt ID -> direction items arrive in, for belts that are corners.
var _corner_entries: Dictionary[int, int] = {}
var _is_outdated: bool = false


func _init(buildings: BuildingData, machines: Dictionary[int, MachineState]) -> void:
	_buildings = buildings
	_machines = machines


## Call when buildings are added, removed or rotated.
func invalidate() -> void:
	_is_outdated = true


## If a belt is a corner, the direction items arrive in. Otherwise -1. A corner
## is fed by exactly one belt, from the side, and by nothing from behind.
func get_corner_entry(id: int) -> int:
	if _is_outdated:
		_connect()
	return _corner_entries.get(id, -1)


func tick() -> void:
	if _is_outdated:
		_connect()
	for link: Link in _links:
		for item: BeltState.Item in link.belt.items:
			item.moved = 0
	for link: Link in _links:
		_deliver(link)
		link.belt.advance()
		_accept(link)


## Hands the front item to the building this belt points at.
func _deliver(link: Link) -> void:
	if link.target == null or not link.belt.is_front_ready():
		return
	var item: BeltState.Item = link.belt.items[0]
	if link.target.accepts(item.id):
		link.belt.items.pop_front()
		link.target.add_from_belt(item.id)
		item_delivered.emit(link.target, item.id)


## Takes at most one item from whatever feeds this belt. The feeder after the
## last one goes first.
func _accept(link: Link) -> void:
	var best: Link = null
	var best_order: int = 0
	for feeder: Link in link.feeders:
		if not feeder.belt.is_front_ready():
			continue
		var order: int = _get_turn(feeder.belt.building.id, link.belt.last_feeder)
		var position: int = feeder.belt.items[0].position + feeder.belt.step - BeltState.LENGTH
		if link.belt.has_room_at(position) and (best == null or order < best_order):
			best = feeder
			best_order = order

	if link.source != null and link.source.output.get_total() > 0 and link.belt.has_room_at(link.belt.step):
		var order: int = _get_turn(link.source.building.id, link.belt.last_feeder)
		if (best == null or order < best_order) and _get_output_belt(link.source) == link:
			_load_from_machine(link)
			return

	if best != null:
		var item: BeltState.Item = best.belt.items.pop_front()
		item.position += best.belt.step - BeltState.LENGTH
		item.moved = best.belt.step
		item.entry = best.belt.building.rotation
		link.belt.items.append(item)
		link.belt.last_feeder = best.belt.building.id


func _load_from_machine(link: Link) -> void:
	var machine: MachineState = link.source
	var item_id: StringName = machine.output.get_first_item()
	machine.output.remove(item_id, 1)
	# It already moves this tick, like items coming from another belt.
	var item := BeltState.Item.new(item_id, link.belt.step, link.belt.building.rotation)
	item.moved = link.belt.step
	link.belt.items.append(item)
	link.belt.last_feeder = machine.building.id
	machine.last_output = link.belt.building.id


## The belt whose turn it is to receive the machine's next product: the first
## one with room, starting after the last one used.
func _get_output_belt(machine: MachineState) -> Link:
	var best: Link = null
	var best_order: int = 0
	for link: Link in _outputs[machine.building.id]:
		var order: int = _get_turn(link.belt.building.id, machine.last_output)
		if link.belt.has_room_at(link.belt.step) and (best == null or order < best_order):
			best = link
			best_order = order
	return best


## Sorts IDs so that those after `last` come first, and `last` itself is final.
func _get_turn(id: int, last: int) -> int:
	return id - last if id > last else id - last + (1 << 52)


func _connect() -> void:
	_is_outdated = false
	# Links refer to each other, so they are only freed once separated.
	for link: Link in _links:
		link.next = null
		link.feeders.clear()
	_links.clear()
	_outputs.clear()
	_corner_entries.clear()
	var by_id: Dictionary[int, Link] = {}
	for id: int in belts:
		var link := Link.new()
		link.belt = belts[id]
		by_id[id] = link

	for id: int in by_id:
		var link: Link = by_id[id]
		var building: PlacedBuilding = link.belt.building
		var ahead: PlacedBuilding = _buildings.get_at(_get_tile(building, 1))
		if ahead != null:
			if _machines.has(ahead.id):
				link.target = _machines[ahead.id]
			elif by_id.has(ahead.id) and _get_tile(ahead, 1) != building.tile:
				link.next = by_id[ahead.id]
				link.next.feeders.append(link)
		var behind: PlacedBuilding = _buildings.get_at(_get_tile(building, -1))
		if behind != null and _machines.has(behind.id) and _machines[behind.id].has_products():
			link.source = _machines[behind.id]
			if not _outputs.has(behind.id):
				_outputs[behind.id] = []
			_outputs[behind.id].append(link)

	for id: int in by_id:
		var link: Link = by_id[id]
		if link.feeders.size() == 1 and link.source == null:
			var entry: int = link.feeders[0].belt.building.rotation
			if entry != link.belt.building.rotation:
				_corner_entries[id] = entry

	var visited: Dictionary[Link, bool] = {}
	for first: Link in by_id.values():
		var line: Array[Link] = []
		var link: Link = first
		while link != null and not visited.has(link):
			visited[link] = true
			line.append(link)
			link = link.next
		line.reverse()
		_links.append_array(line)


func _get_tile(building: PlacedBuilding, distance: int) -> Vector2i:
	return building.tile + Grid.DIRECTIONS[building.rotation] * distance
