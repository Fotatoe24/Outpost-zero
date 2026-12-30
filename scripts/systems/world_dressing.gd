class_name WorldDressing
extends RefCounted
## What people left behind in a generated world: roads, railways, pylons, yards,
## houses and everything beside the roads. All of it is planned once, from the
## seed and what the world already has. Solid things always have free tiles all
## around them, so they can't close a way. Only fences touch, and yards have a
## gate.

## What lies flat on the ground, on top of roads. World chunks hold these numbers.
enum Detail {
	LINE_X, LINE_Y, CROSSING_X, CROSSING_Y, RAIL_X, RAIL_Y, RAIL_X_BROKEN, RAIL_Y_BROKEN,
	OIL, PUDDLE, RUBBLE, WEEDS, TRACKS_X, TRACKS_Y,
	RADIATION, RADIATION_SPECKS,
}

## What is known about a tile, as bits.
const TAKEN := 1
const NEAR := 2
## Nothing solid may stand here.
const KEPT := 4
const ROAD := 8
const RAIL := 16
const ROADSIDE := 32
const YARD := 64
## A patch or ruin, where no road can be.
const BLOCKED := 128

## Neighbors in the order of their bits: 1, 2, 4 and 8.
const SIDES := Grid.DIRECTIONS
## Around the middle line of a road.
const HALF_ROAD := 1
## A road that turns goes at least this far to the side, and then straight on.
const SHORTEST_TURN := 8
const STRAIGHT_AFTER_TURN := 24
## Between two roads beside each other.
const ROAD_GAP := 4
## Where a road can turn, before what is in its way.
const TURN_PLACES: Array[int] = [0, 4, 8, 12, 16]
## How far to the side the way from a ruin to a road can go.
const LINK_SHIFTS: Array[int] = [0, 1, -1, 8, -8, 12, -12, 18, -18]
const TRIES := 30
const NO_PLACE := Vector2i(-1, -1)
## Tries for each patch of radiation, and how far to the side of its middle a sign
## can stand.
const PATCH_TRIES := 150
const PLACE_TRIES := 200
const SIGN_SHIFT := 12
## Percentage of radiating tiles with more than specks.
const RADIATION_SHARE := 45


## A straight piece, 3 tiles wide.
class Road:
	var area: Rect2i
	var is_x: bool
	## The middle tile of both ends, and of the width.
	var from: int
	var to: int
	var across: int


var roads: Array[Road] = []
## One tile wide.
var railways: Array[Rect2i] = []
var yards: Array[Rect2i] = []
## First tile -> index into PropCatalog, and variant: 1 for turned ones, or how
## damaged a fence is.
var props: Dictionary[Vector2i, Vector2i] = {}
var houses: Array[Vector2i] = []
## Hospitals, labs and so on.
var places: Dictionary[Vector2i, RuinDefinition] = {}
## Areas of ground that radiate.
var radiation: Array[Rect2i] = []

var _settings: DressingSettings
var _place_settings: PlaceSettings
var _size: Vector2i
var _start: Vector2i
var _marks := PackedByteArray()
var _details: Dictionary[Vector2i, Detail] = {}
## What roads go around.
var _obstacles: Array[Rect2i] = []
var _places: Array[Rect2i] = []
var _random := RandomNumberGenerator.new()
var _salt: int
var _ash_index: int


func _init(world: GeneratedWorld, ash_index: int) -> void:
	_settings = load("res://data/dressing.tres")
	_place_settings = load("res://data/places.tres")
	_size = world.size
	_start = world.start_tile
	_ash_index = ash_index
	_marks.resize(_size.x * _size.y)
	# Its own numbers, so that patches and ruins are the same without it.
	_random.seed = world.world_seed * 3266489917 + 668265263
	_salt = _random.randi_range(0, 1 << 24)
	var start := Rect2i(_start, Vector2i.ONE)
	for patch: Rect2i in world.patches:
		_places.append(patch)
		_obstacles.append(patch.grow(2))
	for tile: Vector2i in world.ruins:
		_places.append(Rect2i(tile, world.ruins[tile].footprint))
		_obstacles.append(_places.back().grow(1))
	_obstacles.append(start.grow(_settings.start_road_distance.x - HALF_ROAD - 1))
	for place: Rect2i in _places:
		_mark(place.grow(_settings.place_clearance), KEPT)
		_mark(place, BLOCKED)
	_mark(start.grow(_settings.start_clearance), KEPT)
	_plan_long_roads()
	_link_ruins(world)
	_plan_railways()
	_plan_junctions()
	_plan_pylons()
	_plan_yards()
	_plan_houses()
	_plan_roadsides()
	# Last, so that everything else is the same with it.
	if world.generator >= WorldData.DANGEROUS:
		_plan_places(world)
		_plan_pumps()
		_plan_radiation(world)


## Whether plants can grow on a tile.
func is_overgrown(tile: Vector2i) -> bool:
	return _marks[tile.y * _size.x + tile.x] & (TAKEN | NEAR | ROAD | RAIL | YARD) == 0


