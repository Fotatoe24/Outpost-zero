class_name WorkerSettings
extends Resource
## Everything about workers that isn't about one job. The instance is
## data/workers.tres. Times are game seconds.

@export_group("Arriving and leaving")
## In the order in which they arrive. There are never more workers than these.
@export var people: Array[WorkerPerson] = []
## Nobody comes before this day.
@export var first_day: int = 3
@export var days_between: float = 2.0
## Item ID -> how many the shelter with the free bed must hold.
@export var arrival_supplies: Dictionary[StringName, int] = {}
## Item ID -> how many of them a worker uses at once.
@export var meal: Dictionary[StringName, int] = {}
@export var meal_seconds: float = 240.0
## Used first, if the shelter has it, instead of another item of a meal, and how
## many of those one replaces.
@export var better_food: StringName
@export var better_food_replaces: StringName
@export var better_food_lasts: int = 1
## Without a meal, a worker leaves after this many days.
@export var hungry_days: float = 2.0

@export_group("Working")
@export var jobs: Array[WorkerJob] = []
## As fast as the player.
@export var tiles_per_second: float = 4.86
## How long a farmer stays at each farm.
@export var visit_seconds: float = 10.0
## How long a hauler waits for more items before leaving with what is there.
@export var patience_seconds: float = 10.0
## How long a hauler takes to load, and again to unload.
@export var load_seconds: float = 3.0
## Until someone who found no way looks for one again.
@export var retry_seconds: float = 10.0
## How much faster they run from enemies.
@export var run_speed: float = 1.5
## Tiles looked at before giving up.
@export var most_path_tiles: int = 6000

@export_group("Animation")
@export var walk_frames_per_second: float = 8.0
@export var idle_frames_per_second: float = 2.5
@export var work_frames_per_second: float = 8.0

@export_group("Texts")
## Worker.status -> text. Placeholders: {place} and {item}.
@export var status_texts: Dictionary[StringName, String] = {}
## Why a job isn't possible -> text. Placeholders: {name}, {reach} and {place}.
@export var problem_texts: Dictionary[StringName, String] = {}
## Placeholders of the others: {name}, {line}, {job}, {status} and {supplies}.
@export var arrival_message: String
## For players who don't want the story.
@export var plain_arrival_message: String
@export var hungry_message: String
@export var leaving_message: String
@export var job_lost_message: String
@export var assigned_message: String
@export var message_seconds: float = 6.0
@export var no_job_text: String
@export var no_job_description: String
@export var job_question: String
@export var item_question: String
## In the window of a machine.
@export var helper_note: String
## In the list while it is empty, or in a game without workers.
@export var nobody_text: String
@export var turned_off_text: String


func find_person(id: StringName) -> WorkerPerson:
	for person: WorkerPerson in people:
		if person.id == id:
			return person
	return null


func find_job(id: StringName) -> WorkerJob:
	for job: WorkerJob in jobs:
		if job.id == id:
			return job
	return null
