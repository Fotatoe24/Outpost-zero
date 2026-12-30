class_name WeatherView
extends Node2D
## Rain, dust, snow and heat, drawn over the visible part of the world that the
## player has explored. Only displays the simulation.

const FADE_SECONDS := 5.0
## Particles come in from outside the screen, in pixels.
const MARGIN := 64.0
## Sways, and times that particles fade in and out, per second.
const SWAY_SPEED := 0.3
const GLIMMER_SPEED := 0.25
## Chunks around the middle of the screen in the picture of what is explored, to
## each side. More than ever fit on it.
const MASK_RADIUS := 3
## How much lower each cloud is than the last, as a share of the height.
const CLOUD_STEP := 0.62
const CLOUD_IMAGE_SIZE := Vector2i(96, 48)

@export var runner: SimulationRunner
@export var shimmer: HeatShimmer

## What is shown, which stays until it has faded out.
var _shown: WeatherDefinition = null
## From 0 to 1.
var _strength: float = 0.0
var _time: float = 0.0
var _cloud: ImageTexture
## One pixel per tile: whether it is explored.
var _mask: ImageTexture
var _mask_chunk: Vector2i
var _is_mask_outdated: bool = true


func _ready() -> void:
	# Clouds are small pictures that are drawn large.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_cloud = ImageTexture.create_from_image(_create_cloud())
	var exploration: Exploration = runner.simulation.exploration
	exploration.revealed.connect(func(_tiles: Array[Vector2i]) -> void: _is_mask_outdated = true)
	exploration.replaced.connect(func() -> void: _is_mask_outdated = true)
	hide()


func _process(delta: float) -> void:
	_time += delta
	var current: Weather.Event = runner.simulation.weather.current
	var definition: WeatherDefinition = current.definition if current != null else null
	if _strength == 0.0:
		_shown = definition
	var target: float = 1.0 if _shown != null and _shown == definition else 0.0
	_strength = move_toward(_strength, target, delta / FADE_SECONDS)
	visible = _shown != null
	shimmer.show_strength(_shown.shimmer_pixels * _strength if visible else 0.0, _time)
	if visible:
		_update_mask()
		queue_redraw()


func get_shown() -> WeatherDefinition:
	return _shown


## Makes the picture of the chunks around the middle of the screen again, if it
## isn't the same as before.
func _update_mask() -> void:
	var middle: Vector2i = Grid.tile_to_chunk(Grid.screen_to_tile(Grid.get_visible_area(self, 0.0).get_center()))
	if middle == _mask_chunk and not _is_mask_outdated:
		return
	_mask_chunk = middle
	_is_mask_outdated = false
	var side: int = (2 * MASK_RADIUS + 1) * Grid.CHUNK_SIZE
	var image: Image = Image.create(side, side, false, Image.FORMAT_L8)
	var part := Rect2i(Vector2i.ZERO, Vector2i(Grid.CHUNK_SIZE, Grid.CHUNK_SIZE))
	var first: Vector2i = middle - Vector2i(MASK_RADIUS, MASK_RADIUS)
	for y: int in 2 * MASK_RADIUS + 1:
		for x: int in 2 * MASK_RADIUS + 1:
			var tiles: PackedByteArray = runner.simulation.exploration.get_chunk(first + Vector2i(x, y))
			if not tiles.is_empty():
				var chunk: Image = Image.create_from_data(part.size.x, part.size.y, false, Image.FORMAT_L8, tiles)
				image.blit_rect(chunk, part, Vector2i(x, y) * Grid.CHUNK_SIZE)
	if _mask == null:
		_mask = ImageTexture.create_from_image(image)
	else:
		_mask.update(image)
	for item: CanvasItem in [self, shimmer]:
		(item.material as ShaderMaterial).set_shader_parameter("explored_tiles", _mask)
		(item.material as ShaderMaterial).set_shader_parameter("first_tile", Vector2(Grid.chunk_to_tile(first)))


func _draw() -> void:
	var area: Rect2 = Grid.get_visible_area(self, MARGIN)
	draw_rect(area, Color(_shown.tint, _shown.tint.a * _strength))
	_draw_clouds()
	var direction: Vector2 = _shown.particle_velocity.normalized()
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for index: int in _shown.particle_count:
		var place := Vector2(_get_share(index, 1), _get_share(index, 2)) * area.size
		place += _shown.particle_velocity * lerpf(_shown.particle_speeds.x, _shown.particle_speeds.y, _get_share(index, 3)) * _time
		place.x += sin((_time * SWAY_SPEED + _get_share(index, 4)) * TAU) * _shown.particle_sway
		place = _wrap(place, area)
		points.append(place)
		points.append(place + direction * lerpf(_shown.particle_lengths.x, _shown.particle_lengths.y, _get_share(index, 5)))
		var alpha: float = _shown.particle_color.a * _strength
		if _shown.particles_glimmer:
			alpha *= 0.5 + 0.5 * sin((_time * GLIMMER_SPEED + _get_share(index, 6)) * TAU)
		colors.append(Color(_shown.particle_color, alpha))
	if not points.is_empty():
		draw_multiline_colors(points, colors, _shown.particle_width)


func _draw_clouds() -> void:
	var area: Rect2 = Grid.get_visible_area(self, 0.0)
	# Room for a whole cloud outside, so that none appears on the screen.
	area = area.grow_individual(_shown.cloud_size.x, _shown.cloud_size.y, 0.0, 0.0)
	for index: int in _shown.cloud_count:
		# As far apart as possible, and equally fast, so that they stay apart.
		var place := Vector2(float(index) / _shown.cloud_count, fposmod(index * CLOUD_STEP, 1.0)) * area.size
		place += _shown.cloud_velocity * _time
		var color := Color(_shown.cloud_color, _shown.cloud_color.a * _strength)
		draw_texture_rect(_cloud, Rect2(_wrap(place, area), _shown.cloud_size), false, color)


## Fixed to the ground, not to the screen, so they pass by when the camera moves.
static func _wrap(place: Vector2, area: Rect2) -> Vector2:
	return area.position + (place - area.position).posmodv(area.size)


## White, with soft and uneven edges.
static func _create_cloud() -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 1
	noise.frequency = 0.05
	var image: Image = Image.create(CLOUD_IMAGE_SIZE.x, CLOUD_IMAGE_SIZE.y, false, Image.FORMAT_RGBA8)
	for y: int in CLOUD_IMAGE_SIZE.y:
		for x: int in CLOUD_IMAGE_SIZE.x:
			var from_middle: Vector2 = Vector2(x + 0.5, y + 0.5) / Vector2(CLOUD_IMAGE_SIZE) * 2.0 - Vector2.ONE
			var edge: float = 1.0 - smoothstep(0.2, 1.0, from_middle.length())
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, edge * clampf(0.65 + noise.get_noise_2d(x, y), 0.0, 1.0)))
	return image


## A number from 0 to 1 that is always the same.
static func _get_share(index: int, salt: int) -> float:
	return (Grid.hash_tile(Vector2i(index, 0), salt) % 10000) / 10000.0
