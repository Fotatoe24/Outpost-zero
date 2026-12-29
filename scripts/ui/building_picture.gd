class_name BuildingPicture
extends RefCounted
## Cuts one frame out of a building's sprite sheet, without the empty space around
## it.

## Sheet -> what the building covers in its first frame.
static var _areas: Dictionary[Texture2D, Rect2] = {}


static func get_frame(sheet: Texture2D, frame_count: int, frame: int = 0) -> AtlasTexture:
	var width: float = float(sheet.get_width()) / frame_count
	if not _areas.has(sheet):
		_areas[sheet] = _find_area(sheet, Rect2(0.0, 0.0, width, sheet.get_height()))
	var picture := AtlasTexture.new()
	picture.atlas = sheet
	picture.region = _areas[sheet]
	picture.region.position.x += frame * width
	return picture


## What a placed building looks like now.
static func get_current(machine: MachineState) -> AtlasTexture:
	var building: PlacedBuilding = machine.building
	var definition: BuildingDefinition = building.definition
	if machine.is_battery():
		return get_frame(building.get_sprites()[0], definition.frame_count, Building.get_charge_frame(machine))
	if machine.is_running() and building.get_working_sprite() != null:
		return get_frame(building.get_working_sprite(), definition.working_frame_count)
	if not definition.growth_sprites.is_empty():
		return get_frame(definition.growth_sprites.back(), 1)
	return get_frame(building.get_sprites()[building.rotation], definition.frame_count)


static func _find_area(sheet: Texture2D, frame: Rect2) -> Rect2:
	var image: Image = sheet.get_image()
	if image == null or image.is_empty():
		return frame
	var area := Rect2(image.get_region(frame).get_used_rect())
	return area if area.has_area() else frame
