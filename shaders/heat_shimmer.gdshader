shader_type canvas_item;
// Moves what is below it a little to the sides, in rising waves. The picture of
// the screen already has its light.
render_mode unshaded;

#include "res://shaders/explored.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
// In pixels of the world.
uniform float strength;
// In seconds. Stands still while the game is paused.
uniform float time;
uniform float wave_height = 26.0;
uniform float waves_per_second = 0.5;

varying vec2 world;
varying float pixels;

void vertex() {
	world = VERTEX;
	// How large a pixel of the world is on the screen.
	pixels = length((CANVAS_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xy);
}

void fragment() {
	if (!is_explored(world)) {
		discard;
	}
	float wave = sin((world.y / wave_height + time * waves_per_second) * TAU + world.x * 0.02);
	wave *= 0.6 + 0.4 * sin(world.x * 0.045 - time * 0.7);
	COLOR = vec4(texture(screen, SCREEN_UV + vec2(wave * strength * pixels * SCREEN_PIXEL_SIZE.x, 0.0)).rgb, 1.0);
}
