class_name PowerSolver
extends RefCounted
## Decides which generators run, which machines get power and what batteries do.
##
## Power buildings whose ranges overlap form one network. Solar panels and
## batteries have no range, so they must stand in that of another. Power poles
## join everything within their link range instead. Machines with the highest
## priority are served first, and among them the oldest (lowest IDs). One that
## needs more than what is left stops, but a later one may still fit.
##
## Batteries help out when the generators can't supply everything, and charge
## from what running generators and solar panels have to spare.


class Network:
	## Solar panels first, because their power is free.
	var generators: Array[MachineState] = []
	## What each of them can supply, in the same order.
	var outputs: Array[int] = []
	var batteries: Array[MachineState] = []
	var poles: Array[PlacedBuilding] = []
	## What its solar panels and fueled generators can supply together.
	var capacity_kw: int = 0
	## What its batteries can add now.
	var battery_kw: int = 0
	var used_kw: int = 0
	## What all machines ready to work would use, including those without power.
	var needed_kw: int = 0

	func get_available_kw() -> int:
		return capacity_kw + battery_kw

	## From 0 to 1.
	func get_charge_share() -> float:
		var charge: int = 0
		var charge_capacity: int = 0
		for battery: MachineState in batteries:
			charge += battery.charge
			charge_capacity += battery.get_charge_capacity()
		return float(charge) / charge_capacity if charge_capacity > 0 else 0.0

	## Whether it could reach a machine at all.
	func has_range() -> bool:
		return not poles.is_empty() or generators.any(
			func(generator: MachineState) -> bool: return generator.definition.power_range > 0
		)


## How much of their power solar panels make, from 0 to 1.
var solar_share: float = 1.0:
	set(value):
		_is_outdated = _is_outdated or value != solar_share
		solar_share = value

var _networks: Array[Network] = []
var _is_outdated: bool = false
## IDs of the generators and batteries in the cached networks.
var _source_ids: Array[int] = []
## Machine ID -> networks that reach it.
var _reachable: Dictionary[int, Array] = {}


## Call when buildings are added, removed or upgraded.
func invalidate() -> void:
	_is_outdated = true


## Sets the status of every given machine. All lists must be in ID order.
## `generators` have fuel or sunlight, and `consumers` have everything but power.
func solve(
	generators: Array[MachineState], batteries: Array[MachineState],
	poles: Array[PlacedBuilding], consumers: Array[MachineState]
) -> void:
	_update_networks(generators, batteries, poles)
	for network: Network in _networks:
		network.used_kw = 0
		network.needed_kw = 0
		network.battery_kw = 0
		for battery: MachineState in network.batteries:
			network.battery_kw += battery.get_available_kw()

	for consumer: MachineState in _sort_by_priority(consumers):
		consumer.status = MachineState.Status.NO_POWER
		var needed: int = consumer.building.get_power_use()
		var reachable: Array = _get_reachable_networks(consumer)
		for network: Network in reachable:
			if network.used_kw + needed <= network.get_available_kw():
				network.used_kw += needed
				network.needed_kw += needed
				consumer.status = MachineState.Status.WORKING
				break
		if consumer.status == MachineState.Status.NO_POWER and not reachable.is_empty():
			reachable[0].needed_kw += needed

	for network: Network in _networks:
		_run_sources(network)


## Runs only as many generators as are needed, and uses or charges the batteries.
func _run_sources(network: Network) -> void:
	var remaining: int = network.used_kw
	var spare: int = 0
	for index: int in network.generators.size():
		var generator: MachineState = network.generators[index]
		var output: int = network.outputs[index]
		var is_needed: bool = remaining > 0
		generator.status = MachineState.Status.WORKING if is_needed else MachineState.Status.IDLE
		if is_needed or generator.definition.needs_daylight:
			spare += output - clampi(remaining, 0, output)
		remaining = maxi(remaining - output, 0)
	for battery: MachineState in network.batteries:
		var flow: int = mini(remaining, battery.get_available_kw())
		remaining -= flow
		if flow == 0:
			var room: int = battery.get_charge_capacity() - battery.charge
			flow = -mini(mini(spare, battery.definition.power_output_kw), room)
			spare += flow
		battery.use_charge(flow)
		battery.status = MachineState.Status.WORKING if flow != 0 else MachineState.Status.IDLE
		if flow < 0:
			for generator: MachineState in network.generators:
				if generator.definition.needs_daylight:
					generator.status = MachineState.Status.WORKING


