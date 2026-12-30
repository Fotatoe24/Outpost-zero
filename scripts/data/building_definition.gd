class_name BuildingDefinition
extends Resource
## Describes one type of building. Instances live in data/buildings.

enum Category { PRODUCTION, LOGISTICS, POWER, SURVIVAL, DEFENSE }
## Who gets power first in a shortage.
enum Priority { HIGH, NORMAL, LOW }

## Written to save files, so never change it once released.
@export var id: StringName
@export var display_name: String
## What it does, in a sentence or two.
@export_multiline var description: String
## Where it is found in the build bar.
@export var category: Category = Category.PRODUCTION
## Size in tiles.
@export var footprint := Vector2i.ONE
## Solid buildings block the player.
@export var solid: bool = true
## Item ID -> amount. Given back in full when it is removed.
@export var cost: Dictionary[StringName, int] = {}
## How many the player can have. 0 for any number.
@export var max_count: int = 0
## Something broken that the player found and repaired. It can't be placed or
## removed.
@export var is_found: bool = false
## In the order in which they have to be bought.
@export var upgrades: Array[UpgradeDefinition] = []

@export_group("Combat")
## At 0 it stops working until it is repaired.
@export var max_health: int = 100
## How much threat its smoke adds per minute while it works.
@export var threat_per_minute: float = 0.0
## Turrets and repair stations: seconds between two shots or repairs, tiles in
## every direction from the footprint, and the item that each uses up, if any.
@export var action_seconds: float = 0.0
@export var action_range: int = 0
@export var action_item: StringName
## Health a shot takes, and how many times as much from flying enemies.
@export var attack_damage: int = 0
@export var flying_factor: float = 1.0
@export var repair_health: int = 0
## Like its normal sheet, shown for a moment after each shot. Both have a column
## per direction, clockwise from right.
@export var firing_sprite: Texture2D
## Opens for the player and workers. The second frame is open.
@export var is_gate: bool = false
## Has nothing to do by day.
@export var only_at_night: bool = false

@export_group("Sprites")
## One sprite sheet, or four if the building rotates. Rotations go clockwise:
## down-right, down-left, up-left, up-right.
@export var sprites: Array[Texture2D] = []
## Animation frames in each sheet, side by side.
@export var frame_count: int = 1
## Sheet shown while working. If empty, the normal sheet is animated instead.
@export var working_sprite: Texture2D
@export var working_frame_count: int = 1
## Shown one after another over a production cycle, if set.
@export var growth_sprites: Array[Texture2D] = []
## Shown at night, if set.
@export var night_sprite: Texture2D
## Tiles lit at night, while working if it is a machine. 0 for no light.
@export var light_radius: float = 0.0
## Tiles with a soft glow at night while working. Meant for machines without a
## light. 0 for none.
@export var glow_radius: float = 0.0
## Tops of its chimneys, in pixels from the top left corner of a frame. Smoke
## comes out while it works.
@export var smoke_points: Array[Vector2] = []

@export_group("Sound")
## Heard while it works, if set.
@export var loop_sound: AudioStream

@export_group("Production")
@export var recipe: RecipeDefinition
## Further recipes, one of which the player can choose instead.
@export var other_recipes: Array[RecipeDefinition] = []
## Nothing to choose: it uses the first recipe that it has the inputs for.
@export var uses_any_recipe: bool = false
## Seconds to mine one item from the deposit below. 0 if it doesn't mine.
@export var mining_seconds: float = 0.0
## ID of the gatherables it empties, such as trees. Empty if it doesn't.
@export var gathers: StringName
## Seconds to gather one item.
@export var gather_seconds: float = 0.0
## Tiles in every direction from the footprint.
@export var gather_range: int = 0
@export var input_capacity: int = 0
@export var output_capacity: int = 0
## Items of any kind it can hold. Only for storage buildings.
@export var storage_capacity: int = 0
## Belts neither load nor empty it, and waiting for input is not a problem.
@export var hand_loaded: bool = false
## Being full is normal for it and not a problem.
@export var fills_up: bool = false

## Works on the technology chosen in the research screen.
@export var is_research_station: bool = false
## Calls for help once it has completed its recipe without a break. After that it
## rests and needs no power.
@export var is_beacon: bool = false
## Farmers look after it, and operators don't.
@export var is_farm: bool = false
## The player can repair gear near it.
@export var repairs_gear: bool = false

