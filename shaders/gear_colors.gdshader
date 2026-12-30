shader_type canvas_item;
// Shows what the player wears. Each palette has the colors of the player's sheets
// in its first row, and those of one kind of gear in every other row.

uniform sampler2D outfit : filter_nearest;
uniform sampler2D backpack : filter_nearest;
uniform sampler2D tool : filter_nearest;
uniform int outfit_row = 0;
uniform int backpack_row = 0;
// 0 in sheets without a tool, because the mask has one of its colors.
uniform int tool_row = 0;

// Less than half of the smallest step between two colors.
const float ALMOST_SAME = 0.0015;

vec3 swap(vec3 color, sampler2D palette, int row) {
	if (row > 0) {
		for (int column = 0; column < textureSize(palette, 0).x; column++) {
			vec3 difference = abs(color - texelFetch(palette, ivec2(column, 0), 0).rgb);
			if (max(difference.r, max(difference.g, difference.b)) < ALMOST_SAME) {
				return texelFetch(palette, ivec2(column, row), 0).rgb;
			}
		}
	}
	return color;
}

void fragment() {
	// Before the color of the node, which COLOR already has in it.
	vec3 before = texture(TEXTURE, UV).rgb;
	vec3 after = swap(before, outfit, outfit_row);
	if (after == before) {
		after = swap(before, backpack, backpack_row);
	}
	if (after == before) {
		after = swap(before, tool, tool_row);
	}
	if (after != before) {
		COLOR.rgb = after;
	}
}
