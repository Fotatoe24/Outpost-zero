class_name PowerSolver
extends RefCounted
## Decides which generators run and which machines get power.
##
## Fueled generators with overlapping ranges form one network. In each network
## those with the highest priority are served first, and among them the oldest
## buildings (lowest IDs). A machine that needs more
## than what is left stops, but a later one may still fit.


class Network:
	var generators: Array[MachineState] = []
	## What its fueled generators can supply together.
	var capacity_kw: int = 0
	var used_kw: int = 0
	## What all machines ready to work would use, including those without power.
	var needed_kw: int = 0


var _networks: Array[Network] = []
var _is_outdated: bool = false
## IDs of the generators in the cached networks.
var _generator_ids: Array[int] = []
## Machine ID -> networks that reach it.
var _reachable: Dictionary[int, Array] = {}


## Call when buildings are added, removed or upgraded.
func invalidate() -> void:
	_is_outdated = true


## Sets the status of every given machine. Both lists must be in ID order.
## `generators` have fuel, and `consumers` have everything but power.
func solve(generators: Array[MachineState], consumers: Array[MachineState]) -> void:
	_update_networks(generators)
	for network: Network in _networks:
		network.used_kw = 0
		network.needed_kw = 0

	for consumer: MachineState in _sort_by_priority(consumers):
		consumer.status = MachineState.Status.NO_POWER
		var needed: int = consumer.building.get_power_use()
		var reachable: Array = _get_reachable_networks(consumer)
		for network: Network in reachable:
			if network.used_kw + needed <= network.capacity_kw:
				network.used_kw += needed
				network.needed_kw += needed
				consumer.status = MachineState.Status.WORKING
				break
		if consumer.status == MachineState.Status.NO_POWER and not reachable.is_empty():
			reachable[0].needed_kw += needed

	# Only as many generators run as are needed.
	for network: Network in _networks:
		var remaining: int = network.used_kw
		for generator: MachineState in network.generators:
			var needed: bool = remaining > 0
			generator.status = MachineState.Status.WORKING if needed else MachineState.Status.IDLE
			remaining -= generator.building.get_power_output()


## Keeps the order of machines with the same priority.
func _sort_by_priority(consumers: Array[MachineState]) -> Array[MachineState]:
	var sorted: Array[MachineState] = []
	for priority: BuildingDefinition.Priority in MachineState.PRIORITY_NAMES:
		for consumer: MachineState in consumers:
			if consumer.priority == priority:
				sorted.append(consumer)
	return sorted


## The network a generator belonged to in the last tick, or null without fuel.
func get_network(generator: MachineState) -> Network:
	for network: Network in _networks:
		if network.generators.has(generator):
			return network
	return null


## The network that would power a machine, or null if none reaches it.
func get_reachable_network(consumer: MachineState) -> Network:
	var reachable: Array = _get_reachable_networks(consumer)
	return reachable[0] if not reachable.is_empty() else null


func get_networks() -> Array[Network]:
	return _networks


static func get_range(generator: MachineState) -> Rect2i:
	return generator.building.get_footprint().grow(generator.definition.power_range)


func _update_networks(generators: Array[MachineState]) -> void:
	var ids: Array[int] = []
	for generator: MachineState in generators:
		ids.append(generator.building.id)
	if ids == _generator_ids and not _is_outdated:
		return
	_is_outdated = false
	_networks.clear()
	_reachable.clear()
	_generator_ids = ids
	var unassigned: Array[MachineState] = generators.duplicate()
	while not unassigned.is_empty():
		var network := Network.new()
		network.generators.append(unassigned.pop_front())
		# The list grows while looping, so whole chains of generators join.
		for member: MachineState in network.generators:
			for other: MachineState in unassigned.duplicate():
				if get_range(member).intersects(get_range(other)):
					network.generators.append(other)
					unassigned.erase(other)
		network.generators.sort_custom(
			func(a: MachineState, b: MachineState) -> bool: return a.building.id < b.building.id
		)
		for generator: MachineState in network.generators:
			network.capacity_kw += generator.building.get_power_output()
		_networks.append(network)


func _get_reachable_networks(consumer: MachineState) -> Array:
	var id: int = consumer.building.id
	if not _reachable.has(id):
		var footprint: Rect2i = consumer.building.get_footprint()
		_reachable[id] = _networks.filter(
			func(network: Network) -> bool:
				return network.generators.any(
					func(generator: MachineState) -> bool:
						return get_range(generator).intersects(footprint)
				)
		)
	return _reachable[id]
