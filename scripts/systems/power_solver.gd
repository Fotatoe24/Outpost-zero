class_name PowerSolver
extends RefCounted
## Decides which generators run and which machines get power.
##
## Fueled generators with overlapping ranges form one network. In each network
## the oldest buildings (lowest IDs) are served first. A machine that needs more
## than what is left stops, but a later one may still fit.


class Network:
	var generators: Array[MachineState] = []
	## What its fueled generators can supply together.
	var capacity_kw: int = 0
	var used_kw: int = 0


var _networks: Array[Network] = []
## IDs of the generators in the cached networks.
var _generator_ids: Array[int] = []
## Machine ID -> networks that reach it.
var _reachable: Dictionary[int, Array] = {}


## Call when buildings are added or removed.
func invalidate() -> void:
	_generator_ids.clear()
	_networks.clear()
	_reachable.clear()


## Sets the status of every given machine. Both lists must be in ID order.
## `generators` have fuel, and `consumers` have everything but power.
func solve(generators: Array[MachineState], consumers: Array[MachineState]) -> void:
	_update_networks(generators)
	for network: Network in _networks:
		network.used_kw = 0

	for consumer: MachineState in consumers:
		consumer.status = MachineState.Status.NO_POWER
		var needed: int = consumer.definition.power_use_kw
		for network: Network in _get_reachable_networks(consumer):
			if network.used_kw + needed <= network.capacity_kw:
				network.used_kw += needed
				consumer.status = MachineState.Status.WORKING
				break

	# Only as many generators run as are needed.
	for network: Network in _networks:
		var remaining: int = network.used_kw
		for generator: MachineState in network.generators:
			var needed: bool = remaining > 0
			generator.status = MachineState.Status.WORKING if needed else MachineState.Status.IDLE
			remaining -= generator.definition.power_output_kw


## The network a generator belonged to in the last tick, or null without fuel.
func get_network(generator: MachineState) -> Network:
	for network: Network in _networks:
		if network.generators.has(generator):
			return network
	return null


static func get_range(generator: MachineState) -> Rect2i:
	return generator.building.get_footprint().grow(generator.definition.power_range)


func _update_networks(generators: Array[MachineState]) -> void:
	var ids: Array[int] = []
	for generator: MachineState in generators:
		ids.append(generator.building.id)
	if ids == _generator_ids:
		return
	invalidate()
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
			network.capacity_kw += generator.definition.power_output_kw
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