## Whether a road was built here, even if the tile is gone now.
func was_road(tile: Vector2i) -> bool:
	return _get_marks(tile) & ROAD != 0


func has_railway(tile: Vector2i) -> bool:
	return _get_marks(tile) & RAIL != 0


## Fills what lies on the ground of one chunk. `regions` has one index into
## RegionCatalog per tile of `around`, which is the chunk and one tile more on
## each side.
func pave(chunk: GeneratedWorld.Chunk, around: Rect2i, regions: PackedByteArray) -> void:
	var width: int = around.size.x
	var has_road := PackedByteArray()
	has_road.resize(regions.size())
	for index: int in regions.size():
		var tile: Vector2i = around.position + Vector2i(index % width, index / width)
		if _get_marks(tile) & ROAD != 0:
			has_road[index] = int(_get_road_damage(tile, regions[index]) < 3)
	for y: int in range(1, width - 1):
		for x: int in range(1, width - 1):
			var index: int = y * width + x
			var tile: Vector2i = around.position + Vector2i(x, y)
			var marks: int = _marks[tile.y * _size.x + tile.x]
			var is_ash: bool = regions[index] == _ash_index
			if has_road[index] == 1:
				var mask: int = has_road[index + 1] + 2 * has_road[index + width] + 4 * has_road[index - 1] + 8 * has_road[index - width]
				chunk.roads[tile] = 16 * _get_road_damage(tile, regions[index]) + mask
			if marks & (ROAD | RAIL | ROADSIDE | YARD) != 0 and marks & (TAKEN | BLOCKED) == 0:
				var detail: int = _get_detail(tile, marks, has_road[index] == 1, is_ash)
				if detail >= 0 and not chunk.gatherables.has(tile):
					chunk.details[tile] = detail
	for patch: Rect2i in radiation:
		for tile: Vector2i in Grid.get_footprint_tiles(patch.intersection(around.grow(-1))):
			if GeneratedWorld.is_in_patch(patch, tile):
				var is_strong: bool = Grid.hash_tile(tile, _salt + 2) % 100 < RADIATION_SHARE
				chunk.details[tile] = Detail.RADIATION if is_strong else Detail.RADIATION_SPECKS


## 0 to 2, or 3 where nothing is left.
func _get_road_damage(tile: Vector2i, region: int) -> int:
	var shares: Vector3i = _settings.road_damage_in_ash if region == _ash_index else _settings.road_damage
	return _pick(Grid.hash_tile(tile, _salt) % 100, [shares.z, shares.y, shares.x], [3, 2, 1], 0)


## The first of `values` whose share of 100 contains the roll.
func _pick(roll: int, shares: Array[int], values: Array[int], otherwise: int) -> int:
	for index: int in shares.size():
		roll -= shares[index]
		if roll < 0:
			return values[index]
	return otherwise


func _get_detail(tile: Vector2i, marks: int, is_on_road: bool, is_ash: bool) -> int:
	var planned: int = _details.get(tile, -1)
	var roll: int = Grid.hash_tile(tile, _salt + 1) % 100
	if marks & RAIL != 0:
		var shares: Vector2i = _settings.rail_damage_in_ash if is_ash else _settings.rail_damage
		var broken: int = Detail.RAIL_X_BROKEN if planned == Detail.RAIL_X else Detail.RAIL_Y_BROKEN
		return _pick(roll, [shares.y, shares.x], [-1, broken], planned)
	# Paint goes with the road under it.
	if planned >= Detail.TRACKS_X or planned >= 0 and is_on_road:
		return planned
	var decals: Array[int] = _settings.roadside_decals_in_ash if is_ash else _settings.roadside_decals
	if marks & YARD != 0:
		decals = _settings.yard_decals
	elif marks & ROAD != 0:
		decals = _settings.road_decals_in_ash if is_ash else _settings.road_decals
	return _pick(roll, decals, [Detail.OIL, Detail.PUDDLE, Detail.RUBBLE, Detail.WEEDS], -1)


## One passes near the start. Two cross it, and one runs beside it.
func _plan_long_roads() -> void:
	var distances: Array[int] = []
	for distance: int in range(_settings.start_road_distance.x, _settings.start_road_distance.y + 1):
		distances.append_array([distance, -distance])
	_shuffle(distances)
	var is_first_x: bool = _random.randf() < 0.5
	var half: int = _settings.start_road_distance.y + 4
	var first: int = distances[0]
	for is_x: bool in [is_first_x, not is_first_x]:
		var middle: int = _along(_start, is_x)
		var open: Array = distances.filter(func(distance: int) -> bool:
			return _is_open(is_x, middle - half, middle + half, _across(_start, is_x) + distance))
		if not open.is_empty():
			is_first_x = is_x
			first = open[0]
			break
	_plan_long_road(is_first_x, _across(_start, is_first_x) + first, _along(_start, is_first_x), half)
	var beside: Vector2 = _settings.road_places[_random.randi_range(0, _settings.road_places.size() - 1)]
	_plan_other_road(is_first_x, beside)
	for place: Vector2 in _settings.road_places:
		_plan_other_road(not is_first_x, place)


