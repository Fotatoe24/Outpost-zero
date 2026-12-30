class_name CombatSettings
extends Resource
## Balance values for enemies and attacks. The instance is data/combat.tres. Times
## are game seconds unless they are days, and distances are tiles.

## The first one is for older saves and has no enemies.
@export var difficulties: Array[Difficulty] = []
@export var rat: EnemyDefinition
@export var mite: EnemyDefinition
@export var drone: EnemyDefinition

@export_group("Threat")
## The threat at which attacks are as large and frequent as they get. It can't go
## above this.
@export var full_threat: float = 100.0
## The share of the threat that goes away per minute.
@export var threat_decay: float = 0.1

@export_group("Rats")
@export var first_rat_day: int = 4
## Per night, from 1 to this.
@export var most_rats: int = 3
@export var rat_distance: float = 18.0
## Places tried for one that a rat can reach a belt from in the dark.
@export var rat_tries: int = 6
@export var most_rat_path_tiles: int = 3000

@export_group("Attacks")
@export var first_attack_day: int = 6
## Days between two attacks at full threat and without any.
@export var shortest_gap_days: float = 2.0
@export var longest_gap_days: float = 4.0
@export var fewest_mites: int = 4
@export var most_mites: int = 10
@export var fewest_drones: int = 1
@export var most_drones: int = 3
## Below this, no drones come.
@export var drone_threat: float = 20.0
## How long before an attack the player is told, the first time and again.
@export var forecast_days: float = 1.0
@export var notice_seconds: float = 60.0
## From the nearest building.
@export var spawn_distance: float = 24.0
## After this long, they give up.
@export var attack_seconds: float = 120.0

@export_group("Beacon")
## A wave is on its way when the Beacon has done this share of its work, and how
## large each is, from 0 to 1. More threat makes them larger.
@export var beacon_waves: Array[float] = []
@export var wave_sizes: Array[float] = []

@export_group("Finding ways")
## Tiles of the shared map that are worked out per tick, and altogether.
@export var field_tiles_per_tick: int = 300
@export var most_field_tiles: int = 16000
## How many of the machines nearest to a group it leads to.
@export var goals_per_group: int = 6

@export_group("Workers")
## They hide when attackers are this near to them or their job, until this long
## after.
@export var flee_distance: float = 12.0
@export var flee_seconds: float = 15.0

@export_group("Defenses")
## Gates open when someone is this near.
@export var gate_distance: float = 1.0
## What the player can do by holding E.
@export var player_reach: float = 1.5
@export var player_damage: int = 25
@export var player_hit_seconds: float = 0.5
@export var repair_item: StringName
@export var repair_health: int = 50
@export var repair_seconds: float = 1.0

@export_group("Items on the ground")
@export var pick_up_distance: float = 1.0


func find_difficulty(id: StringName) -> Difficulty:
	for difficulty: Difficulty in difficulties:
		if difficulty.id == id:
			return difficulty
	return null


func find_enemy(id: StringName) -> EnemyDefinition:
	for definition: EnemyDefinition in [rat, mite, drone]:
		if definition.id == id:
			return definition
	return null
