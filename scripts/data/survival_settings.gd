class_name SurvivalSettings
extends Resource
## Balance values for day, night and the player's needs. All times are game
## seconds, and needs go from 0 to 100. The instance is data/survival.tres.

@export var day_seconds: float = 420.0
@export var night_seconds: float = 180.0
## How long the light takes to change, at the end of the day and of the night.
@export var fade_seconds: float = 60.0
## How long before the first night the player is told about it.
@export var night_notice_seconds: float = 60.0

@export_group("Needs")
## From full to empty.
@export var food_seconds: float = 900.0
@export var water_seconds: float = 600.0
## Only at night or in a cold snap, away from warmth.
@export var warmth_seconds: float = 120.0
@export var warmth_recovery_seconds: float = 60.0
## Tiles from a lit campfire or a shelter.
@export var warmth_reach: float = 5.0
## From full to empty while any need is at 0.
@export var health_seconds: float = 120.0
@export var health_recovery_seconds: float = 300.0
## Health recovers while all needs are above this.
@export var recover_above: int = 30
@export var warning_at: int = 25
## Eating and drinking is refused above this, so that nothing is wasted.
@export var refuse_above: int = 95

## How fast a well fed player gathers and walks, compared to normal.
@export var well_fed_speed: float = 1.1

@export_group("Shelter supplies")
## Tiles from a shelter within which the player uses its supplies.
@export var supply_reach: float = 8.0
## Food and water below this are filled up from the supplies.
@export var supply_below: int = 50

@export_group("Sleep and death")
@export var sleep_speed: int = 10
## How fast needs drop during sleep, compared to normal.
@export var sleep_need_rate: float = 0.5
@export var respawn_needs: int = 50
@export var lost_percent: int = 20
