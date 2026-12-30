class_name VehicleSettings
extends Resource
## How vehicles drive, what bad parts do, and where wrecks are. The instance is
## data/vehicles.tres.

@export var vehicles: Array[VehicleDefinition] = []
@export var parts: Array[VehiclePart] = []

@export_group("Driving")
## The normal walking speed of the player.
@export var walk_tiles_per_second: float = 4.861
@export var road_speed: float = 1.25
@export var reverse_speed: float = 0.4
## From full speed to a stop, with the brake, without fuel for the engine, and
## against something solid.
@export var braking_seconds: float = 0.5
@export var coasting_seconds: float = 1.6
@export var blocked_seconds: float = 0.12
## Share of the full speed below which it turns more slowly. It can't turn while
## it stands.
@export var turn_share: float = 0.3
## From the player to its side, in tiles, to get in.
@export var enter_reach: float = 0.8

@export_group("Parts")
## Below this condition, worn wheels are slow on rough ground, and an old battery
## may not start in the cold.
@export var good_condition: float = 50.0
## What is left with a part at 0.
@export var weak_engine_speed: float = 0.5
@export var broken_body_cargo: float = 0.5
@export var old_battery_chance: float = 0.2
@export var leaking_tank_use: float = 2.0
@export var start_seconds: float = 1.0
## What repairing a part at 0 costs, compared to making one.
@export var repair_share: float = 0.5

@export_group("Garages")
## Garages replace parts below this condition, and fill in this much Fuel at once.
@export var garage_replaces_below: float = 80.0
@export var garage_fuel: int = 10

@export_group("Automatic trucks")
## How long they wait for more cargo once they have some, for a vehicle in the way,
## and until they look for a way again.
@export var truck_patience_seconds: float = 20.0
@export var truck_yield_seconds: float = 3.0
@export var truck_retry_seconds: float = 10.0
## How much of the ground they look at for a way, in each tick and at most.
@export var route_tiles_per_tick: int = 200
@export var most_route_tiles: int = 40000
## Status of AutoTrucks -> what the player reads.
@export var truck_texts: Dictionary[StringName, String] = {}

@export_group("Enemies")
@export var hit_damage: int = 20
## Tiles per second from which hitting someone counts.
@export var hit_speed: float = 3.0
## Tiles between the side of the vehicle and the middle of an enemy.
@export var hit_reach: float = 0.3
## The share of the speed that is left, and what the body loses.
@export var speed_after_hit: float = 0.7
@export var body_loss: float = 1.0

@export_group("Lights")
@export var light_tiles: float = 5.0
@export var light_ahead_tiles: float = 3.0

@export_group("Wrecks")
## From the start to the first of the first kind, in tiles.
@export var first_wreck_distance := Vector2(15.0, 60.0)
@export var wreck_gap: float = 40.0
## In older saves, where the land that was explored can be small.
@export var old_save_wreck_gap: float = 16.0
## Percentage of condition of the parts that are left, and how many are missing.
@export var wreck_condition := Vector2i(20, 70)
@export var missing_parts := Vector2i(2, 3)


func find_part(id: StringName) -> VehiclePart:
	for part: VehiclePart in parts:
		if part.id == id:
			return part
	return null


func find_vehicle(id: StringName) -> VehicleDefinition:
	for vehicle: VehicleDefinition in vehicles:
		if vehicle.id == id:
			return vehicle
	return null
