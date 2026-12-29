# Outpost Zero

2D isometric industrial automation and survival game. Single-player, Windows PC.

- Game design: `docs/Outpost_Zero_GDD.md`
- Tech stack and architecture: `docs/Outpost_Zero_Tech_Stack.md`

## Project rules

- Godot 4.4.1, Compatibility renderer, typed GDScript.
- Use `TileMapLayer`, not the old `TileMap` node.
- Isometric diamond grid, 64x32 px tiles.
- Pixel art: nearest texture filtering, no smoothing.
- Simulation code never depends on scenes, visuals or loaded chunks.
- Machines and recipes are defined as data, not hardcoded.
- Only build what the current step asks for.
