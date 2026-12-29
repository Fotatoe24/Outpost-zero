class_name Simulation
extends RefCounted
## The whole game: terrain, gatherables, buildings, machines, belts and the
## player's items.
## Advances only through tick(), and knows nothing about scenes or chunks.

const TICKS_PER_SECOND := 10
## Size of the player when standing on a tile, in tiles.
const PLAYER_RADIUS := 0.3

var world_data: WorldData
var buildings := BuildingData.new()
## Building ID -> state, in ID order. Conveyors have none.
var machines: Dictionary[int, MachineState] = {}
var belts := BeltSystem.new(buildings, machines)
var player_inventory := Inventory.new()
var player_settings: PlayerSettings = load("res://data/player.tres")
var gatherables: GatherableData
var gathering: Gathering

## Set by the player: grid position, and whether the gather key is held.
var player_position: Vector2 = Vector2(WorldData.START_TILE) + Vector2(0.5, 0.5)
var is_gathering: bool = false
## For testing. New buildings cost nothing, and refund nothing when removed.
var free_building: bool = false

var _power := PowerSolver.new()
## Ticks done in the current game second.
var _second_ticks: int = 0


func _init(p_world_data: WorldData) -> void:
	world_data = p_world_data
	gatherables = GatherableData.new(world_data)
	gathering = Gathering.new(gatherables, world_data, buildings, player_inventory)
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
			elif machine.definition.power_use_kw > 0:
				consumers.append(machine)
	_power.solve(generators, consumers)
	for machine: MachineState in machines.values():
		if not machine.is_storage():
			machine.tick()
	belts.tick()
	gathering.tick(player_position, player_settings.gather_reach, is_gathering)
	gatherables.tick(buildings, _is_player_on)
	_second_ticks += 1
	if _second_ticks == TICKS_PER_SECOND:
		_second_ticks = 0
		for machine: MachineState in machines.values():
			if not machine.is_storage():
				machine.history.finish_second()


## Whether a building fits, leaving its cost aside. Drills must stand entirely on
## one type of deposit.
func can_place(definition: BuildingDefinition, tile: Vector2i) -> bool:
	if not buildings.can_place(definition, tile):
		return false
	for covered: Vector2i in Grid.get_footprint_tiles(Rect2i(tile, definition.footprint)):
		if gatherables.is_blocked(covered):
			return false
	return not definition.is_drill() or world_data.get_deposit_under(Rect2i(tile, definition.footprint)) != null


## Item ID -> amount the player still needs for a building.
func get_missing_items(definition: BuildingDefinition) -> Dictionary[StringName, int]:
	var missing: Dictionary[StringName, int] = {}
	if not free_building:
		for item_id: StringName in definition.cost:
			var amount: int = definition.cost[item_id] - player_inventory.get_count(item_id)
			if amount > 0:
				missing[item_id] = amount
	return missing


## Pays for and places a building. Returns null, and takes nothing, if it doesn't
## fit or the player can't afford it.
func place_building(definition: BuildingDefinition, tile: Vector2i, rotation: int) -> PlacedBuilding:
	if not can_place(definition, tile) or not get_missing_items(definition).is_empty():
		return null
	if not free_building:
		for item_id: StringName in definition.cost:
			player_inventory.remove(item_id, definition.cost[item_id])
	return buildings.place(definition, tile, rotation, free_building)


## Whether something solid is on a tile.
func is_solid(tile: Vector2i) -> bool:
	var building: PlacedBuilding = buildings.get_at(tile)
	return gatherables.is_blocked(tile) or (building != null and building.definition.solid)


## Removes a building. The player gets its contents, and its cost if it was paid.
func remove_building(id: int) -> void:
	var building: PlacedBuilding = buildings.get_by_id(id)
	if not building.is_free:
		for item_id: StringName in building.definition.cost:
			player_inventory.add(item_id, building.definition.cost[item_id])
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
	saved["second_ticks"] = _second_ticks
	saved["gatherables"] = gatherables.to_array()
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
	_second_ticks = loaded._second_ticks
	gatherables.copy_from(loaded.gatherables)
	gathering.reset()
	player_inventory.copy_from(loaded.player_inventory)
	return true


## Machines and belts without a saved entry stay empty.
func _read(saved: Dictionary) -> bool:
	# Read before the buildings, which clear the tiles they stand on.
	if not gatherables.read(saved.get("gatherables")) or not buildings.load_dictionary(saved):
		return false
	if not _read_states(saved.get("machines"), machines) or not _read_states(saved.get("belts"), belts.belts):
		return false
	var saved_ticks: Variant = saved.get("second_ticks")
	if not JsonValues.is_whole_number(saved_ticks) or saved_ticks < 0 or saved_ticks >= TICKS_PER_SECOND:
		return false
	_second_ticks = int(saved_ticks)
	return player_inventory.read(saved.get("player_inventory"))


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


func _is_player_on(tile: Vector2i) -> bool:
	return Grid.get_distance(player_position, Rect2i(tile, Vector2i.ONE)) < PLAYER_RADIUS


func _on_building_added(building: PlacedBuilding) -> void:
	for tile: Vector2i in Grid.get_footprint_tiles(building.get_footprint()):
		gatherables.clear(tile)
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