func _plan_other_road(is_x: bool, place: Vector2) -> void:
	var width: int = _across(_size, is_x)
	var length: int = _along(_size, is_x)
	var half: int = 12
	var across: int = 0
	var middle: int = 0
	for attempt: int in TRIES:
		across = roundi(_random.randf_range(place.x, place.y) * width)
		middle = _random.randi_range(length / 4, length * 3 / 4)
		if _is_open(is_x, middle - half, middle + half, across):
			break
	_plan_long_road(is_x, across, middle, half)


## From the middle to both edges of the map.
func _plan_long_road(is_x: bool, across: int, middle: int, half: int) -> void:
	_add_road(is_x, middle - half, middle + half, across)
	_extend_road(is_x, across, middle + half, 1)
	_extend_road(is_x, across, middle - half, -1)


## Straight on for a while, then a bit to the side, around whatever is in the way.
func _extend_road(is_x: bool, base: int, from: int, direction: int) -> void:
	var last: int = _along(_size, is_x) - 1 if direction > 0 else 0
	var across: int = base
	var at: int = from
	while at != last:
		var wanted: int = at + direction * _random.randi_range(_settings.road_leg.x, _settings.road_leg.y)
		wanted = clampi(wanted, 0, _along(_size, is_x) - 1)
		var reached: int = _get_reach(is_x, at, wanted, across, direction)
		if reached == last:
			_add_road(is_x, at, last, across)
			return
		var wish: int = base + _random.randi_range(-_settings.road_wander, _settings.road_wander)
		var turn: Vector2i = _find_turn(is_x, at, reached, direction, across, wish)
		if turn != NO_PLACE:
			_add_road(is_x, at, turn.x, across)
			_add_road(not is_x, across, turn.y, turn.x)
			at = turn.x
			across = turn.y
		else:
			# Nothing is in the way, or there is no way around, which leaves a gap.
			var next: int = reached if reached == wanted else clampi(reached + direction * STRAIGHT_AFTER_TURN, 0, _along(_size, is_x) - 1)
			_add_road(is_x, at, next, across)
			at = next


## How far a road can go on.
func _get_reach(is_x: bool, from: int, to: int, across: int, direction: int) -> int:
	var band: Rect2i = _get_area(is_x, from, to, across)
	var reach: int = to
	for obstacle: Rect2i in _get_obstacles(is_x, across):
		if obstacle.intersects(band):
			if direction > 0:
				reach = mini(reach, _along(obstacle.position, is_x) - 2)
			else:
				reach = maxi(reach, _along(obstacle.end, is_x) + 1)
	return maxi(reach, from) if direction > 0 else mini(reach, from)


## Where to turn, and how far to the side, as near to `wish` as possible.
func _find_turn(is_x: bool, from: int, reached: int, direction: int, across: int, wish: int) -> Vector2i:
	var width: int = _across(_size, is_x)
	var length: int = _along(_size, is_x)
	for offset: int in range(0, 3 * _settings.road_wander, 2):
		for side: int in [wish + offset, wish - offset]:
			if absi(side - across) < SHORTEST_TURN or side < 6 or side > width - 7:
				continue
			for back: int in TURN_PLACES:
				var at: int = reached - direction * back
				if (at - from) * direction < SHORTEST_TURN:
					break
				var ahead: int = clampi(at + direction * STRAIGHT_AFTER_TURN, 0, length - 1)
				if _is_open(not is_x, across, side, at) and _is_open(is_x, at, ahead, side):
					return Vector2i(at, side)
	return NO_PLACE


## From every ruin that no road passes, straight to the nearest one, or around one
## corner.
func _link_ruins(world: GeneratedWorld) -> void:
	var waiting: Array[Rect2i] = []
	for tile: Vector2i in world.ruins:
		waiting.append(Rect2i(tile, world.ruins[tile].footprint))
	# Those that are near first, because others can then join their roads.
	var order: Array[Vector2i] = []
	for index: int in waiting.size():
		var nearest: int = _size.x
		for road: Road in roads:
			nearest = mini(nearest, PathFinder.get_gap(waiting[index], road.area))
		order.append(Vector2i(nearest, index))
	order.sort()
	for entry: Vector2i in order:
		_link_ruin(waiting[entry.y])


func _link_ruin(ruin: Rect2i) -> void:
	# Length, road, and shift, which sort by length.
	var options: Array[Vector3i] = []
	for index: int in roads.size():
		var road: Road = roads[index]
		if PathFinder.get_gap(ruin, road.area) <= ROAD_GAP:
			return
		var length: int = absi(_get_link_start(ruin, road) - road.across)
		var along: int = _along(ruin.get_center(), road.is_x)
		if length > _settings.longest_link:
			continue
		for shift: int in LINK_SHIFTS:
			if along + shift >= road.from + SHORTEST_TURN and along + shift <= road.to - SHORTEST_TURN:
				options.append(Vector3i(length + absi(shift), index, shift))
	options.sort()
	for option: Vector3i in options:
		var road: Road = roads[option.y]
		var from: int = _get_link_start(ruin, road)
		var along: int = _along(ruin.get_center(), road.is_x)
		var turned: int = along + option.z
		var has_turn: bool = absi(option.z) >= SHORTEST_TURN
		if has_turn and (absi(from - road.across) < SHORTEST_TURN or not _is_open(road.is_x, along, turned, from)):
			continue
		if _is_open(not road.is_x, from, road.across, turned):
			if has_turn:
				_add_road(road.is_x, along, turned, from)
			_add_road(not road.is_x, from, road.across, turned)
			return


