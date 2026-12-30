shader_type canvas_item;
// Leaves out everything on land that the player hasn't explored.

#include "res://shaders/explored.gdshaderinc"

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	if (!is_explored(world)) {
		discard;
	}
}