@export_group("Vehicles")
## Garages: seconds for each part or filling of the tank, and item ID -> how many
## of what they use fit in.
@export var service_seconds: float = 0.0
@export var service_capacity: Dictionary[StringName, int] = {}
## Loading docks: seconds per item, and how much room is kept for Fuel that only
## fills tanks.
@export var transfer_seconds: float = 0.0
@export var fuel_reserve: int = 0
## Tiles from it to the side of a parked vehicle.
@export var vehicle_reach: int = 0

@export_group("Survival")
## Keeps the player warm, while working if it is a machine.
@export var gives_warmth: bool = false
## The player can sleep beside it, and comes back here after dying.
@export var is_shelter: bool = false
## How many workers can live here.
@export var worker_beds: int = 0
## Item ID -> how many it holds for the player, who uses them automatically. It
## refuses all other items.
@export var supply_capacity: Dictionary[StringName, int] = {}
## Works faster in the rain.
@export var collects_rain: bool = false

@export_group("Belt")
## 0 if it is not a belt.
@export var belt_tiles_per_second: float = 0.0
@export var belt_items_per_tile: int = 0
## Sheets for corners: (direction in, direction out) -> sheet with `frame_count`
## frames. Directions are the way items travel, as rotation numbers.
@export var corner_sprites: Dictionary[Vector2i, Texture2D] = {}
## Items a splitter holds on their way through. 0 if it is not a splitter.
@export var splitter_capacity: int = 0
## Least time between two items that a splitter takes from the same belt, or gives
## to it.
@export var splitter_seconds: float = 0.0
## How many items the player can choose for one of its exits. 0 if it doesn't sort.
@export var filter_slots: int = 0

@export_group("Sensor")
## Tiles in every direction from the footprint in which it watches a building and
## switches machines. 0 if it is not a sensor.
@export var sensor_range: int = 0
## What a new one is set to: it switches machines on below the first amount, and off
## above the second. Neither can be more than the third.
@export var sensor_low: int = 0
@export var sensor_high: int = 0
@export var sensor_most: int = 0

@export_group("Power")
@export var power_use_kw: int = 0
@export var power_output_kw: int = 0
## Tiles powered in every direction from the footprint.
@export var power_range: int = 0
## Joins all power buildings within this many tiles into one network.
@export var link_range: int = 0
## Supplies power only by day.
@export var needs_daylight: bool = false
## How long a full battery supplies `power_output_kw`. 0 if it is not a battery.
## Its sprite sheet goes from empty to full.
@export var battery_seconds: float = 0.0
## Once empty, it only supplies power again when it is this full, from 0 to 1.
@export var battery_restart_share: float = 0.0
@export var default_priority: Priority = Priority.NORMAL


func get_rotation_count() -> int:
	return sprites.size()


func is_turret() -> bool:
	return attack_damage > 0


## Whether it shoots or repairs.
func acts() -> bool:
	return action_seconds > 0.0


func is_garage() -> bool:
	return service_seconds > 0.0


## Whether it loads and unloads vehicles, which can drive onto it.
func is_dock() -> bool:
	return transfer_seconds > 0.0


func is_drill() -> bool:
	return mining_seconds > 0.0


func is_gatherer() -> bool:
	return gather_seconds > 0.0


## The normal recipe first. Empty if it has none.
func get_recipes() -> Array[RecipeDefinition]:
	var recipes: Array[RecipeDefinition] = []
	if recipe != null:
		recipes.append(recipe)
	recipes.append_array(other_recipes)
	return recipes


## Tiles it powers, gathers from, defends or watches in every direction. 0 for most
## buildings.
func get_range() -> int:
	return maxi(maxi(power_range, gather_range), maxi(action_range, sensor_range))


func is_belt() -> bool:
	return belt_tiles_per_second > 0.0


func is_battery() -> bool:
	return battery_seconds > 0.0


func is_power_pole() -> bool:
	return link_range > 0


func is_splitter() -> bool:
	return splitter_capacity > 0


func is_sensor() -> bool:
	return sensor_range > 0


## Whether it only keeps items.
func is_storage() -> bool:
	return storage_capacity > 0 or not supply_capacity.is_empty()


## Whether it needs a MachineState.
func holds_items() -> bool:
	if power_output_kw > 0 or acts() or only_at_night or is_garage() or is_sensor():
		return true
	return recipe != null or is_drill() or is_gatherer() or is_storage() or is_research_station
