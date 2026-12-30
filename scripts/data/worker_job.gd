class_name WorkerJob
extends Resource
## One of the jobs a worker can have. Instances live in data/workers.

enum Kind { OPERATOR, FARMER, HAULER }

## Written to save files, so never change it once released.
@export var id: StringName
@export var kind: Kind
@export var display_name: String
@export var description: String
## What the player is asked to click, first and then second.
@export var prompts: Array[String] = []
## What it is about. Placeholders: {place}, {to}, {item} and {count}.
@export var summary: String
## One sheet for each look, with 5 rows as those of the player: 4 frames of
## walking, 4 of standing and 4 of working.
@export var sheets: Array[Texture2D] = []
## How much faster machines are while the worker is there.
@export var speed: float = 1.0
## Compared to other workers, except when running from enemies.
@export var walk_speed: float = 1.0
## Buildings to look after at most.
@export var most_buildings: int = 1
## Tiles between the first building and the others.
@export var reach: int = 0
## Items carried at once.
@export var most_items: int = 0
