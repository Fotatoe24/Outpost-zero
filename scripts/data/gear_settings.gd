class_name GearSettings
extends Resource
## Balance values for gear and weight. The instance is data/gear.tres. What each
## piece does is in data/gear, and what items weigh in data/items.

## What the player can carry without a backpack before getting slower.
@export var carry_kg: float = 40.0
## Walking speed with far too much, compared to normal. It drops evenly down to
## this until the player carries `slowest_at` times the limit.
@export var slowest_walk: float = 0.5
@export var slowest_at: float = 2.0
## How much of its effect gear at 0% still has.
@export var worn_out_strength: float = 0.5
## Percent below which the player is told about it.
@export var low_condition: int = 20
## What hurts all the time counts as one hit on clothes this often.
@export var hit_seconds: float = 1.0
## What repairing from 0% costs, compared to making it.
@export var repair_share: float = 0.5
