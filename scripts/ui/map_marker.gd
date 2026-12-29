class_name MapMarker
extends Control
## One of the signs on the map, for its legend. Also draws them on the map.

enum Kind { PLAYER, BUILDING, PATCH, RICH_PATCH, RUIN, SEARCHED_RUIN }

const SIDE := 20.0
const RUIN_ICON: Texture2D = preload("res://assets/sprites/icon_ruin.png")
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
	draw_on(self, _kind, size / 2.0, SIDE, _icon)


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


## A round sign with an icon, if there is one.
static func _draw_badge(canvas: CanvasItem, center: Vector2, side: float, color: Color, icon: Texture2D) -> void:
	canvas.draw_circle(center, side / 2.0, color)
	canvas.draw_circle(center, side / 2.0 - 2.0, BACK_COLOR)
	if icon != null:
		var icon_size := Vector2(side, side) * 0.8
		canvas.draw_texture_rect(icon, Rect2(center - icon_size / 2.0, icon_size), false)


static func _draw_diamond(canvas: CanvasItem, center: Vector2, half: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -half), center + Vector2(half, 0.0),
		center + Vector2(0.0, half), center + Vector2(-half, 0.0),
	]), color)