## The middle of the end of a road beside a ruin, on the side of another road.
func _get_link_start(ruin: Rect2i, road: Road) -> int:
	if _across(ruin.position, road.is_x) > road.across:
		return _across(ruin.position, road.is_x) - 3
	return _across(ruin.end, road.is_x) + 2


func _add_road(is_x: bool, from: int, to: int, across: int) -> void:
	var road := Road.new()
	road.is_x = is_x
	road.from = mini(from, to)
	road.to = maxi(from, to)
	road.across = across
	road.area = _get_area(is_x, from, to, across).intersection(Rect2i(Vector2i.ZERO, _size))
	roads.append(road)
	_mark(road.area.grow(2), ROADSIDE)
	for tile: Vector2i in Grid.get_footprint_tiles(road.area):
		var index: int = tile.y * _size.x + tile.x
		if _marks[index] & BLOCKED == 0:
			_marks[index] |= ROAD


## Crossings where roads meet, and a line on the middle of the rest.
func _plan_junctions() -> void:
	var without_line: Dictionary[Vector2i, bool] = {}
	var centers: Dictionary[Vector2i, bool] = {}
	for road: Road in roads:
		for other: Road in roads:
			if road.is_x and not other.is_x:
				var shared: Rect2i = road.area.intersection(other.area)
				if shared.size == Vector2i(3, 3):
					centers[shared.get_center()] = true
	for center: Vector2i in centers:
		for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(center, Vector2i.ONE).grow(1)):
			without_line[tile] = true
		var arms: Array[Vector2i] = []
		for side: Vector2i in SIDES:
			if was_road(center + side * 2) and was_road(center + side * 4):
				arms.append(side)
		if arms.size() < 3:
			continue
		_mark(Rect2i(center, Vector2i.ONE).grow(4), KEPT)
		for side: Vector2i in arms:
			var across := Vector2i(side.y, side.x)
			var tiles: Array[Vector2i] = [center + side * 2 - across, center + side * 2, center + side * 2 + across]
			if tiles.all(func(tile: Vector2i) -> bool: return was_road(tile) and not without_line.has(tile)):
				for tile: Vector2i in tiles:
					_add_detail(tile, Detail.CROSSING_X if side.x != 0 else Detail.CROSSING_Y)
	for road: Road in roads:
		for along: int in range(road.from, road.to + 1):
			var tile: Vector2i = _get_tile(road.is_x, along, road.across)
			if was_road(tile) and not without_line.has(tile):
				_add_detail(tile, Detail.LINE_X if road.is_x else Detail.LINE_Y)


## Straight across the whole map, where the fewest things are in the way.
func _plan_railways() -> void:
	var is_x: bool = _random.randf() < 0.5
	for index: int in _random.randi_range(_settings.railway_count.x, _settings.railway_count.y):
		var width: int = _across(_size, is_x)
		var best: int = 0
		var fewest: int = _size.x
		var places: Array[int] = []
		for across: int in range(width / 8, width * 7 / 8):
			if absi(across - _across(_start, is_x)) >= _settings.railway_start_distance:
				places.append(across)
		_shuffle(places)
		for across: int in places:
			var track: Rect2i = _get_area(is_x, 0, _along(_size, is_x) - 1, across, 0)
			var count: int = 0
			for place: Rect2i in _places:
				count += int(place.grow(1).intersects(track))
			for road: Road in roads:
				if road.is_x == is_x:
					count += int(road.area.grow(2).intersects(track))
			if count < fewest:
				fewest = count
				best = across
			if count == 0:
				break
		var railway: Rect2i = _get_area(is_x, 0, _along(_size, is_x) - 1, best, 0).intersection(Rect2i(Vector2i.ZERO, _size))
		railways.append(railway)
		_mark(railway.grow(1), KEPT)
		for tile: Vector2i in Grid.get_footprint_tiles(railway):
			if _get_marks(tile) & BLOCKED == 0:
				_mark(Rect2i(tile, Vector2i.ONE), RAIL)
				_add_detail(tile, Detail.RAIL_X if is_x else Detail.RAIL_Y)
		is_x = not is_x


## The first one on a tile stays.
func _add_detail(tile: Vector2i, detail: Detail) -> void:
	if not _details.has(tile):
		_details[tile] = detail


