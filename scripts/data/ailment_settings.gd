class_name AilmentSettings
extends Resource
## Balance values for radiation and injuries. The instance is data/ailments.tres.
## How strong each source is stands with it: in data/ruins, data/props and, for
## patches of ground, data/places.tres. All times are game seconds.

@export_group("Radiation")
## From 100 to 0, away from all sources.
@export var fall_seconds: float = 300.0
## Above this the player is irradiated, and health recovers this much as fast.
@export var irradiated_above: int = 50
@export var irradiated_recovery: float = 0.5
## Health from full to empty while radiation is at 100.
@export var health_seconds: float = 120.0
## Medicine against it is refused below this, so that nothing is wasted.
@export var treat_from: int = 20

@export_group("Detector")
## Works while the player carries this item.
@export var detector_item: StringName = &"detector"
## Tiles outside the radiation of a source from which it is noticed.
@export var detector_range: float = 12.0
## At the edge of its range, and inside a source.
@export var clicks_per_second := Vector2(0.7, 14.0)

@export_group("Injury")
## Health lost at once, or without a pause of `pause_seconds`, that injures.
@export var injury_health: float = 15.0
@export var pause_seconds: float = 3.0
## Walking speed while injured, compared to normal.
@export var injured_walk: float = 0.75