## Keeps the order of machines with the same priority.
func _sort_by_priority(consumers: Array[MachineState]) -> Array[MachineState]:
	var by_priority: Dictionary[BuildingDefinition.Priority, Array] = {}
	for priority: BuildingDefinition.Priority in MachineState.PRIORITY_NAMES:
		by_priority[priority] = []
	for consumer: MachineState in consumers:
		by_priority[consumer.priority].append(consumer)
	var sorted: Array[MachineState] = []
	for group: Array in by_priority.values():
		sorted.append_array(group)
	return sorted


## The network a generator or battery belonged to in the last tick, or null.
func get_network(source: MachineState) -> Network:
	for network: Network in _networks:
		if network.generators.has(source) or network.batteries.has(source):
			return network
	return null


## The network that would power a machine, or null if none reaches it.
func get_reachable_network(consumer: MachineState) -> Network:
	var reachable: Array = _get_reachable_networks(consumer)
	return reachable[0] if not reachable.is_empty() else null


## Those that could reach a machine.
func get_networks() -> Array[Network]:
	return _networks.filter(func(network: Network) -> bool: return network.has_range())


static func get_range(building: PlacedBuilding) -> Rect2i:
	return building.get_footprint().grow(building.definition.power_range)


## Whether two power buildings would be in the same network.
static func are_joined(
	a: BuildingDefinition, a_footprint: Rect2i, b: BuildingDefinition, b_footprint: Rect2i
) -> bool:
	var link_range: int = maxi(a.link_range, b.link_range)
	if link_range > 0:
		return a_footprint.grow(link_range).intersects(b_footprint)
	return a_footprint.grow(a.power_range).intersects(b_footprint.grow(b.power_range))


func _update_networks(
	generators: Array[MachineState], batteries: Array[MachineState], poles: Array[PlacedBuilding]
) -> void:
	var ids: Array[int] = []
	var sources: Array[MachineState] = generators + batteries
	for source: MachineState in sources:
		ids.append(source.building.id)
	if ids == _source_ids and not _is_outdated:
		return
	_is_outdated = false
	_networks.clear()
	_reachable.clear()
	_source_ids = ids
	var machines: Dictionary[int, MachineState] = {}
	for source: MachineState in sources:
		machines[source.building.id] = source
	var unassigned: Array[PlacedBuilding] = []
	for source: MachineState in machines.values():
		unassigned.append(source.building)
	unassigned.append_array(poles)
	while not unassigned.is_empty():
		# The list grows while looping, so whole chains join.
		var members: Array[PlacedBuilding] = [unassigned.pop_front()]
		for member: PlacedBuilding in members:
			for other: PlacedBuilding in unassigned.duplicate():
				if are_joined(member.definition, member.get_footprint(), other.definition, other.get_footprint()):
					members.append(other)
					unassigned.erase(other)
		_add_network(members, machines)


## Poles without any source are not a network.
func _add_network(members: Array[PlacedBuilding], machines: Dictionary[int, MachineState]) -> void:
	var network := Network.new()
	members.sort_custom(func(a: PlacedBuilding, b: PlacedBuilding) -> bool: return a.id < b.id)
	# Rounded for all of them together, or else each would lose or gain a bit.
	var sunny_kw: int = 0
	for is_solar: bool in [true, false]:
		for member: PlacedBuilding in members:
			if machines.has(member.id) and member.definition.needs_daylight == is_solar:
				if member.definition.is_battery():
					network.batteries.append(machines[member.id])
				else:
					var output: int = member.get_power_output()
					if is_solar:
						sunny_kw += output
						output = roundi(sunny_kw * solar_share) - network.capacity_kw
					network.generators.append(machines[member.id])
					network.outputs.append(output)
					network.capacity_kw += output
	for member: PlacedBuilding in members:
		if member.definition.is_power_pole():
			network.poles.append(member)
	if not network.generators.is_empty() or not network.batteries.is_empty():
		_networks.append(network)


func _get_reachable_networks(consumer: MachineState) -> Array:
	var id: int = consumer.building.id
	if not _reachable.has(id):
		var footprint: Rect2i = consumer.building.get_footprint()
		_reachable[id] = _networks.filter(func(network: Network) -> bool: return _is_reached(network, footprint))
	return _reachable[id]


func _is_reached(network: Network, footprint: Rect2i) -> bool:
	return network.poles.any(
		func(pole: PlacedBuilding) -> bool: return get_range(pole).intersects(footprint)
	) or network.generators.any(
		func(generator: MachineState) -> bool: return get_range(generator.building).intersects(footprint)
	)