## By roads, with signs before those that radiate.
func _plan_places(world: GeneratedWorld) -> void:
	var settings: PlaceSettings = _place_settings
	for ruin: RuinDefinition in settings.ruins:
		var count: int = _random.randi_range(settings.count_per_ruin.x, settings.count_per_ruin.y)
		for attempt: int in PLACE_TRIES * count:
			if count == 0:
				break
			var area: Rect2i = _get_roadside(_get_random_road(), ruin.footprint, settings.ruin_road_distance, _random.randf() < 0.5)
			if not _can_stand(world, ruin, area):
				continue
			count -= 1
			places[area.position] = ruin
			_occupy(area)
			_mark(area.grow(_settings.place_clearance), KEPT)
			if ruin.radiation > 0.0:
				_plan_signs(area, ruin.radiation_reach)


func _can_stand(world: GeneratedWorld, ruin: RuinDefinition, area: Rect2i) -> bool:
	var settings: PlaceSettings = _place_settings
	var reach: int = ceili(ruin.radiation_reach)
	if not _is_inside(area.grow(reach + settings.sign_distance)):
		return false
	if Grid.get_distance(Vector2(_start), area) < settings.start_distance:
		return false
	if not _has_no_marks(area.grow(1), TAKEN | NEAR | KEPT | ROAD | RAIL | BLOCKED | YARD):
		return false
	for tile: Vector2i in places:
		if PathFinder.get_gap(Rect2i(tile, places[tile].footprint), area) < settings.ruin_gap:
			return false
	for tile: Vector2i in world.ruins:
		if PathFinder.get_gap(Rect2i(tile, world.ruins[tile].footprint), area) < settings.other_ruin_gap:
			return false
	for tile: Vector2i in houses:
		if PathFinder.get_gap(Rect2i(tile, _settings.house.footprint), area) < settings.other_ruin_gap:
			return false
	return world.patches.keys().all(func(patch: Rect2i) -> bool:
		return PathFinder.get_gap(patch, area) >= reach + settings.ruin_ore_distance)


func _plan_pumps() -> void:
	var settings: PlaceSettings = _place_settings
	var kind: int = PropCatalog.find_index(&"old_pump")
	var pumps: Array[Vector2i] = []
	var count: int = _random.randi_range(settings.pump_count.x, settings.pump_count.y)
	for attempt: int in PLACE_TRIES * count:
		if pumps.size() == count:
			return
		var tile: Vector2i = _get_roadside(_get_random_road(), Vector2i.ONE, settings.pump_road_distance, _random.randf() < 0.5).position
		if Grid.get_distance(Vector2(_start), Rect2i(tile, Vector2i.ONE)) < settings.start_distance or not _can_place(kind, 0, tile):
			continue
		if pumps.any(func(other: Vector2i) -> bool: return other.distance_to(tile) < settings.pump_gap):
			continue
		var is_in_radiation: bool = places.keys().any(func(place: Vector2i) -> bool:
			return PathFinder.get_gap(Rect2i(place, places[place].footprint), Rect2i(tile, Vector2i.ONE)) <= places[place].radiation_reach)
		if not is_in_radiation:
			pumps.append(tile)
			_place(kind, 0, tile)


## In the deep ash, half of them near a rich deposit, but never on it. Away from
## roads and ruins, with signs around them.
func _plan_radiation(world: GeneratedWorld) -> void:
	var settings: PlaceSettings = _place_settings
	var rich: Array[Rect2i] = []
	for patch: Rect2i in world.patches:
		if DepositCatalog.get_all()[world.patches[patch]].drill_speed > 1.0:
			rich.append(patch)
	var count: int = _random.randi_range(settings.patch_count.x, settings.patch_count.y)
	for attempt: int in PATCH_TRIES * count:
		if radiation.size() == count:
			return
		var side := Vector2i(
			_random.randi_range(settings.patch_side.x, settings.patch_side.y),
			_random.randi_range(settings.patch_side.x, settings.patch_side.y)
		)
		var area := Rect2i(Vector2i(_random.randi_range(0, _size.x - 1), _random.randi_range(0, _size.y - 1)), side)
		if attempt % 2 == 0 and not rich.is_empty():
			area = _get_area_beside(rich[_random.randi_range(0, rich.size() - 1)], side, settings.patch_ore_distance)
		if _can_radiate(world, area):
			radiation.append(area)
			_mark(area, KEPT)
			_plan_signs(area, settings.patch_reach)


## A random area at some distance from another one.
func _get_area_beside(other: Rect2i, side: Vector2i, distance: Vector2i) -> Rect2i:
	var gap: int = _random.randi_range(distance.x, distance.y)
	var direction: Vector2i = SIDES[_random.randi_range(0, SIDES.size() - 1)]
	var place: Vector2i = other.get_center() - side / 2
	if direction.x != 0:
		place.x = other.end.x + gap if direction.x > 0 else other.position.x - gap - side.x
	else:
		place.y = other.end.y + gap if direction.y > 0 else other.position.y - gap - side.y
	return Rect2i(place, side)


