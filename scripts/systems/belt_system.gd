class_name BeltSystem
extends RefCounted
## Moves items along belts, through splitters, from machines onto belts, and into
## buildings.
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
	var target_splitter: SplitterState
	## Belts that point at this one, except from the front.
	var feeders: Array[Link] = []
	## A machine right behind this belt that puts its products on it.
	var source: MachineState
	## A splitter right behind this belt.
	var source_splitter: SplitterState
	## Whether anything can put items on this belt.
	var is_fed: bool = false


## Building ID -> state, in ID order.
var belts: Dictionary[int, BeltState] = {}
var splitters: Dictionary[int, SplitterState] = {}

var _buildings: BuildingData
var _machines: Dictionary[int, MachineState]
## Every belt, each one after the belt it points at.
var _links: Array[Link] = []
## Splitter ID -> belts pointing at it, in ID order.
var _inputs: Dictionary[int, Array] = {}
## Machine or splitter ID -> belts leading away from it, in ID order.
var _outputs: Dictionary[int, Array] = {}
## Belt ID -> direction items arrive in, for belts that are corners.
var _corner_entries: Dictionary[int, int] = {}
## Goes up whenever belts are connected anew, so that views know when to look.
var version: int = 0
var _is_outdated: bool = false


func _init(buildings: BuildingData, machines: Dictionary[int, MachineState]) -> void:
	_buildings = buildings
	_machines = machines


## Call when buildings are added, removed or rotated.
func invalidate() -> void:
	_is_outdated = true


## Connects the belts now if something changed. Returns `version`.
func update() -> int:
	if _is_outdated:
		_connect()
	return version


## If a belt is a corner, the direction items arrive in. Otherwise -1. A corner
## is fed by exactly one belt, from the side, and by nothing from behind.
func get_corner_entry(id: int) -> int:
	if _is_outdated:
		_connect()
	return _corner_entries.get(id, -1)


## The directions in which belts lead away from a splitter.
func get_exits(splitter_id: int) -> Array[int]:
	if _is_outdated:
		_connect()
	var exits: Array[int] = []
	for link: Link in _outputs.get(splitter_id, []):
		exits.append(link.belt.building.rotation)
	return exits


func tick() -> void:
	if _is_outdated:
		_connect()
	for link: Link in _links:
		for item: BeltState.Item in link.belt.items:
			item.moved = 0
	for splitter: SplitterState in splitters.values():
		splitter.tick()
	for link: Link in _links:
		if not link.belt.items.is_empty():
			_deliver(link)
			link.belt.advance()
		# A full one has no room for anything.
		if link.is_fed and link.belt.items.size() < link.belt.capacity:
			_accept(link)


## Hands the front item to the building this belt points at.
func _deliver(link: Link) -> void:
	if not link.belt.is_front_ready():
		return
	if link.target_splitter != null:
		var belt_id: int = link.belt.building.id
		if link.target_splitter.has_room() and not link.target_splitter.is_resting(belt_id) and _is_input_turn(link):
			link.target_splitter.items.append(link.belt.items.pop_front().id)
			link.target_splitter.last_input = belt_id
			link.target_splitter.rest(belt_id)
		return
	if link.target == null:
		return
	var item: BeltState.Item = link.belt.items[0]
	if link.target.accepts(item.id):
		link.belt.items.pop_front()
		link.target.add_from_belt(item.id)
		item_delivered.emit(link.target, item.id)


## Whether no other belt with an item for the same splitter comes first.
func _is_input_turn(link: Link) -> bool:
	var last: int = link.target_splitter.last_input
	var order: int = _get_turn(link.belt.building.id, last)
	for other: Link in _inputs[link.target_splitter.building.id]:
		var is_waiting: bool = other.belt.is_front_ready() and not link.target_splitter.is_resting(other.belt.building.id)
		if _get_turn(other.belt.building.id, last) < order and is_waiting:
			return false
	return true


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

	if link.source != null and link.source.output.get_total() > 0 and link.belt.get_entry_position() > 0:
		var order: int = _get_turn(link.source.building.id, link.belt.last_feeder)
		if (best == null or order < best_order) and _get_output_belt(link.source.building.id, link.source.last_output) == link:
			_load_from_machine(link)
			return

	var splitter: SplitterState = link.source_splitter
	var index: int = splitter.find_item(link.belt.building.rotation) if splitter != null else -1
	if index >= 0 and link.belt.get_entry_position() > 0:
		var order: int = _get_turn(splitter.building.id, link.belt.last_feeder)
		if (best == null or order < best_order) and _get_output_belt(splitter.building.id, splitter.last_output, splitter, splitter.items[index]) == link:
			# Only one exit takes chosen items, so they don't count for the turns.
			if not splitter.is_chosen(splitter.items[index]):
				splitter.last_output = link.belt.building.id
			_put_on_belt(link, splitter.items.pop_at(index), splitter.building.id)
			splitter.rest(link.belt.building.id)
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
	_put_on_belt(link, item_id, machine.building.id)
	machine.last_output = link.belt.building.id


## It already moves this tick, like items coming from another belt.
func _put_on_belt(link: Link, item_id: StringName, source_id: int) -> void:
	var item := BeltState.Item.new(item_id, link.belt.get_entry_position(), link.belt.building.rotation)
	item.moved = item.position
	link.belt.items.append(item)
	link.belt.last_feeder = source_id


## The belt whose turn it is to receive the next item from a machine or splitter:
## the first one with room, starting after the last one used. For a splitter, only
## those that the item may take.
func _get_output_belt(
	source_id: int, last_output: int, splitter: SplitterState = null, item_id: StringName = &""
) -> Link:
	var best: Link = null
	var best_order: int = 0
	for link: Link in _outputs[source_id]:
		if splitter != null and splitter.is_resting(link.belt.building.id):
			continue
		if splitter != null and not splitter.can_leave(item_id, link.belt.building.rotation):
			continue
		var order: int = _get_turn(link.belt.building.id, last_output)
		if link.belt.get_entry_position() > 0 and (best == null or order < best_order):
			best = link
			best_order = order
	return best


## Sorts IDs so that those after `last` come first, and `last` itself is final.
func _get_turn(id: int, last: int) -> int:
	return id - last if id > last else id - last + (1 << 52)


func _connect() -> void:
	_is_outdated = false
	version += 1
	# Links refer to each other, so they are only freed once separated.
	for link: Link in _links:
		link.next = null
		link.feeders.clear()
	_links.clear()
	_outputs.clear()
	_inputs.clear()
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
			elif splitters.has(ahead.id):
				link.target_splitter = splitters[ahead.id]
				if not _inputs.has(ahead.id):
					_inputs[ahead.id] = []
				_inputs[ahead.id].append(link)
			elif by_id.has(ahead.id) and _get_tile(ahead, 1) != building.tile:
				link.next = by_id[ahead.id]
				link.next.feeders.append(link)
		var behind: PlacedBuilding = _buildings.get_at(_get_tile(building, -1))
		if behind != null and _machines.has(behind.id) and _machines[behind.id].has_products():
			link.source = _machines[behind.id]
		elif behind != null and splitters.has(behind.id):
			link.source_splitter = splitters[behind.id]
		if link.source != null or link.source_splitter != null:
			if not _outputs.has(behind.id):
				_outputs[behind.id] = []
			_outputs[behind.id].append(link)

	for id: int in by_id:
		var link: Link = by_id[id]
		link.is_fed = not link.feeders.is_empty() or link.source != null or link.source_splitter != null
		if link.feeders.size() == 1 and link.source == null and link.source_splitter == null:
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
