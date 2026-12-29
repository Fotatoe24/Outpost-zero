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

The factory prototype (tech stack document, section 7) and MVP steps 1 (gathering, building costs, Workbench), 2 (objectives, clearer UI), 3 (day and night, basic survival) and 4 (automated food and water) are complete.

- **World:** 128x128 tiles in 32x32 chunks, loaded around the player and the camera. Dirt ground with one iron and one coal deposit patch.
- **Day and night:** 10 minutes of game time, 7 of day from 06:00 and 3 of night from 22:48. Working smelters, lit campfires and shelters give light.
- **Survival:** health, food, water and warmth, 0 to 100. All balance values are in `data/survival.tres`. Warmth drops only at night, more than 5 tiles from a lit campfire or a shelter. A need at 0 drains health. Death costs 20% of carried items and never harms buildings.
- **Gathering:** trees, rocks, scrap piles and berry bushes (`data/resources`) in the same layout every game, never touching each other so they can't trap the player. Empty ones return after 5 minutes of game time, unless the player or a building is on the tile. Deposits can be mined by hand and never run out.
- **Buildings:** drill and smelter (2x2), Workbench, storage, generator, conveyor, campfire, Water Collector and Water Purifier (1x1), shelter and farm (2x2). The build bar sorts them by `category`. Definitions, including costs, are in `data/buildings`.
- **Costs:** paid from the player's inventory and refunded in full on removal. Buildings placed with free building refund nothing.
- **Workbench:** 2 iron ingots into 1 Mechanical Component, no power, loaded and emptied by hand only (`hand_loaded`).
- **Survival buildings:** campfires burn 1 wood per minute and are loaded by hand. Water Collectors make 1 untreated water per 20 seconds without power. The player sleeps beside a shelter at night at 10x speed, and comes back to the newest one after dying.
- **Food and water:** farms turn 2 untreated water into 2 food in 4 minutes without power, using 1 water per 2 minutes and pausing without it. Water Purifiers make clean water, which costs no health. Shelters hold 10 food and 10 clean water, which the player uses automatically within 8 tiles when below 50.
- **Production:** drills mine the deposit they stand on, smelters turn iron ore into ingots, generators burn coal. Recipes are in `data/recipes`.
- **Power:** generators with coal and overlapping ranges form one network. In a shortage, the oldest buildings (lowest IDs) are served first.
- **Conveyors:** 1 tile per second, 2 items per tile, with corners, side joins and queues. Machines only load belts that point directly away from them.
- **Player:** eight-direction movement, unlimited inventory, starts with nothing, uses buildings within 3 tiles and gathers within 1 (`data/player.tres`).
- **Objectives:** 21 steps in `data/objectives`, from gathering wood to a full day without eating or drinking by hand. That day is any 10 minutes in a row, and shelters must supply both food and water in it. Saves refer to them by ID, so their order can change. Everything counts from the start of the game and in any order, and completed ones stay completed.
- **Production info:** rates over the last 60 game seconds, reasons for stopped or slow machines, status icons, and a factory overview.

Not built yet: research, and everything else in the design document.

## Controls

| Input | Action |
|---|---|
| WASD or arrow keys | Walk (also returns the camera to the player) |
| E (hold) | Gather from the nearest tree, rock, scrap pile, berry bush or deposit, or sleep beside a shelter at night |
| 1 / 2 | Eat / drink (clean water first) |
| Mouse wheel | Zoom |
| Left click | Place the selected building, or open a nearby building's panel |
| Left click and drag | Place a line of conveyors |
| R | Rotate conveyors |
| X | Remove the building under the mouse, and take its items and cost |
| Right click or Esc | Leave build mode, close panels |
| Tab | Factory overview |
| T | Toggle 10x speed, for testing |
| O | Hide or show the objectives |
| F1 | List of all controls |
| F2 | Toggle free building, for testing (debug builds only) |
| F6 / F9 | Save / load |

## Code structure

- `Simulation` owns all game state and advances only through `tick()`, 10 times per game second. `SimulationRunner` calls it.
- `DayClock` counts the time and `Survival` holds the needs, as whole numbers so that saving never changes them. `Simulation` ticks both.
- Recipes longer than the measured minute get their rates from the time worked (`Diagnostics.get_cycles`), not from completed cycles.
- `BuildingDefinition.supply_capacity` makes a building hold supplies with a limit per item. Buildings that only keep items have a `MachineState` but no status, so use `is_running()` for light and warmth.
- New gatherable types have a `share` of 0 and an `added_chance`. They are scattered after the older ones, which must never move, because saves refer to their tiles.
- Scenes and UI read the simulation and never keep their own copy of its state. `Diagnostics` holds the rate and explanation logic the UI shows.
- Place buildings through `Simulation.place_building()`, which checks and takes the cost. `BuildingData.place()` skips both.
- `ObjectiveProgress` counts events under names such as `gathered_wood`; objectives refer to those names. Move the player's items into machines with `Simulation.insert_items()`, so that they are counted.
- UI text sizes and panel colors come from `scenes/ui/theme.tres`. The controls list is in `ControlsPanel`; update it when controls change.
- All grid/screen conversion goes through `Grid`.
- Load data resources on first use, as the catalogs do. Preloading them in scripts can run before their class has compiled, which loses their script.

## Tests

Run from the project folder. The exit code is the number of failures.

- `godot --headless --path . -s res://tests/test_overview_totals.gd`
- `godot --headless --fixed-fps 60 --path . -s res://tests/test_gathering_and_costs.gd`
- `godot --headless --fixed-fps 60 --path . -s res://tests/test_first_drill.gd` plays from an empty inventory to a first drill
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_objectives.gd`
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_all_objectives.gd` plays through every objective
- `godot --headless --path . -s res://tests/test_survival.gd` checks every survival rule and saves
- `godot --headless --path . -s res://tests/test_food_and_water.gd` includes a supply chain that runs for three days
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_careful_player.gd` plays five days carefully and one carelessly
- `godot --path . -s res://tests/test_ui_layout.gd -- <folder>` checks for overlaps at 1280x720 and 1920x1080. Needs a window, and saves screenshots if given a folder

## Saves

- Versioned JSON at `user://buildings.json`, currently version 8 (`SaveManager.VERSION`).
- 1: buildings. 2: machine contents and player inventory. 3: items on belts. 4: production history. 5: gatherables that aren't full, and which buildings were free. 6: objective progress, items the player has had, and which machine inputs came by conveyor. 7: time of day, needs, and whether the player has survived the night so far. 8: shelter supplies, and the time without eating or drinking by hand.
- Older versions must always load. When the format changes, raise the version and convert old saves in `SaveManager._upgrade`.
- Invalid saves are rejected without changing the running game.