func _can_radiate(world: GeneratedWorld, area: Rect2i) -> bool:
	var settings: PlaceSettings = _place_settings
	if not _is_inside(area.grow(ceili(settings.patch_reach) + settings.sign_distance)):
		return false
	if area.get_center().distance_to(_start) < settings.patch_start_distance:
		return false
	if not _has_no_marks(area.grow(1), TAKEN | NEAR | ROAD | RAIL | BLOCKED):
		return false
	if radiation.any(func(other: Rect2i) -> bool: return PathFinder.get_gap(other, area) < settings.patch_gap):
		return false
	if world.patches.keys().any(func(patch: Rect2i) -> bool: return PathFinder.get_gap(patch, area) < settings.patch_ore_distance.x):
		return false
	for ruins: Dictionary[Vector2i, RuinDefinition] in [world.ruins, places]:
		for tile: Vector2i in ruins:
			if PathFinder.get_gap(Rect2i(tile, ruins[tile].footprint), area) < settings.patch_ruin_distance + ruins[tile].radiation_reach:
				return false
	return _is_deep_ash(world, area.get_center())


func _is_deep_ash(world: GeneratedWorld, center: Vector2i) -> bool:
	for step: Vector2i in Grid.get_footprint_tiles(Rect2i(-1, -1, 3, 3)):
		var tile: Vector2i = center + step * _place_settings.patch_depth
		if not world.has_tile(tile) or world._find_region(tile) != _ash_index:
			return false
	return true


## One on each side of something that radiates, just before that begins.
func _plan_signs(area: Rect2i, reach: float) -> void:
	var kind: int = PropCatalog.find_index(&"radiation_sign")
	var edge: Rect2i = area.grow(ceili(reach) + _place_settings.sign_distance)
	for side: Vector2i in SIDES:
		for index: int in 2 * SIGN_SHIFT + 1:
			# 0, 1, -1, 2, -2, ...
			var shift: int = (index + 1) / 2 * (1 if index % 2 == 1 else -1)
			var tile: Vector2i = area.get_center() + Vector2i(side.y, side.x) * shift
			if side.x != 0:
				tile.x = edge.end.x - 1 if side.x > 0 else edge.position.x
			else:
				tile.y = edge.end.y - 1 if side.y > 0 else edge.position.y
			if _can_place(kind, 0, tile):
				_place(kind, 0, tile)
				break


func _plan_pylons() -> void:
	var kind: int = PropCatalog.find_index(&"pylon")
	for index: int in _random.randi_range(_settings.pylon_line_count.x, _settings.pylon_line_count.y):
		var is_x: bool = _random.randf() < 0.5
		var best: Array[Vector2i] = []
		for attempt: int in TRIES:
			var across: int = _random.randi_range(10, _across(_size, is_x) - 12)
			var free: Array[Vector2i] = []
			for along: int in range(_random.randi_range(2, _settings.pylon_spacing), _along(_size, is_x) - 4, _settings.pylon_spacing):
				var tile: Vector2i = _get_tile(is_x, along, across)
				if _can_place(kind, 0, tile):
					free.append(tile)
			if free.size() > best.size():
				best = free
		for tile: Vector2i in best:
			_place(kind, 0, tile)


## Fenced land beside a road, with a gate towards it.
func _plan_yards() -> void:
	var kinds: Array[PropDefinition] = PropCatalog.get_all()
	var shares: Array[int] = []
	for kind: PropDefinition in kinds:
		shares.append(kind.yard_share)
	var count: int = _random.randi_range(_settings.yard_count.x, _settings.yard_count.y)
	for attempt: int in TRIES * count:
		if yards.size() == count:
			return
		var side := Vector2i(
			_random.randi_range(_settings.yard_side.x, _settings.yard_side.y),
			_random.randi_range(_settings.yard_side.x, _settings.yard_side.y)
		)
		var road: Road = _get_random_road()
		var is_after: bool = _random.randf() < 0.5
		var yard: Rect2i = _get_roadside(road, side, _settings.yard_distance, is_after)
		if not _is_inside(yard.grow(1)) or not _has_no_marks(yard.grow(1), TAKEN | NEAR | KEPT | ROAD | RAIL | BLOCKED):
			continue
		yards.append(yard)
		_fence(yard, road, is_after)
		for index: int in yard.get_area() / _settings.yard_tiles_per_prop:
			var kind: int = _choose(shares)
			var variant: int = int(kinds[kind].can_turn() and _random.randf() < 0.5)
			var tile := Vector2i(
				_random.randi_range(yard.position.x + 2, yard.end.x - 3), _random.randi_range(yard.position.y + 2, yard.end.y - 3)
			)
			if yard.grow(-2).encloses(Rect2i(tile, kinds[kind].get_footprint(variant == 1))) and _can_place(kind, variant, tile):
				_place(kind, variant, tile)


