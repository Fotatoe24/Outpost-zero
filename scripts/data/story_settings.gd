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

## For {staff} in what the radio says: one person, two, and so on.
@export var staff_words: Array[String] = []

@export_group("Ending")
## The texts, in order. Times are seconds since the ending began.
@export var answered: String
## With %d for the number.
@export var outpost_online: String
@export var resume: String
@export var thanks: String
@export var first_outpost: int = 2
@export var last_outpost: int = 214
## How many outposts are named one by one before the number races up.
@export var outposts_named: int = 3
@export var lights_before_names: int = 40
## Until it is night.
@export var night_seconds: float = 4.0
@export var answered_at: float = 4.0
@export var lights_at: float = 8.5
@export var outposts_at: float = 16.0
@export var outpost_seconds: float = 1.8
@export var race_seconds: float = 4.5
@export var machines_at: float = 27.0
@export var resume_at: float = 28.5
@export var black_at: float = 33.5
@export var thanks_at: float = 34.5
@export var results_at: float = 40.0

@export_group("After the ending")
## On the radio, one each morning.
@export var morning_lines: Array[String] = []
## All the objectives panel says.
@export var objective_text: String
## Stands somewhere from this morning on, and holds the last log.
@export var last_tower: RuinDefinition
@export var last_tower_morning: int = 3
## At least this far from the start, as a share of the map's side, and this many
## tiles from the player.
@export var last_tower_distance: float = 0.35
@export var last_tower_player_distance: float = 30.0
