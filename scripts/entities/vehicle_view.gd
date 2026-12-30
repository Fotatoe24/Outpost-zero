class_name VehicleView
extends Sprite2D
## One vehicle and its light. Only looks at the simulation.

const LIGHT_COLOR := Color("fff0c4")

var vehicle: Vehicle

var _light := PointLight2D.new()


func setup(p_vehicle: Vehicle) -> void:
	vehicle = p_vehicle
	var definition: VehicleDefinition = vehicle.definition
	texture = definition.sheet
	hframes = Vehicle.DIRECTIONS
	vframes = definition.row_count
	centered = false
	var frame_size := Vector2(get_frame_size(definition))
	offset = Vector2(-frame_size.x / 2.0, definition.ground_pixels - frame_size.y)
	_light.texture = Building.get_light_texture()
	_light.blend_mode = Light2D.BLEND_MODE_MIX
	_light.scale = Vector2(1.0, 0.5) * vehicle.settings.light_tiles * 2.0 * Grid.TILE_SIZE.x / _light.texture.get_width()
	_light.hide()
	add_child(_light)


static func get_frame_size(definition: VehicleDefinition) -> Vector2i:
	return Vector2i(definition.sheet.get_size()) / Vector2i(Vehicle.DIRECTIONS, definition.row_count)


static func get_row(p_vehicle: Vehicle, is_driven: bool) -> int:
	var definition: VehicleDefinition = p_vehicle.definition
	if p_vehicle.is_wreck():
		return definition.wreck_row
	if is_driven and definition.driven_row >= 0:
		return definition.driven_row
	return definition.loaded_row if definition.loaded_row >= 0 and p_vehicle.cargo.get_total() > 0 else 0


## Call once per frame.
func update(simulation: Simulation, tick_fraction: float) -> void:
	var is_driven: bool = simulation.vehicles.driven == vehicle
	visible = is_driven or simulation.exploration.is_explored(vehicle.get_tile())
	if not visible:
		return
	# Automatic ones only move in ticks.
	var place: Vector2 = vehicle.position
	if vehicle.route != null:
		place = vehicle.last_position.lerp(place, tick_fraction)
	position = Grid.grid_to_screen(place)
	frame_coords = Vector2i(vehicle.get_column(), get_row(vehicle, is_driven))
	var darkness: float = simulation.clock.get_darkness()
	_light.visible = vehicle.has_lights and not vehicle.is_wreck() and darkness > 0.0
	if _light.visible:
		_light.color = Color.WHITE.lerp(LIGHT_COLOR, darkness)
		var ahead: Vector2 = place + vehicle.get_direction() * vehicle.settings.light_ahead_tiles
		_light.position = Grid.grid_to_screen(ahead) - position


## Whether its picture is at a point of the world.
func covers_point(point: Vector2) -> bool:
	return visible and get_rect().has_point(to_local(point)) and is_pixel_opaque(to_local(point))