func _fence(yard: Rect2i, road: Road, is_after: bool) -> void:
	var kind: int = PropCatalog.find_index(&"wooden_fence" if _random.randf() < _settings.wooden_share else &"wire_fence")
	var middle: int = _along(yard.get_center(), road.is_x)
	var near_side: int = _across(yard.position, road.is_x) if is_after else _across(yard.end, road.is_x) - 1
	var gate_start: int = middle - _settings.yard_gate / 2
	var gate: Rect2i = _get_area(road.is_x, gate_start, gate_start + _settings.yard_gate - 1, near_side, 0)
	_mark(yard, YARD)
	_mark(gate.grow(1), KEPT)
	for tile: Vector2i in Grid.get_footprint_tiles(yard):
		if yard.grow(-1).has_point(tile) or gate.has_point(tile):
			continue
		var variant: int = _pick(_random.randi_range(0, 99), [_settings.fence_damage.y, _settings.fence_damage.x], [-1, 1], 0)
		if variant >= 0:
			_place(kind, variant, tile)
	# Tracks from the road into the yard.
	var step: int = 1 if is_after else -1
	for index: int in range(HALF_ROAD + 1, _settings.yard_distance + HALF_ROAD + 4):
		var tile: Vector2i = _get_tile(road.is_x, middle, road.across + step * index)
		if _get_marks(tile) & (ROAD | RAIL) == 0:
			_add_detail(tile, Detail.TRACKS_Y if road.is_x else Detail.TRACKS_X)
			_mark(Rect2i(tile, Vector2i.ONE), ROADSIDE)


func _plan_houses() -> void:
	var side: Vector2i = _settings.house.footprint
	var count: int = _random.randi_range(_settings.house_group_count.x, _settings.house_group_count.y)
	for attempt: int in TRIES * count:
		if count == 0:
			return
		var road: Road = _get_random_road()
		var is_after: bool = _random.randf() < 0.5
		var first: Rect2i = _get_roadside(road, side, _settings.house_distance, is_after)
		var step: Vector2i = (Vector2i.RIGHT if road.is_x else Vector2i.DOWN) * (_settings.house_gap + 2)
		var free: Array[Vector2i] = []
		for index: int in _random.randi_range(_settings.houses_per_group.x, _settings.houses_per_group.y):
			var area := Rect2i(first.position + step * index, side)
			if _along(area.end, road.is_x) <= road.to and _is_inside(area) and _has_no_marks(area.grow(1), TAKEN | NEAR | KEPT | ROAD | RAIL | BLOCKED):
				free.append(area.position)
		if free.size() < _settings.houses_per_group.x:
			continue
		count -= 1
		for tile: Vector2i in free:
			houses.append(tile)
			_occupy(Rect2i(tile, side))
			# So that nothing stands in front of it.
			_mark(Rect2i(tile, side).grow(_settings.place_clearance), KEPT)


func _plan_roadsides() -> void:
	var beside: Array[int] = []
	var on_road: Array[int] = []
	for kind: PropDefinition in PropCatalog.get_all():
		beside.append(kind.roadside_share)
		on_road.append(kind.on_road_share)
	var lamp: int = PropCatalog.find_index(&"street_lamp")
	var sign_kind: int = PropCatalog.find_index(&"sign")
	for road: Road in roads:
		var is_after: bool = _random.randf() < 0.5
		for along: int in range(road.from + _random.randi_range(1, _settings.lamp_spacing), road.to, _settings.lamp_spacing):
			_place_beside(lamp, road, along, is_after)
			is_after = not is_after
		# A warning on both sides of a railway.
		for railway: Rect2i in railways:
			if railway.intersects(road.area) and (railway.size.x > railway.size.y) != road.is_x:
				var crossing: int = _along(railway.position, road.is_x)
				_place_beside(sign_kind, road, crossing - 3, true)
				_place_beside(sign_kind, road, crossing + 3, false)
		var at: int = road.from + _random.randi_range(2, _settings.roadside_spacing.y)
		while at < road.to:
			_place_beside(_choose(beside), road, at, _random.randf() < 0.5)
			at += _random.randi_range(_settings.roadside_spacing.x, _settings.roadside_spacing.y)
		at = road.from + _random.randi_range(2, _settings.on_road_spacing.y)
		while at < road.to:
			_place_on(_choose(on_road), road, at)
			at += _random.randi_range(_settings.on_road_spacing.x, _settings.on_road_spacing.y)


func _place_beside(kind: int, road: Road, along: int, is_after: bool) -> void:
	var definition: PropDefinition = PropCatalog.get_all()[kind]
	var variant: int = int(definition.can_turn() and not road.is_x)
	var side: Vector2i = definition.get_footprint(variant == 1)
	var across: int = road.across + HALF_ROAD + 1 if is_after else road.across - HALF_ROAD - _across(side, road.is_x)
	var tile: Vector2i = _get_tile(road.is_x, along, across)
	if _can_place(kind, variant, tile):
		_place(kind, variant, tile)


## Things on a road can point in any direction.
func _place_on(kind: int, road: Road, along: int) -> void:
	var variant: int = int(PropCatalog.get_all()[kind].can_turn() and _random.randf() < 0.5)
	var tile: Vector2i = _get_tile(road.is_x, along, road.across + _random.randi_range(-HALF_ROAD, HALF_ROAD))
	if _can_place(kind, variant, tile, KEPT | RAIL | BLOCKED):
		_place(kind, variant, tile)


