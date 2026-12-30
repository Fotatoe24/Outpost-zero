class_name Vehicle
extends RefCounted
## One vehicle: where it is, what its parts are like and what it holds. Vehicles
## moves it.

const DIRECTIONS := 8
const FULL := 100.0

const ENGINE := &"engine"
const BATTERY := &"battery"
const WHEELS := &"wheels"
const TANK := &"tank"
const BODY := &"body"

var definition: VehicleDefinition
var settings: VehicleSettings
## Of its middle, in tiles.
var position: Vector2
## Where it looks, as seen on the ground: 0 is right on the screen, and a quarter
## turn is down.
var heading: float = 0.0
## Tiles per second. Below 0 while it goes backwards.
var speed: float = 0.0
## Part ID -> condition, from 0 to 100. Missing ones aren't there.
var parts: Dictionary[StringName, float] = {}
var fuel: float = 0.0
var cargo: CargoInventory
var has_lights: bool = false
## Only for those that drive by themselves, or else null.
var route: TruckRoute
## Before the last tick, for those.
var last_position: Vector2


func _init(p_definition: VehicleDefinition, p_settings: VehicleSettings) -> void:
	definition = p_definition
	settings = p_settings
	cargo = CargoInventory.new(0.0)
	for part: VehiclePart in settings.parts:
		parts[part.id] = FULL
	update_cargo()
	if definition.is_automatic():
		route = TruckRoute.new()


## Turns it into another kind with everything it has, such as an automatic one.
func become(other: VehicleDefinition) -> void:
	definition = other
	speed = 0.0
	last_position = position
	route = TruckRoute.new() if other.is_automatic() else null
	if route != null:
		route.status = AutoTrucks.NO_ROUTE
	update_cargo()


func has_part(id: StringName) -> bool:
	return parts.has(id)


## 0 for missing ones, too.
func get_condition(id: StringName) -> float:
	return parts.get(id, 0.0)


## Call with a condition below 0 to take the part out.
func set_part(id: StringName, condition: float) -> void:
	if condition < 0.0:
		parts.erase(id)
	else:
		parts[id] = minf(condition, FULL)
	update_cargo()


func damage_part(id: StringName, amount: float) -> void:
	if has_part(id):
		set_part(id, maxf(get_condition(id) - amount, 0.0))


func get_missing_parts() -> Array[VehiclePart]:
	return settings.parts.filter(func(part: VehiclePart) -> bool: return not has_part(part.id))


## Item ID -> amount to make a part as good as new. Empty if it is, or missing.
func get_repair_cost(part: VehiclePart) -> Dictionary[StringName, int]:
	var cost: Dictionary[StringName, int] = {}
	var damage: float = 1.0 - get_condition(part.id) / FULL
	if has_part(part.id) and damage > 0.0:
		for item_id: StringName in part.recipe.inputs:
			# Rounded, because shares can end just above a whole number.
			cost[item_id] = ceili(snappedf(part.recipe.inputs[item_id] * settings.repair_share * damage, 0.0001))
	return cost


## It only drives with all parts, however worn they are.
func is_wreck() -> bool:
	return parts.size() < settings.parts.size()


## On a given ground.
func get_top_speed(region: RegionDefinition, is_on_road: bool) -> float:
	var top: float = settings.walk_tiles_per_second * definition.speed
	top *= lerpf(settings.weak_engine_speed, 1.0, get_condition(ENGINE) / FULL)
	if get_condition(WHEELS) < settings.good_condition:
		top *= region.worn_wheels_speed
	return top * settings.road_speed if is_on_road else top


## Fuel for each tile.
func get_fuel_use() -> float:
	return lerpf(settings.leaking_tank_use, 1.0, get_condition(TANK) / FULL) / definition.tiles_per_fuel


## How likely it starts, from 0 to 1.
func get_start_chance(is_cold: bool) -> float:
	var condition: float = get_condition(BATTERY)
	if not is_cold or condition >= settings.good_condition:
		return 1.0
	return lerpf(settings.old_battery_chance, 1.0, condition / settings.good_condition)


func update_cargo() -> void:
	cargo.most_kg = definition.cargo_kg * lerpf(settings.broken_body_cargo, 1.0, get_condition(BODY) / FULL)


## How many more Fuel fit into the tank.
func get_fuel_room() -> int:
	return floori(definition.fuel_capacity - fuel + 0.0001) if has_part(TANK) else 0


## The way it looks, in tiles.
func get_direction() -> Vector2:
	# Right on the screen is between down-right and up-right on the grid.
	return Vector2.from_angle(heading - PI / 4.0)


## Column of its sheet.
func get_column() -> int:
	return posmod(roundi(heading / (TAU / DIRECTIONS)), DIRECTIONS)


func get_tile() -> Vector2i:
	return Vector2i(position.floor())


## Whether it stands on a part of an area.
func covers(area: Rect2i) -> bool:
	return position.distance_to(position.clamp(Vector2(area.position), Vector2(area.end))) < definition.radius


## From a grid position to its side, in tiles.
func get_distance(from: Vector2) -> float:
	return maxf(from.distance_to(position) - definition.radius, 0.0)


func to_dictionary() -> Dictionary:
	var saved_parts: Dictionary = {}
	for id: StringName in parts:
		saved_parts[String(id)] = parts[id]
	var saved: Dictionary = {
		"type": String(definition.id), "x": position.x, "y": position.y, "heading": heading,
		"parts": saved_parts, "fuel": fuel, "cargo": cargo.to_dictionary(), "lights": has_lights,
	}
	if route != null:
		saved["route"] = route.to_dictionary()
	return saved


## Null if the saved value is invalid.
static func read(saved: Variant, p_settings: VehicleSettings, world: WorldData) -> Vehicle:
	if not saved is Dictionary or not saved.get("type") is String:
		return null
	var found: VehicleDefinition = p_settings.find_vehicle(StringName(saved["type"]))
	if found == null or not saved.get("parts") is Dictionary or not saved.get("lights") is bool:
		return null
	for key: String in ["x", "y", "heading", "fuel"]:
		if not saved.get(key) is float or not is_finite(saved[key]):
			return null
	var vehicle := Vehicle.new(found, p_settings)
	vehicle.position = Vector2(saved["x"], saved["y"])
	vehicle.heading = saved["heading"]
	vehicle.fuel = saved["fuel"]
	vehicle.has_lights = saved["lights"]
	vehicle.last_position = vehicle.position
	if vehicle.route != null:
		vehicle.route = TruckRoute.read(saved.get("route"))
		if vehicle.route == null:
			return null
	if vehicle.fuel < 0.0 or not world.has_tile(vehicle.get_tile()):
		return null
	vehicle.parts.clear()
	for id: Variant in saved["parts"]:
		var condition: Variant = saved["parts"][id]
		if not id is String or p_settings.find_part(StringName(id)) == null:
			return null
		if not condition is float or not (condition >= 0.0 and condition <= FULL):
			return null
		vehicle.parts[StringName(id)] = condition
	vehicle.update_cargo()
	return vehicle if vehicle.cargo.read(saved.get("cargo")) else null
