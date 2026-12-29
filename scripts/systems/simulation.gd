class_name Simulation
extends RefCounted
## The whole factory: terrain, buildings, machines, belts and the player's items.
## Advances only through tick(), and knows nothing about scenes or chunks.

const TICKS_PER_SECOND := 10

var world_data: WorldData
var buildings := BuildingData.new()
## Building ID -> state, in ID order. Conveyors have none.
var machines: Dictionary[int, MachineState] = {}
var belts := BeltSystem.new(buildings, machines)
var player_inventory := Inventory.new()
var player_settings: PlayerSettings = load("res://data/player.tres")

## Items made and used by all machines in the last minute.
var item_history := RateHistory.new()

var _power := PowerSolver.new()
## Ticks done in the current game second.
var _second_ticks: int = 0


func _init(p_world_data: WorldData) -> void:
	world_data = p_world_data
	buildings.building_added.connect(_on_building_added)
	buildings.building_removed.connect(_on_building_removed)
	buildings.building_rotated.connect(_on_building_rotated)
	for item_id: StringName in player_settings.starting_items:
		player_inventory.add(item_id, player_settings.starting_items[item_id])


func tick() -> void:
	var generators: Array[MachineState] = []
	var consumers: Array[MachineState] = []
	for machine: MachineState in machines.values():
		if machine.is_storage():
			continue
		machine.status = machine.get_readiness()
		if machine.status == MachineState.Status.WORKING:
			if machine.is_generator():
				generators.append(machine)
			else:
				consumers.append(machine)
	_power.solve(generators, consumers)
	for machine: MachineState in machines.values():
		if not machine.is_storage() and machine.tick():
			_record_items(machine)
	belts.tick()
	_second_ticks += 1
	if _second_ticks == TICKS_PER_SECOND:
		_second_ticks = 0
		item_history.finish_second()
		for machine: MachineState in machines.values():
			if not machine.is_storage():
				machine.history.finish_second()


## Keys in item_history.
static func get_made_key(item_id: StringName) -> StringName:
	return StringName("made_%s" % item_id)


static func get_used_key(item_id: StringName) -> StringName:
	return StringName("used_%s" % item_id)


## Drills must stand entirely on one type of deposit.
func can_place(definition: BuildingDefinition, tile: Vector2i) -> bool:
	if not buildings.can_place(definition, tile):
		return false
	return not definition.is_drill() or world_data.get_deposit_under(Rect2i(tile, definition.footprint)) != null


## Removes a building and gives its contents to the player.
func remove_building(id: int) -> void:
	if machines.has(id):
		machines[id].input.move_all_to(player_inventory)
		machines[id].output.move_all_to(player_inventory)
	if belts.belts.has(id):
		belts.belts[id].move_all_to(player_inventory)
	buildings.remove(id)


## Null if the generator has no fuel.
func get_power_network(generator: MachineState) -> PowerSolver.Network:
	return _power.get_network(generator)


## Networks of generators with coal, as of the last tick.
func get_power_networks() -> Array[PowerSolver.Network]:
	return _power.get_networks()


## The network that would power a machine, or null if none reaches it.
func get_reachable_network(machine: MachineState) -> PowerSolver.Network:
	return _power.get_reachable_network(machine)


func to_dictionary() -> Dictionary:
	var saved: Dictionary = buildings.to_dictionary()
	var entries: Array[Dictionary] = []
	for machine: MachineState in machines.values():
		entries.append(machine.to_dictionary())
	saved["machines"] = entries
	var belt_entries: Array[Dictionary] = []
	for belt: BeltState in belts.belts.values():
		belt_entries.append(belt.to_dictionary())
	saved["belts"] = belt_entries
	saved["item_history"] = item_history.to_dictionary()
	saved["second_ticks"] = _second_ticks
	saved["player_inventory"] = player_inventory.to_dictionary()
	return saved


## Replaces everything with a saved state. If anything in `saved` is invalid,
## returns false and changes nothing.
func load_dictionary(saved: Dictionary) -> bool:
	var loaded := Simulation.new(world_data)
	if not loaded._read(saved):
		return false
	buildings.replace_with(loaded.buildings)
	for id: int in machines:
		machines[id].copy_from(loaded.machines[id])
	for id: int in belts.belts:
		belts.belts[id].copy_from(loaded.belts.belts[id])
	item_history = loaded.item_history
	_second_ticks = loaded._second_ticks
	player_inventory.copy_from(loaded.player_inventory)
	return true


## Machines and belts without a saved entry stay empty.
func _read(saved: Dictionary) -> bool:
	if not buildings.load_dictionary(saved):
		return false
	if not _read_states(saved.get("machines"), machines) or not _read_states(saved.get("belts"), belts.belts):
		return false
	var saved_ticks: Variant = saved.get("second_ticks")
	if not JsonValues.is_whole_number(saved_ticks) or saved_ticks < 0 or saved_ticks >= TICKS_PER_SECOND:
		return false
	_second_ticks = int(saved_ticks)
	return item_history.read(saved.get("item_history")) and player_inventory.read(saved.get("player_inventory"))


## `states` maps building IDs to MachineStates or BeltStates.
func _read_states(entries: Variant, states: Dictionary) -> bool:
	if not entries is Array:
		return false
	var seen: Dictionary[int, bool] = {}
	for entry: Variant in entries:
		if not entry is Dictionary or not JsonValues.is_whole_number(entry.get("id")):
			return false
		var id := int(entry["id"])
		if seen.has(id) or not states.has(id) or not states[id].read(entry):
			return false
		seen[id] = true
	return true


func _record_items(machine: MachineState) -> void:
	for item_id: StringName in machine.consumes:
		item_history.record(get_used_key(item_id), machine.consumes[item_id])
	for item_id: StringName in machine.produces:
		item_history.record(get_made_key(item_id), machine.produces[item_id])


func _on_building_added(building: PlacedBuilding) -> void:
	_power.invalidate()
	belts.invalidate()
	if building.definition.is_belt():
		belts.belts[building.id] = BeltState.new(building)
	if building.definition.holds_items():
		var deposit: DepositDefinition = world_data.get_deposit_under(building.get_footprint())
		machines[building.id] = MachineState.new(building, deposit)


func _on_building_removed(building: PlacedBuilding) -> void:
	_power.invalidate()
	belts.invalidate()
	machines.erase(building.id)
	belts.belts.erase(building.id)


func _on_building_rotated(_building: PlacedBuilding) -> void:
	belts.invalidate()
