class_name RegionDefinition
extends Resource
## A part of the map with its own ground, plants and dangers. Instances live in
## data/regions.

@export var id: StringName
## Shown when the player enters it, or empty.
@export var notice: String
## Which end of the map it covers: -1 for the top of the screen, 1 for the bottom,
## and 0 for what lies between.
@export var side: int = 0

@export_group("Look")
## Tiles use one of these at random.
@export var grounds: Array[Texture2D] = []
## Used by a few tiles. May be null.
@export var rare_ground: Texture2D
@export var map_color: Color

@export_group("Gatherables")
## Gatherable ID -> chance per free tile, in tenths of a percent, on top of what
## grows everywhere. Saves refer to tiles, so changing these moves things in them.
@export var added: Dictionary[StringName, int] = {}
## IDs of those that new games don't have here.
@export var without: Array[StringName] = []
## Gatherable ID -> which of its sprites are used here. All others use any.
@export var variants: Dictionary[StringName, PackedInt32Array] = {}

@export_group("Driving")
## How fast vehicles with worn wheels are here, compared to good ones.
@export var worn_wheels_speed: float = 1.0

@export_group("Dangers")
## How fast needs drop here, compared to normal.
@export var water_rate: float = 1.0
@export var warmth_rate: float = 1.0
## Weather ID -> how much longer it lasts while the player is here. All others last
## as long as anywhere.
@export var longer_weather: Dictionary[StringName, float] = {}
