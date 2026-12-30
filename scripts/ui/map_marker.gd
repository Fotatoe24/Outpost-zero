class_name MapMarker
extends Control
## One of the signs on the map, for its legend. Also draws them on the map.

enum Kind { PLAYER, BUILDING, PATCH, RICH_PATCH, RUIN, SEARCHED_RUIN, SHELTER, MARKER, DEATH, UNKNOWN, RADIATION, VEHICLE }

const SIDE := 20.0
const RUIN_ICON: Texture2D = preload("res://assets/sprites/icon_ruin.png")
const RADIATION_ICON: Texture2D = preload("res://assets/sprites/Update2_Dangerous_Places/icon_radiation.png")
const VEHICLE_ICON: Texture2D = preload("res://assets/sprites/Update3_Vehicles/item_wheel.png")
const BACK_COLOR := Color("1b1e24")

var _kind: Kind
var _icon: Texture2D


## `icon` is the item of a patch.
func _init(kind: Kind, icon: Texture2D = null) -> void:
	_kind = kind
	_icon = icon
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	# The flag of a marker stands above its place.
	var place: Vector2 = size / 2.0 + (Vector2(0.0, SIDE * 0.4) if _kind == Kind.MARKER else Vector2.ZERO)
	draw_on(self, _kind, place, SIDE, _icon)


static func draw_on(canvas: CanvasItem, kind: Kind, center: Vector2, side: float, icon: Texture2D = null) -> void:
	var half: float = side / 2.0
	match kind:
		Kind.PLAYER:
			canvas.draw_circle(center, half * 0.55, BACK_COLOR)
			canvas.draw_circle(center, half * 0.35, UiColors.GREEN)
		Kind.BUILDING:
			_draw_diamond(canvas, center, half * 0.6, MapPicture.BUILDING_COLOR)
		Kind.PATCH, Kind.RICH_PATCH:
			_draw_badge(canvas, center, side, UiColors.GOLD if kind == Kind.RICH_PATCH else UiColors.DIM, icon)
		Kind.RUIN, Kind.SEARCHED_RUIN:
			var is_searched: bool = kind == Kind.SEARCHED_RUIN
			_draw_badge(canvas, center, side, UiColors.DIM.darkened(0.4) if is_searched else UiColors.BLUE, RUIN_ICON)
		Kind.RADIATION:
			_draw_badge(canvas, center, side, UiColors.RED, RADIATION_ICON)
		Kind.VEHICLE:
			_draw_badge(canvas, center, side, UiColors.ORANGE, VEHICLE_ICON)
		Kind.SHELTER:
			_draw_badge(canvas, center, side, UiColors.GREEN, null)
			_draw_house(canvas, center, half * 0.6, UiColors.GREEN)
		Kind.MARKER:
			# The tip points at the place.
			var flag := PackedVector2Array([
				center, center + Vector2(-half * 0.6, -half * 0.8), center + Vector2(-half * 0.6, -half * 1.6),
				center + Vector2(half * 0.6, -half * 1.6), center + Vector2(half * 0.6, -half * 0.8),
			])
			_draw_sign(canvas, flag, UiColors.ORANGE)
		Kind.UNKNOWN:
			_draw_badge(canvas, center, side, UiColors.RED, null)
			var font: Font = ThemeDB.get_project_theme().default_font
			var font_size := int(side * 0.75)
			var width: float = font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
			var place := Vector2(-width, font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
			canvas.draw_string(font, (center + place).round(), "?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, UiColors.TEXT)
		Kind.DEATH:
			for direction: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0)]:
				canvas.draw_line(center - direction * half * 0.6, center + direction * half * 0.6, BACK_COLOR, half * 0.7)
			for direction: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0)]:
				canvas.draw_line(center - direction * half * 0.5, center + direction * half * 0.5, UiColors.RED, half * 0.35)


## A round sign with an icon, if there is one.
static func _draw_badge(canvas: CanvasItem, center: Vector2, side: float, color: Color, icon: Texture2D) -> void:
	canvas.draw_circle(center, side / 2.0, color)
	canvas.draw_circle(center, side / 2.0 - 2.0, BACK_COLOR)
	if icon != null:
		var icon_size := Vector2(side, side) * 0.8
		canvas.draw_texture_rect(icon, Rect2(center - icon_size / 2.0, icon_size), false)


static func _draw_house(canvas: CanvasItem, center: Vector2, half: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -half), center + Vector2(half, 0.0), center + Vector2(half * 0.65, 0.0),
		center + Vector2(half * 0.65, half * 0.8), center + Vector2(-half * 0.65, half * 0.8),
		center + Vector2(-half * 0.65, 0.0), center + Vector2(-half, 0.0),
	]), color)


## With a dark edge, so that it can be seen on any ground.
static func _draw_sign(canvas: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	canvas.draw_colored_polygon(points, color)
	points.append(points[0])
	canvas.draw_polyline(points, BACK_COLOR, 1.5)


static func _draw_diamond(canvas: CanvasItem, center: Vector2, half: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -half), center + Vector2(half, 0.0),
		center + Vector2(0.0, half), center + Vector2(-half, 0.0),
	]), color)