func _can_place(kind: int, variant: int, tile: Vector2i, not_on: int = KEPT | ROAD | RAIL | BLOCKED) -> bool:
	var definition: PropDefinition = PropCatalog.get_all()[kind]
	var area := Rect2i(tile, definition.get_footprint(definition.can_turn() and variant == 1))
	if definition.harm_radius > 0.0 and tile.distance_to(_start) < _settings.toxic_start_distance:
		return false
	return _is_inside(area) and _has_no_marks(area, TAKEN | NEAR | not_on)


func _place(kind: int, variant: int, tile: Vector2i) -> void:
	var definition: PropDefinition = PropCatalog.get_all()[kind]
	props[tile] = Vector2i(kind, variant)
	_occupy(Rect2i(tile, definition.get_footprint(definition.can_turn() and variant == 1)))


func _occupy(area: Rect2i) -> void:
	_mark(area.grow(1), NEAR)
	_mark(area, TAKEN)


## Longer ones more often.
func _get_random_road() -> Road:
	var total: int = 0
	for road: Road in roads:
		total += road.to - road.from
	var roll: int = _random.randi_range(0, total - 1)
	for road: Road in roads:
		roll -= road.to - road.from
		if roll < 0:
			return road
	return roads.back()


## A random area beside a road.
func _get_roadside(road: Road, side: Vector2i, distance: int, is_after: bool) -> Rect2i:
	var along: int = _random.randi_range(road.from, maxi(road.to - _along(side, road.is_x), road.from))
	var across: int = road.across + HALF_ROAD + distance + 1
	if not is_after:
		across = road.across - HALF_ROAD - distance - _across(side, road.is_x)
	return Rect2i(_get_tile(road.is_x, along, across), side)


func _choose(shares: Array[int]) -> int:
	var total: int = 0
	for share: int in shares:
		total += share
	var roll: int = _random.randi_range(0, total - 1)
	var index: int = 0
	while roll >= shares[index]:
		roll -= shares[index]
		index += 1
	return index


func _shuffle(values: Array[int]) -> void:
	for index: int in range(values.size() - 1, 0, -1):
		var other: int = _random.randi_range(0, index)
		var value: int = values[index]
		values[index] = values[other]
		values[other] = value


## Whether a road from the middle of one tile to that of another meets nothing.
func _is_open(is_x: bool, from: int, to: int, across: int) -> bool:
	var area: Rect2i = _get_area(is_x, from, to, across)
	if _across(area.position, is_x) < 0 or _across(area.end, is_x) > _across(_size, is_x):
		return false
	for obstacle: Rect2i in _obstacles:
		if obstacle.intersects(area):
			return false
	for road: Road in roads:
		if road.is_x == is_x and road.area.grow(ROAD_GAP).intersects(area):
			return false
	return true


## Also the roads beside it, but not the one that goes on here.
func _get_obstacles(is_x: bool, across: int) -> Array[Rect2i]:
	var found: Array[Rect2i] = _obstacles.duplicate()
	for road: Road in roads:
		if road.is_x == is_x and road.across != across:
			found.append(road.area.grow_individual(0, ROAD_GAP, 0, ROAD_GAP) if is_x else road.area.grow_individual(ROAD_GAP, 0, ROAD_GAP, 0))
	return found


## Tiles `reach` to both sides of a line, and as many beyond its ends.
static func _get_area(is_x: bool, from: int, to: int, across: int, reach: int = HALF_ROAD) -> Rect2i:
	var length: int = absi(to - from) + 1 + 2 * reach
	var first := Vector2i(mini(from, to) - reach, across - reach)
	return Rect2i(first, Vector2i(length, 2 * reach + 1)) if is_x else Rect2i(first.y, first.x, 2 * reach + 1, length)


static func _along(tile: Vector2i, is_x: bool) -> int:
	return tile.x if is_x else tile.y


static func _across(tile: Vector2i, is_x: bool) -> int:
	return tile.y if is_x else tile.x


static func _get_tile(is_x: bool, along: int, across: int) -> Vector2i:
	return Vector2i(along, across) if is_x else Vector2i(across, along)


func _is_inside(area: Rect2i) -> bool:
	return Rect2i(Vector2i.ZERO, _size).grow(-2).encloses(area)


func _has_no_marks(area: Rect2i, bits: int) -> bool:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			if _marks[y * _size.x + x] & bits != 0:
				return false
	return true


## Outside the map, nothing is.
func _get_marks(tile: Vector2i) -> int:
	return _marks[tile.y * _size.x + tile.x] if Rect2i(Vector2i.ZERO, _size).has_point(tile) else 0


func _mark(area: Rect2i, bits: int) -> void:
	var inside: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, _size))
	for y: int in range(inside.position.y, inside.end.y):
		for x: int in range(inside.position.x, inside.end.x):
			_marks[y * _size.x + x] |= bits
