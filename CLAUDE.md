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

## Current state

The factory prototype (tech stack document, section 7) is complete.

- **World:** 128x128 tiles in 32x32 chunks, loaded around the player and the camera. Dirt ground with one iron and one coal deposit patch.
- **Buildings:** drill and smelter (2x2), storage, generator and conveyor (1x1). Definitions are in `data/buildings`.
- **Production:** drills mine the deposit they stand on, smelters turn iron ore into ingots, generators burn coal. Recipes are in `data/recipes`.
- **Power:** generators with coal and overlapping ranges form one network. In a shortage, the oldest buildings (lowest IDs) are served first.
- **Conveyors:** 1 tile per second, 2 items per tile, with corners, side joins and queues. Machines only load belts that point directly away from them.
- **Player:** eight-direction movement, unlimited inventory, starts with 20 coal, uses buildings within 3 tiles (`data/player.tres`).
- **Production info:** rates over the last 60 game seconds, reasons for stopped or slow machines, status icons, and a factory overview.

Not built yet: costs, gathering, survival, research, and everything else in the design document.

## Controls

| Input | Action |
|---|---|
| WASD or arrow keys | Walk (also returns the camera to the player) |
| Mouse wheel | Zoom |
| Left click | Place the selected building, or open a nearby building's panel |
| Left click and drag | Place a line of conveyors |
| R | Rotate conveyors |
| X | Remove the building under the mouse and take its items |
| Right click or Esc | Leave build mode, close panels |
| Tab | Factory overview |
| T | Toggle 10x speed, for testing |
| F6 / F9 | Save / load |

## Code structure

- `Simulation` owns all game state and advances only through `tick()`, 10 times per game second. `SimulationRunner` calls it.
- Scenes and UI read the simulation and never keep their own copy of its state. `Diagnostics` holds the rate and explanation logic the UI shows.
- All grid/screen conversion goes through `Grid`.
- Load data resources on first use, as the catalogs do. Preloading them in scripts can run before their class has compiled, which loses their script.

## Tests

Run from the project folder. The exit code is the number of failures.

`godot --headless --path . -s res://tests/test_overview_totals.gd`

## Saves

- Versioned JSON at `user://buildings.json`, currently version 4 (`SaveManager.VERSION`).
- 1: buildings. 2: machine contents and player inventory. 3: items on belts. 4: production history.
- Older versions must always load. When the format changes, raise the version and convert old saves in `SaveManager._upgrade`.
- Invalid saves are rejected without changing the running game.
