class_name Simulation
extends RefCounted
## The whole factory: terrain, buildings, machines and the player's items.
## Advances only through tick(), and knows nothing about scenes or chunks.

const TICKS_PER_SECOND := 10

var world_data: WorldData
var buildings := BuildingData.new()
## Building ID -> state, in ID order. Conveyors have none.
var machines: Dictionary[int, MachineState] = {}
var player_inventory := Inventory.new()
var player_settings: PlayerSettings = load("res://data/player.tres")

var _power := PowerSolver.new()


func _init(p_world_data: WorldData) -> void:
	world_data = p_world_data
	buildings.building_added.connect(_on_building_added)
	buildings.building_removed.connect(_on_building_removed)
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
		if machine.status == MachineState.Status.WORKING:
			machine.advance()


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
	buildings.remove(id)


## Null if the generator has no fuel.
func get_power_network(generator: MachineState) -> PowerSolver.Network:
	return _power.get_network(generator)


func to_dictionary() -> Dictionary:
	var saved: Dictionary = buildings.to_dictionary()
	var entries: Array[Dictionary] = []
	for machine: MachineState in machines.values():
		entries.append(machine.to_dictionary())
	saved["machines"] = entries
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
	player_inventory.copy_from(loaded.player_inventory)
	return true


## Machines without a saved entry stay empty.
func _read(saved: Dictionary) -> bool:
	if not buildings.load_dictionary(saved) or not saved.get("machines") is Array:
		return false
	for entry: Variant in saved["machines"]:
		if not entry is Dictionary or not JsonValues.is_whole_number(entry.get("id")):
			return false
		var id := int(entry["id"])
		if not machines.has(id) or not machines[id].read(entry):
			return false
	return player_inventory.read(saved.get("player_inventory"))


func _on_building_added(building: PlacedBuilding) -> void:
	_power.invalidate()
	if building.definition.holds_items():
		var deposit: DepositDefinition = world_data.get_deposit_under(building.get_footprint())
		machines[building.id] = MachineState.new(building, deposit)


func _on_building_removed(building: PlacedBuilding) -> void:
	_power.invalidate()
	machines.erase(building.id)
