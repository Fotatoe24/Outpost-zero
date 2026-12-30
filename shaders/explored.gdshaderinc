// Finds out whether the player has been somewhere, from a picture with one pixel
// per tile. Positions are pixels of the world.
uniform sampler2D explored_tiles : filter_nearest, repeat_disable;
// The first tile of the picture.
uniform vec2 first_tile;

// The same as Grid.screen_to_grid.
vec2 to_grid(vec2 world) {
	float across = world.x / 32.0 - 1.0;
	float down = world.y / 16.0;
	return vec2(down + across, down - across) * 0.5;
}

bool is_explored(vec2 world) {
	vec2 place = (to_grid(world) - first_tile) / vec2(textureSize(explored_tiles, 0));
	if (any(lessThan(place, vec2(0.0))) || any(greaterThanEqual(place, vec2(1.0)))) {
		return false;
	}
	return texture(explored_tiles, place).r > 0.0;
}
