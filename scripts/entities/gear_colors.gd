class_name GearColors
extends RefCounted
## Colors pictures of the player like the gear they wear.

const SHADER := preload("res://shaders/gear_colors.gdshader")
const PALETTES: Dictionary[StringName, Texture2D] = {
	&"outfit": preload("res://assets/sprites/Update1_Gear/palette_outfit.png"),
	&"backpack": preload("res://assets/sprites/Update1_Gear/palette_backpack.png"),
	&"tool": preload("res://assets/sprites/Update1_Gear/palette_tool.png"),
}


static func create_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for palette: StringName in PALETTES:
		material.set_shader_parameter(palette, PALETTES[palette])
	return material


## `tool` is the slot of the tool in the picture, or empty if there is none.
static func update(material: ShaderMaterial, gear: Gear, tool: StringName) -> void:
	material.set_shader_parameter(&"outfit_row", _get_row(gear, Gear.BODY))
	material.set_shader_parameter(&"backpack_row", _get_row(gear, Gear.BACK))
	material.set_shader_parameter(&"tool_row", _get_row(gear, tool))


static func _get_row(gear: Gear, slot: StringName) -> int:
	var piece: Gear.Piece = gear.get_worn(slot)
	return piece.item.gear.palette_row if piece != null else 0
