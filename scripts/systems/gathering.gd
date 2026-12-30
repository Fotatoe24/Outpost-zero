class_name Gathering
extends RefCounted
## The player gathering by hand, from the nearest tree, rock or scrap pile, or
## else from a deposit. Also searches ruins, and dismantles or repairs props.

signal ruin_searched(ruin: RuinData.Ruin)
signal prop_dismantled(prop: PropData.Prop)
signal prop_repaired(prop: PropData.Prop)

const NO_TILE := Vector2i(-1, -1)

## What would be gathered now, or NO_TILE if nothing is in reach.
var target: Vector2i = NO_TILE
## Ticks spent on the current item, and ticks it takes. Being faster than normal
## counts each tick for more.
var progress: float = 0.0
var duration: int = 1
## Compared to normal, without tools.
var speed: float = 1.0
## What the player ate makes that faster, too.
var boost: float = 1.0
## Whether something was being gathered in the last tick.
var is_busy: bool = false

var world_data: WorldData
## Tells which items the player lacks for a cost. Set by the simulation.
var get_missing_items: Callable

var _gatherables: GatherableData
var _buildings: BuildingData
var _inventory: Inventory
var _ruins: RuinData
var _props: PropData
var _gear: Gear
## Ticks to search a ruin.
var _search_duration: int


func _init(
	gatherables: GatherableData, p_world_data: WorldData, buildings: BuildingData, inventory: Inventory,
	ruins: RuinData, props: PropData, gear: Gear, search_seconds: float
) -> void:
	_gatherables = gatherables
	world_data = p_world_data
	_buildings = buildings
	_inventory = inventory
	_ruins = ruins
	_props = props
	_gear = gear
	_search_duration = maxi(1, roundi(search_seconds * Simulation.TICKS_PER_SECOND))


## `position` is in grid units and `reach` in tiles. Returns the item that was
## gathered in this tick, or an empty name.
func tick(position: Vector2, reach: float, is_active: bool) -> StringName:
	# While gathering, the target stays the same until it is empty or too far.
	var is_target_kept: bool = is_active and progress > 0.0 and _can_gather(target, position, reach)
	if not is_target_kept:
		progress = 0.0
		target = _find_target(position, reach)
	is_busy = is_active and target != NO_TILE and not lacks_parts()
	if not is_busy:
		progress = 0.0
		return &""
	if _ruins.can_search(target):
		duration = _search_duration
		progress += 1.0
		if progress >= duration:
			progress = 0.0
			ruin_searched.emit(_ruins.get_at(target))
		return &""
	var prop: PropData.Prop = _props.get_at(target)
	if prop != null:
		duration = maxi(1, roundi(prop.definition.seconds * Simulation.TICKS_PER_SECOND))
		progress += get_target_speed()
		if progress >= duration:
			progress = 0.0
			if prop.definition.can_be_repaired():
				prop_repaired.emit(prop)
			else:
				_gear.use_tool(prop.definition.tool)
				prop_dismantled.emit(prop)
			# It is gone now.
			target = _find_target(position, reach)
			is_busy = target != NO_TILE and not lacks_parts()
		return &""
	var gatherable: GatherableData.Gatherable = _gatherables.get_at(target)
	var deposit: DepositDefinition = world_data.get_deposit_under(Rect2i(target, Vector2i.ONE))
	var seconds: float = gatherable.definition.seconds_per_item if gatherable != null else deposit.hand_seconds
	duration = maxi(1, roundi(seconds * Simulation.TICKS_PER_SECOND))
	progress += get_target_speed()
	if progress < duration:
		return &""
	progress -= duration
	_gear.use_tool(get_target_definition(target).tool)
	var item_id: StringName = gatherable.definition.item_id if gatherable != null else deposit.item_id
	_inventory.add(item_id, 1)
	if gatherable != null:
		_gatherables.take(gatherable)
	return item_id


## Null if the target isn't a ruin.
func get_target_ruin() -> RuinData.Ruin:
	return _ruins.get_at(target)


## Null if the target isn't a prop.
func get_target_prop() -> PropData.Prop:
	return _props.get_at(target)


## Whether the target is something to repair, for which the player lacks items.
func lacks_parts() -> bool:
	var prop: PropData.Prop = get_target_prop()
	return prop != null and prop.definition.can_be_repaired() and not get_missing_items.call(prop.definition.repair_cost).is_empty()


## How fast the target is gathered, compared to normal. Searching a ruin and
## repairing are never faster.
func get_target_speed() -> float:
	if get_target_ruin() != null or (get_target_prop() != null and get_target_prop().definition.can_be_repaired()):
		return 1.0
	return speed * boost * _gear.get_tool_speed(get_target_definition(target).tool)


## All tiles of the target.
func get_target_footprint() -> Rect2i:
	if get_target_ruin() != null:
		return get_target_ruin().get_footprint()
	if get_target_prop() != null:
		return get_target_prop().get_footprint()
	return Rect2i(target, Vector2i.ONE)


## How what is on a tile looks when it is gathered. Null if nothing is there.
func get_target_definition(tile: Vector2i) -> GatherTargetDefinition:
	var ruin: RuinData.Ruin = _ruins.get_at(tile)
	if ruin != null:
		return ruin.definition
	if _props.get_at(tile) != null:
		return _props.get_at(tile).definition
	var gatherable: GatherableData.Gatherable = _gatherables.get_at(tile)
	if gatherable != null:
		return gatherable.definition
	return world_data.get_deposit_under(Rect2i(tile, Vector2i.ONE))


func reset() -> void:
	is_busy = false
	progress = 0.0
	target = NO_TILE


func _can_gather(tile: Vector2i, position: Vector2, reach: float) -> bool:
	# The distance comes last because it is the slowest to check.
	if not _is_object(tile) and not _is_open_deposit(tile):
		return false
	return Grid.get_distance(position, Rect2i(tile, Vector2i.ONE)) <= reach


## Whether there is something on a tile, rather than in the ground.
func _is_object(tile: Vector2i) -> bool:
	return _gatherables.is_blocked(tile) or _ruins.can_search(tile) or _props.get_at(tile) != null


func _is_open_deposit(tile: Vector2i) -> bool:
	if not world_data.has_tile(tile):
		return false
	return world_data.get_deposit_index(tile) >= 0 and _buildings.get_at(tile) == null


func _find_target(position: Vector2, reach: float) -> Vector2i:
	var best: Vector2i = NO_TILE
	var best_distance: float = INF
	var is_best_deposit: bool = true
	var from := Vector2i((position - Vector2(reach, reach)).floor())
	var to := Vector2i((position + Vector2(reach, reach)).floor())
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(from, to - from + Vector2i.ONE)):
		if not _can_gather(tile, position, reach):
			continue
		var is_deposit: bool = not _is_object(tile)
		var distance: float = position.distance_squared_to(Vector2(tile) + Vector2(0.5, 0.5))
		var is_better: bool = distance < best_distance
		if is_deposit != is_best_deposit:
			is_better = is_best_deposit
		if is_better:
			best = tile
			best_distance = distance
			is_best_deposit = is_deposit
	return best
