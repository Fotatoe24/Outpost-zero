class_name GearDefinition
extends Resource
## What an item does when the player wears or carries it as gear. Instances live
## in data/gear, and the items name them.

## One of Gear.SLOTS.
@export var slot: StringName
## Row of the colors in the palette of its slot.
@export var palette_row: int = 0
## What it is made of, which repairs use too.
@export var recipe: RecipeDefinition
## Uses of a tool, or hits on clothes, that cost 1% of its condition. 0 if it
## never wears down.
@export var uses_per_percent: int = 0

@export_group("Effects")
## Tools: how fast the player gathers, compared to doing it by hand.
@export var speed: float = 1.0
## How long warmth lasts compared to normal.
@export var warmth_time: float = 1.0
## Share of the damage that still gets through.
@export var harm_share: float = 1.0
## Share of the radiation that still gets through.
@export var radiation_share: float = 1.0
## Backpacks: what the player can carry without getting slower. 0 for others.
@export var carry_kg: float = 0.0
