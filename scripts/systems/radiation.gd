class_name Radiation
extends RefCounted
## Everything on the map that radiates, and how strong that is somewhere. What it
## does to the player is in Ailments.


class Source:
	var name: String
	var area: Rect2i
	## Tiles around the area at which it ends.
	var reach: float
	## Radiation per second on the area.
	var strength: float

	func _init(p_name: String, p_area: Rect2i, p_reach: float, p_strength: float) -> void:
		name = p_name
		area = p_area
		reach = p_reach
		strength = p_strength


const PATCH_NAME := "Radiation"

var _ruins: RuinData
var _props: PropData
var _sources: Array[Source] = []
## Those that can be dismantled.
var _by_prop: Dictionary[PropData.Prop, Source] = {}


func _init(world_data: WorldData, ruins: RuinData, props: PropData) -> void:
	_ruins = ruins
	_props = props
	_props.removed.connect(_on_prop_removed)
	_props.replaced.connect(_find_props)
	change_world(world_data)


## Call after the ruins and props have changed.
func change_world(world_data: WorldData) -> void:
	var settings: PlaceSettings = load("res://data/places.tres")
	_sources.clear()
	for patch: Rect2i in world_data.radiation:
		_sources.append(Source.new(PATCH_NAME, patch, settings.patch_reach, settings.patch_strength))
	for ruin: RuinData.Ruin in _ruins.get_all():
		if ruin.definition.radiation > 0.0:
			_sources.append(Source.new(ruin.definition.display_name, ruin.get_footprint(), ruin.definition.radiation_reach, ruin.definition.radiation))
	_find_props()


func get_all() -> Array[Source]:
	return _sources + _by_prop.values()


## Radiation per second at a grid position, without protection. The strongest
## source counts, and it drops evenly with the distance.
func get_rate(position: Vector2) -> float:
	var rate: float = 0.0
	for source: Source in _sources:
		rate = maxf(rate, _get_rate_of(source, position))
	for source: Source in _by_prop.values():
		rate = maxf(rate, _get_rate_of(source, position))
	return rate


## Sources whose radiation begins at most `distance` tiles away.
func get_near(position: Vector2, distance: float) -> Array[Source]:
	return get_all().filter(func(source: Source) -> bool:
		return Grid.get_distance(position, source.area) <= source.reach + distance)


## What a detector notices: 0 for nothing, up to 1 at a source.
func get_signal(position: Vector2, distance: float) -> float:
	var strongest: float = 0.0
	for source: Source in get_near(position, distance):
		strongest = maxf(strongest, 1.0 - Grid.get_distance(position, source.area) / (source.reach + distance))
	return strongest


func _get_rate_of(source: Source, position: Vector2) -> float:
	# Most are far away, which is quick to find out.
	if not Rect2(source.area).grow(source.reach).has_point(position):
		return 0.0
	return source.strength * maxf(1.0 - Grid.get_distance(position, source.area) / source.reach, 0.0)


func _find_props() -> void:
	_by_prop.clear()
	for prop: PropData.Prop in _props.get_harmful():
		if prop.definition.radiation > 0.0:
			_by_prop[prop] = Source.new(prop.definition.display_name, prop.get_footprint(), prop.definition.radiation_reach, prop.definition.radiation)


func _on_prop_removed(prop: PropData.Prop) -> void:
	_by_prop.erase(prop)
