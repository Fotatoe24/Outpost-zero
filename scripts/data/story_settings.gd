class_name StorySettings
extends Resource
## Every text of the story, and when it is shown. The instance is data/story.tres.
## The texts come from docs/STORY.md, which also has the rules for new ones.

@export_group("Opening")
## Shown one at a time when a new game starts.
@export var opening: Array[String] = []
@export var opening_fade_seconds: float = 1.0
@export var opening_line_seconds: float = 3.0

@export_group("Journal")
## In the order of their headings.
@export var authors: Array[String] = []
## In the order they are found, whichever ruin is searched.
@export var logs: Array[StoryText] = []
## Not counted among the others, because it only exists after the ending.
@export var last_log: StoryText
## In the order they are found in ruins of their kind, one in each.
@export var notes: Array[StoryText] = []
## Shown for a moment when a note is found.
@export var note_message: String
@export var note_seconds: float = 3.0
## What the survivor writes.
@export var entries: Array[StoryText] = []
@export var logs_per_ruin: int = 1
## In worlds whose sides are at most this many tiles, which have few ruins.
@export var small_world_side: int = 128
@export var logs_per_ruin_in_small_world: int = 2

@export_group("Radio")
## Each is heard once, when its event happens. The later, the clearer.
@export var radio_lines: Array[StoryText] = []
@export var radio_seconds: float = 6.0
## How many must run at once for the line about them. Solar panels don't count.
@export var generators_heard: int = 6
## Of the static in the first line. It gets quieter from line to line, down to a
## share of that.
@export var static_volume_db: float = -14.0
@export var least_static: float = 0.15
