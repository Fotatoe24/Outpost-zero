class_name WeatherSettings
extends Resource
## When weather comes. All times are game seconds. The instance is
## data/weather.tres.

## No weather before this day.
@export var first_day: int = 3
## From the start of one event to that of the next. More than the longest event,
## also where it takes longer, and than the time of the forecast.
@export var shortest_gap: float = 900.0
@export var longest_gap: float = 1500.0
@export var shortest_event: float = 180.0
@export var longest_event: float = 300.0
## How long before an event the player is told about it, the first time and again.
@export var forecast_seconds: float = 600.0
@export var notice_seconds: float = 60.0
