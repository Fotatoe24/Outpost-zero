# Outpost Zero

2D isometric industrial automation and survival game. Single-player, Windows PC.

- Game design: `docs/Outpost_Zero_GDD.md`
- Story, with every text: `docs/STORY.md`
- Tech stack and architecture: `docs/Outpost_Zero_Tech_Stack.md`

## Project rules

- Godot 4.4.1, Compatibility renderer, typed GDScript.
- Use `TileMapLayer`, not the old `TileMap` node.
- Isometric diamond grid, 64x32 px tiles.
- Pixel art: nearest texture filtering, no smoothing.
- Simulation code never depends on scenes, visuals or loaded chunks.
- Machines and recipes are defined as data, not hardcoded.
- Only build what the current step asks for.
- Numbers live in data.
- Old saves must load.
- Give plans in under 10 lines.
- After a task, run only the tests for the systems it changed, plus the save test (`tests/test_exploration.gd` for old saves, and `tests/test_worlds.gd` for generated worlds). Run all tests and the full playthrough only when the user says "full test".
- Commit locally, never push unless asked.
- Keep final replies under 10 lines: what changed and how to test it.

## Current state

The factory prototype (tech stack document, section 7) and MVP steps 1 (gathering, building costs, Workbench), 2 (objectives, clearer UI), 3 (day and night, basic survival), 4 (automated food and water), 5 (Woodcutter, Fuel, upgrades, machine settings) and 6 (research, all three tiers) are complete, and so are the menus, autosave and sound, the interface in the style of `docs/ui_mockup.png`, exploration, copper, steel and circuits, and the late game: the Advanced Generator, fast conveyors and the Beacon, the story, workers, and light combat.

- **World:** new games are 512x512 tiles, made from a seed that New Game shows and lets the player type. Every seed gives other regions, patches, ruins and plants. The start is always dirt with iron, coal, trees, rocks, scrap and berries nearby, and copper in a forest within 60 tiles. Farther out, patches get bigger and more often rich. At least 8 are copper, 4 of them large, more than 150 tiles away and in different directions, in forests or else in dirt. Patches of the same ore are at least 12 tiles apart. About 40 ruins, more than twice as dense in the ash. All numbers are in `data/world.tres`. 32x32 chunks, loaded around the player and the camera.
- **Roads and props:** only in games since save version 24. Older generated worlds keep theirs without them. Four long roads cross the map, 3 tiles wide, one within 25 tiles of the start, and others lead from them to about three quarters of the ruins. There are 1 or 2 railways, lines of pylons, fenced yards, and things beside the roads. About 60% of the land is more than 8 tiles from all of it. All numbers are in `data/dressing.tres`. People are 20% faster on roads. Roads, rails and decals can be built on.
- **Props** (`data/props`) are solid for all, and nobody attacks them. Holding E dismantles one for scrap, wood or steel, and it never returns. Toxic barrels take 2 health per second within 1.5 tiles.
- **Places:** only in worlds since save version 26, by roads and at least 60 tiles from the start. 3 or 4 each of hospital (rad pills, bandages, cloth), old warehouse (ingots, steel, components), research lab (circuits, and the last search finishes the current technology for free, or else the first available one) and power plant (steel, wire, and 3 radiation per second within 8 tiles, with signs before it). Each can be searched 3 times, and counts as one ruin.
- **Old pumps:** 5 to 7 beside roads in the same worlds. Holding E for 5 seconds with 4 components and 2 steel repairs one. It then makes 6 untreated water per minute without power, for hand or conveyor, and can't be removed.
- **Vehicles** (`data/vehicles`, all numbers in `data/vehicles.tres`): 6 wrecks of quads, 5 of pickups and 3 of cargo trucks beside the roads of new worlds, the first quad within 60 tiles of the start and the trucks more than 150 away. Older saves get them at the edge of the explored land. The quad is 2.5x as fast as walking and carries 40 kg, the pickup 2x and 200 kg, and the truck 1.5x and 600 kg, all 25% faster on roads. Solid things, buildings and conveyors stop them gently, but they drive through gates and onto loading docks. Nobody is stopped by a parked one, nothing can be built on it, and it never disappears. The player always gets out on a free tile.
- **Fuel for vehicles:** 1 lasts a quad 50 tiles, a pickup 30 and a truck 20, only while they move. It is added by hand, in a garage or at a loading dock.
- **Vehicle parts:** engine, battery, wheels, tank and body, from 0 to 100%. It only drives with all five. A weak engine is slower (50% at 0), a battery below 50% may not start at night or in a cold snap, wheels below 50% are half as fast in the ash, a leaking tank burns up to 2x as much, and a broken body carries down to half. Wrecks miss 2 or 3. Parts are made in the Assembler after Mechanics, and repairing one costs half of that, scaled by the damage. Only hitting enemies wears something down: 1% of the body for 20 damage.
- **Garage** (3x3, 30 kW, after Mechanics): works on vehicles parked within 2 tiles. In 10 seconds each, it installs missing parts and replaces those below 80% with new ones, and then adds Fuel, 10 at a time. Parts and Fuel come by conveyor or by hand. Two garages never work on the same vehicle.
- **Loading dock** (2x2, no power, after Mechanics): loads a vehicle parked on or beside it from conveyors, or unloads it to conveyors, 5 items per second, chosen in its settings with a filter for all items or one. It holds 100 items. Fuel in it goes into the tank first, and with a filter 20 places are kept for Fuel. Docks have numbers.
- **Automatic trucks:** after Autonomous Transport, the Route tab in the window of a repaired cargo truck lets it drive by itself, and back, for free and with everything in it. It drives between a dock that loads and one that unloads, along a free way 2 tiles wide where the player has been, around buildings and parked vehicles, and also far from the player. It leaves when it is full (of the item of the filter), or when nothing came for 20 seconds, and only with enough Fuel for both ways. Without a way, Fuel, a working dock or a free one it stops, says why once, and tries again by itself. Automatic trucks drive through each other.
- **Ruined houses:** 2 to 4 beside a road, searched like ruins, with small loot and no logs or notes.
- **Older world:** games from before that keep theirs, 128x128 tiles and the same for all. The tests use it, too, because `main.tscn` started directly does. One iron and one coal patch at the start, 3 more of each farther away, and a rich one of each deep in the ash. 3 copper patches in the forest, 46 tiles or more from the start.
- **Regions** (`data/regions`): dirt, forest with more trees and berries, and ash wasteland with dead trees, more scrap and no berries. In the ash, water and warmth drop 1.5x as fast. In the older world, the forest is at the top and the ash at the bottom.
- **Exploration:** everything more than 12 tiles from where the player has been is dark, and can't be built on. Drills work 2x as fast on the rich patches (`data/exploration.tres`). Ruins (`data/ruins`, solid, 8 in the older world) are searched once by holding E for 5 seconds. Trucks give supplies, factories give components and ingots, and towers show the map within 25 tiles. Searched ones are darker. M opens a map with the patches, ruins, shelters and buildings found, which can be dragged and zoomed. Pointing at one shows its name and distance. The minimap under the clock makes room for a machine's window.
- **Travel:** a click on a shelter on the map goes there, if the player is within 3 tiles of another one and arrives before night. The screen turns black while 1 minute of game time per 100 tiles passes quickly, with needs and factories going on as usual (`data/player.tres`).
- **Markers:** the player places and names up to 20 on the map with a right click. The last death leaves one of its own, which doesn't count.
- **Day and night:** 10 minutes of game time, 7 of day from 06:00 and 3 of night from 22:48. Working smelters, lit campfires and shelters give light.
- **Weather:** only in new games, unless New Game turns it off. Older saves and the older world have none. One event every 1.5 to 2.5 days, 3 to 5 minutes long, the first on day 3 (`data/weather.tres`). Dust storm: solar panels make 30%. Cold snap: warmth drops 2x, also by day. Heatwave: water drops 2x. Rain: Water Collectors work 2x (`data/weather`). It is the same everywhere, but dust storms and cold snaps pass 1.5x as slowly while the player is in the ash. The box beside the clock counts down to the next one from a day ahead, and then to its end, in minutes and seconds at normal speed. A warning with a tip comes 10 minutes and again 1 minute before.
- **Survival:** health, food, water and warmth, 0 to 100. All balance values are in `data/survival.tres`. Warmth drops only at night or in a cold snap, more than 5 tiles from a lit campfire or a shelter. A need at 0 drains health. Death costs 20% of carried items and never harms buildings.
- **Gathering:** trees, rocks, scrap piles and berry bushes (`data/resources`) in the same layout every game, never touching each other so they can't trap the player. Empty ones return after 5 minutes of game time, unless the player or a building is on the tile. Deposits can be mined by hand and never run out.
- **Buildings:** drill, smelter, Assembler, Woodcutter, Kitchen, Chemistry Lab and Research Station (2x2), the defenses (1x1), Workbench, storage, generator, conveyor, splitter, power pole, battery, campfire, Water Collector, Water Purifier, Fast Conveyor and Fast Splitter (1x1), shelter, farm, Warehouse, solar panel, Advanced Generator, Loading Dock and Beacon (2x2), and Garage (3x3). The build bar sorts them by `category`. Definitions, including costs, are in `data/buildings`.
- **Costs:** paid from the player's inventory and refunded in full on removal. Buildings placed with free building refund nothing.
- **Workbench:** no power. Makes 1 Mechanical Component from 2 iron ingots, 1 Fuel from 2 wood, 4 ammo from 1 iron ingot or gear, chosen in its settings. Loaded and emptied by hand only (`hand_loaded`), until its upgrade connects conveyors.
- **Smelter:** makes iron (the default), copper (10 seconds each) or steel (2 iron ingots and 1 coal, 20 seconds), chosen in its settings.
- **Assembler:** 40 kW. Makes 2 wire from 1 copper ingot (5 seconds, the default), 1 circuit from 3 wire and 1 iron ingot (10 seconds), 1 Mechanical Component from 2 iron ingots (5 seconds), 4 ammo from 1 iron ingot (5 seconds), gear or vehicle parts.
- **Gear:** axe, pickaxe, body and back, made at the Workbench or Assembler in 10 seconds without research, and put on in the gear screen. Axes speed up trees, and pickaxes rocks, deposits and dismantling: scrap 1.25x, iron 1.6x, steel 2x, on top of Hand Tools. A patched coat makes warmth last 1.5x as long, and a work suit takes 30% off damage. Values are in `data/gear`, and recipes in `data/recipes`.
- **Cloth:** 3 from ruined houses, 4 from trucks and 1 from dismantled car wrecks.
- **Radiation:** from 0 to 100, hidden until the player first gets some. From patches of glowing ground deep in the ash (1.5 per second, less over 4 tiles around, only in worlds since save version 26, with signs before them) and toxic barrels (2 tiles, in all dressed worlds). It falls from 100 to 0 in 5 minutes elsewhere. Above 50 health recovers half as fast, and at 100 it drains in 2 minutes. The strongest source counts. Every deposit can be reached and mined without a suit, though some rich ones have a patch beside them. The edges of the screen glow green in it. Numbers are in `data/ailments.tres` and `data/places.tres`.
- **Injured:** after losing 15 health at once or without a 3 second pause to something that hits, which is only toxic barrels so far, the player walks 25% slower until a bandage. Dying cures it and radiation.
- **Medicine:** H uses a bandage (2 cloth) if injured, and else rad pills (50 less radiation) from 20 on.
- **Medkit:** restores 60 health and cures an injury, with a click on the health bar. H uses one for an injury if there is no bandage.
- **Kitchen** (2x2, 15 kW, after Cooking): 2 food and 1 clean water make 1 meal in 20 seconds. A meal gives 60 food and "Well fed", so gathering and walking is 10% faster for 5 minutes, which a second meal starts again and dying ends. F and shelters use meals first.
- **Chemistry Lab** (2x2, 25 kW, after Chemistry): 1 chemicals from 2 untreated water and 1 coal (15 seconds, the default), and from chemicals, in 10 seconds each, a medkit (2, and 2 cloth), rad pills (2, and 1 food) or 1 cloth (1, and 2 wood).
- **Detector:** 2 circuits and 2 components. It works while carried, clicks faster near a source, from 12 tiles on, and shows sources on the map and minimap.
- **Radiation suit:** body gear from 10 cloth, 4 steel and 2 circuits, lets 20% through. Radiation doesn't wear it down.
- **Weight:** every item has one (`data/items`). The player carries 40 kg, or 70, 110 or 160 with a small, medium or large backpack. With more they only walk slower, evenly down to 50% at twice the limit. What is worn doesn't count.
- **Wear:** tools lose 1% per 10 items gathered or props dismantled, and clothes 1% per hit, which toxic barrels count as once per second. Backpacks don't wear down. At 0% gear has half its effect, and never disappears. Within 3 tiles of a Workbench, Repair all repairs everything worn for half its cost, scaled by the damage and rounded up (`data/gear.tres`).
- **Gear shows:** the player wears the colors of the outfit, backpack and tool in every animation. Gear below 20% is named with an icon at the top left and marked in the gear screen.
- **Weight and wear** can be switched in New Game (on at first) and in the settings of a running game. Older saves have neither.
- **Inputs:** `input_capacity` is per item, so one can't take the space of another. Only the fuels of a generator share it. A mixed conveyor that ends in a machine still jams for good if it brings too much of one item, because nothing can pass the first item on it.
- **Woodcutter:** cuts real trees within 6 tiles, up to 4 wood per minute with 5 or more trees. 4 wood make 2 Fuel, which is what one generator burns per minute.
- **Undo:** Ctrl+Z undoes the last 20 placements and removals, a line of conveyors as one. A removed building comes back with its rotation, upgrades and settings for exactly what it gave back. What was inside stays with the player. Loading a game clears it.
- **Machine settings:** on or off, power priority (machines that use power) and output limit (machines that make items). Storage and shelters have none. Machines that are off or at their limit are not a problem and show no icon.
- **Research:** 29 technologies in three tiers (`data/technologies`), which unlock buildings, recipes and upgrades or have effects of their own. The one Research Station (40 kW, `max_count`) works on the technology chosen with Y, once it has received all its items. Switching or removing the station keeps items and progress with each technology. Electronics unlocks copper and the Assembler, and Metallurgy steel. Fast Logistics, Advanced Power and Signaling (the Beacon) cost steel and circuits. Mechanics (40 steel, 15 components) unlocks vehicle parts, the Garage and the Loading Dock. Autonomous Transport (60 steel, 40 circuits, after Autonomous Industry) unlocks automatic trucks. Defense, Lighting, Repair and Shock Defense unlock the defenses. Cooking (20 iron ingots, 20 food, after Agriculture) unlocks the Kitchen, and Chemistry (30 steel, 10 circuits, after Electronics and Metallurgy) the Chemistry Lab. Autonomous Industry needs the 15 others that need neither copper nor steel, but not Cooking or the defenses, and makes machines that make items 25% faster, not generators or campfires. Locks only stop placing, choosing and buying, never what is already in use.
- **Upgrades:** Workbench (conveyors), drill (4 ore per minute, 30 kW), smelter (2x as fast, 50 kW) and generator (100 kW), all unlocked by research.
- **Workers:** each shelter has 3 beds. From day 3, one worker comes every 2 days if a shelter has a free bed, 5 food (a meal counts as 2) and 5 clean water. At most 9, whose names, looks and arrival lines are in `data/workers.tres`. An Operator makes one machine 40% faster, a Farmer up to 3 farms within 6 tiles 50% faster, and a Hauler carries up to 4 of one item between two buildings within 30 tiles, at half the speed of the player, and takes 3 seconds to load and 3 to unload (`data/workers`). They work by day, sleep at night, and use 1 food and 1 clean water every 4 minutes from their shelter. They use meals first, and one lasts twice as long as food. Without them they stop, and leave after 2 days. They never die. What a hauler carries when the job ends goes to the player. New Game can turn them off. Older saves get them from the next morning.
- **Enemies:** only in Normal and Hard games, not in Peaceful ones. New Game asks (Normal at first), the settings of a running game can switch, and older saves are Peaceful. All numbers are in `data/combat.tres`, `data/enemies` and the buildings. In Hard ones the threat grows 2x as fast and enemies have 1.5x the health. The player can't be hurt, and workers near an attack hide in their shelter.
- **Rats:** 1 to 3 per night from day 4. They take up to 5 items from a conveyor in the dark, never step into light on their way, and drop everything when hit, for the player to walk over.
- **Attacks:** from day 6, every 2 to 4 days, from one side of the map. 4 to 10 mites bite the nearest machines, and go through walls only if there is no other way. 1 to 3 drones fly over everything, empty batteries and then attack turrets. They leave after 2 minutes. Warnings come 1 day and 1 minute before.
- **Threat:** from 0 to 100, built up by the smoke of working smelters and both generators, less 10% per minute. It decides how large and frequent attacks are, and from 20 on drones come. The factory overview shows it.
- **Damage:** buildings are never destroyed. At 0 health they stop working until they get at least 50 back, by holding E with a Mechanical Component or from a Repair Station. Removing one and undoing that keeps the damage.
- **Defenses:** gun turret (range 8, 1 ammo per shot, 20 damage per second), shock turret (25 kW, range 5, 2x damage to drones), wall, gate (opens for the player and workers), floodlight (5 kW, lights 8 tiles at night) and Repair Station (50 health per component in 5 seconds, range 8). Workbenches and Assemblers make 4 ammo from 1 iron ingot.
- **Survival buildings:** campfires burn 1 wood per minute and are loaded by hand. Water Collectors make 1 untreated water per 20 seconds without power. The player sleeps beside a shelter at night at 10x speed, and comes back to the newest one after dying.
- **Food and water:** farms turn 2 untreated water into 2 food in 4 minutes without power, using 1 water per 2 minutes and pausing without it. Water Purifiers make clean water, which costs no health. Shelters hold 10 food, 10 meals and 10 clean water, which the player uses automatically within 8 tiles when below 50.
- **Production:** drills mine the deposit they stand on, generators burn coal or Fuel, coal first. Recipes are in `data/recipes`.
- **Power:** running generators with overlapping ranges form one network. In a shortage, high priority is served first, then the oldest buildings (lowest IDs). Water Purifiers and Beacons start on High.
- **Advanced Generator:** 300 kW within 8 tiles, and burns 4 coal or Fuel per minute, twice as much as a generator.
- **Beacon:** 200 kW, only one. Once it has run for 10 minutes without a break, someone answers and the ending plays, but the game goes on. Any stop, also a tick without power, starts it over, except while something is broken or attackers are there, which only pauses it. Loading a save doesn't. While it runs, 3 waves come from different sides, each larger (`beacon_waves`). After that it needs no power.
- **Power poles:** link everything within 8 tiles into one network and power machines within 3. They work without fuel, but need a source somewhere.
- **Solar panels and batteries:** have no range, so they must stand in a generator's range or within 8 tiles of a pole. Panels give 25 kW by day and are used before fuel. Batteries give 20 kW for 3 minutes, only when the rest isn't enough. They charge from what running generators and panels have to spare, never start a generator, and after running empty wait for 10% charge.
- **Conveyors:** 1 tile per second, 2 items per tile, with corners, side joins and queues. Machines only load belts that point directly away from them.
- **Splitters:** take turns between the belts leading away, skip blocked ones, and take turns between the belts coming in. They hold up to 4 items and only connect to conveyors.
- **Fast conveyors and splitters:** 2 tiles per second, so 240 items per minute instead of 120. Both kinds connect to each other. A normal splitter passes at most 120 per minute to or from each belt, and a fast one keeps up with fast conveyors.
- **Storage:** holds 100 items, a Warehouse 500.
- **Player:** eight-direction movement, unlimited inventory, starts with nothing, uses buildings within 3 tiles and gathers within 1 (`data/player.tres`).
- **Objectives:** 42 steps, 2 fewer without vehicles, 2 fewer in games without workers, 1 fewer without wear and 3 fewer in worlds without places, in `data/objectives`, from gathering wood to a full day without eating or drinking by hand then Autonomous Industry, and last the Beacon. That day is any 10 minutes in a row, and shelters must supply both food and water in it. Saves refer to them by ID, so their order can change. Everything counts from the start of the game and in any order, and completed ones stay completed.
- **Story:** all texts are in `data/story.tres`, exactly as in `docs/STORY.md`. A new game opens with black screens that any key skips. Ruins give the 12 main logs in order, in a panel that doesn't pause the game, and found notes. Older worlds have few ruins, so each gives 2 logs there. The survivor writes entries at milestones. J opens the journal with everything found, sorted by who wrote it. In older saves, searched ruins count, and there is no opening.
- **Radio:** lines at milestones, above the messages for 6 seconds, one at a time, with static made in code. They wait for warnings about health.
- **Ending:** 40 seconds with the game paused, then the results. Any key skips to them. Finished games can watch it from the journal. After it, the objectives only say "Continue.", factory ruins that were found glow and smoke at night, and the radio speaks on five mornings. On the third, a tower appears far from the start, with an unknown marker on the map and the last log in it.
- **Story setting:** off means no opening, log panels, radio or unknown marker. The journal still collects everything, and the ending always plays.
- **Menus:** the game starts in the main menu. Esc closes what is open, and otherwise pauses. 3 save slots, and an autosave every 5 minutes, when the window closes and when leaving to the main menu (`data/saves.tres`). New Game asks for the seed, whether there are weather, workers, weight and wear, and how strong enemies are. Overwriting a slot, loading over a running game and replacing the autosave with a new game are confirmed first.
- **Interface:** item slots at the top left, tabs with building slots at the bottom, and a tooltip with the cost as have / need. Warnings and messages are on dark panels with an icon right above the tabs, and those about health have a red border. A machine's window shows its picture, status, reason and tip, input > progress > output, bars for its rates, and Take all, Fill and Settings. Storage shows its own items and the player's. Take all takes the products, or everything if the building makes nothing.
- **Sound:** effects are in `data/sounds`, named after their file in `assets/audio`. Machines with a `loop_sound` are heard while they work, the nearest 4 at once. Day and night ambience blend with the light (`data/audio.tres`). Volumes and fullscreen are kept in `user://settings.cfg`.
- **Animations:** the player chops, mines, picks, hammers, eats, drinks and collapses, and hits shake the target and show splinters or sparks. A swing takes about 0.5 seconds (`swing_seconds` in `data/player.tres`), and the last hit of an item is always when it is gathered. After dying, the player gets up at the shelter once the collapse has been seen.
- **Effects:** smoke from working chimneys, a soft glow around working machines at night, "+1 wood" texts, new buildings that pop up, and a small screen shake for 2x2 buildings, which the settings can turn off.
- **Production info:** rates over the last 60 game seconds, reasons for stopped or slow machines, status icons, and a factory overview with a graph of what was made of each item in the last 10 minutes.

Not built yet: everything else in the design document.

## Controls

| Input | Action |
|---|---|
| WASD or arrow keys | Walk (also returns the camera to the player) |
| E (hold) | Hit an enemy, repair a damaged building with a Mechanical Component, dismantle a prop, repair an old pump, gather from the nearest tree, rock, scrap pile, berry bush or deposit, search a ruin, or sleep beside a shelter at night |
| E | Get into a vehicle, and out again. Beside a wreck, look at its parts |
| W / S / A and D | In a vehicle: drive / brake and go back / steer |
| L | Vehicle lights |
| F / G | Eat / drink (clean water first) |
| H | Use a bandage or rad pills, whatever helps now. In a vehicle, honk |
| Click the health bar | Use a medkit |
| 1 to 9 | Pick a building from the open tab |
| Mouse wheel | Zoom |
| Left click | Place the selected building, or open the panel of a nearby building or vehicle |
| Left click and drag | Place a line of conveyors |
| Click a slot | Move 1 item, in a machine's window. Shift+click moves all, and a right click takes inputs back |
| R | Rotate conveyors and gates |
| Q | Pick the building under the mouse, with its rotation |
| X | Remove the building under the mouse, and take its items and cost |
| Ctrl+Z | Undo the last placement or removal |
| Ctrl+C / Ctrl+V | Copy the settings of the machine under the mouse, or the open one, to another of the same type within 3 tiles |
| Right click or Esc | Leave build mode, close panels |
| Esc | Pause, if nothing is open |
| Tab | Factory overview |
| Y | Research |
| M | Map. Drag to move it, zoom with the wheel, click a shelter to travel there or a marker to change it, right click to place a marker |
| T | Toggle 10x speed, for testing (debug builds only) |
| J | Journal |
| P | Workers: find them and give them jobs |
| I | Gear: put it on, take it off, and repair it near a Workbench |
| O | Hide or show the objectives |
| F1 | List of all controls |
| F3 / F4 | Find the next log / play the ending with all that follows it, for testing (debug builds only) |
| F2 | Toggle free building, for testing (debug builds only). Also ignores research locks, and research needs no items |
| F6 / F9 | Open the list of saves to save / load |

## Code structure

- `Simulation` owns all game state and advances only through `tick()`, 10 times per game second. `SimulationRunner` calls it.
- `DayClock` counts the time and `Survival` holds the needs, as whole numbers so that saving never changes them. `Simulation` ticks both.
- Upgrades are `UpgradeDefinition`s in `data/upgrades`, listed in `BuildingDefinition.upgrades`. `PlacedBuilding.upgrades` holds the ones bought. Buy them through `Simulation.upgrade_building()`, and ask `is_hand_loaded()` and `get_sprites()` on the placed building instead of its definition.
- `Research` holds the technologies done, the current one, and the items and ticks of each. To add a technology, add its file to `data/technologies` and `TechnologyCatalog`. Unlocks are IDs, and only a new kind of effect needs code. Choose one through `Simulation.choose_technology()`.
- Ask `Simulation.get_building_lock()`, `get_recipe_lock()` and `get_upgrade_lock()` what something needs. They return null while free building is on.
- A Research Station's `MachineState.input` is the inventory of the current technology, not its own, so it is saved with the research.
- `UpgradeDefinition.speed` divides the time of whatever recipe is chosen.
- Upgrades can change cycle time, power and sprites, so ask `PlacedBuilding` (`get_power_use()`, `get_power_output()`, `get_cycle_seconds()`), not the definition. For products use `MachineState.produces`, which includes research, not the recipe.
- Machines with `other_recipes` count cycles per recipe. `MachineState.recipe` is the one in use. Change it through `Simulation.set_recipe()`, which returns the inputs.
- `SplitterState` holds the items of a splitter, and `BeltSystem` moves them. Every item is moved by one append and one removal in the same step.
- `SplitterState.resting` holds how long a splitter waits before the next item from or to each belt (`splitter_seconds`). Items from machines and splitters enter a belt at `BeltState.get_entry_position()`, which keeps fast ones full.
- `BuildingDefinition.is_beacon` makes a machine start over when it stops, and rest once its recipe is done (`MachineState.has_called`). `Simulation.help_called` starts the `EndingScreen`.
- `PowerSolver` finds the networks and decides which sources run. Ask `are_joined()` whether two power buildings share one.
- Load research before machines, because their speed depends on it. A Research Station's progress always comes from the research.
- `MainMenu` loads a save into the game scene before showing it, and turns on the `Autosaver`. Started directly, `main.tscn` never autosaves, so tests can't touch the player's saves. Tests that save must set `SaveSlots.folder` and `GameSettings.path`.
- `PauseMenu` must stay the last node of the interface, so that it gets Esc while what Esc closes is still open. Add new panels to its `panels`.
- `GameSounds` connects events to sounds. Refuse the player's actions through `BuildBar.show_error()`, which also plays a sound. `ClickSound` finds every button by itself.
- Whatever runs for every machine or conveyor in each tick or frame must stay cheap. `Inventory` keeps its total and `PlacedBuilding` its power, `Building` only looks at the simulation in every second frame, belts look up corners only when `BeltSystem.version` changes, and all ground is one texture. Measure with `tests/benchmark.gd`.
- There are no autoloads, because test scripts can't refer to them.
- `GatherArea` holds the trees around a Woodcutter, also for the preview while placing.
- `MachineState.Status` is saved as numbers, so only add new ones at the end.
- Recipes longer than the measured minute get their rates from the time worked (`Diagnostics.get_cycles`), not from completed cycles.
- `BuildingDefinition.supply_capacity` makes a building hold supplies with a limit per item. Buildings that only keep items have a `MachineState` but no status, so use `is_running()` for light and warmth.
- New gatherable types have a `share` of 0 and an `added_chance`. They are scattered after the older ones, which must never move, because saves refer to their tiles.
- Scenes and UI read the simulation and never keep their own copy of its state. `Diagnostics` holds the rate and explanation logic the UI shows.
- Place buildings through `Simulation.place_building()`, which checks and takes the cost. `BuildingData.place()` skips both.
- Items delivered to any kind of generator are counted as `conveyed_..._to_generator`, whether they are burned or not. Generators that aren't needed stay idle, so objectives must not wait for them to run.
- `ObjectiveProgress` counts events under names such as `gathered_wood`; objectives refer to those names. Move the player's items into machines with `Simulation.insert_items()`, so that they are counted.
- `scenes/ui/theme.tres` holds the textures and fonts of `assets/ui_kit`. Give controls a `theme_type_variation` from it (`TitleLabel`, `DimLabel`, `StrongLabel`, `Slot`, `TabButton`, ...) instead of overriding sizes and styles, and take other colors from `UiColors`. Pixelify Sans is only for titles of 20 px or more. Textures have 16 px margins, `bar_frame` and `key_badge` 8 px.
- Build windows from `title_bar.tscn`, `ItemSlot`, `ColorBar` and `StatRow`. `BuildingPicture` cuts building pictures out of their sheets.
- Show texts to the player through `BuildBar.show_warning()`, `show_status()` and `show_error()`, whose `MessagePanel`s have a picture or else a sign. They must not get wider, or they touch the windows beside them.
- The build bar's number keys do nothing while one of its `screens` is open. Add full-screen panels there.
- Building descriptions are in `data/buildings`, without numbers. `BuildTooltip` adds those from the definition.
- `Diagnostics.explain()` says why a machine is stopped or slow, and `get_tip()` what to do about it.
- The controls list is in `ControlsPanel`; update it when controls change.
- `BuildHistory` holds what `BuildingPlacer` can undo, and `Simulation.restore_building()` brings a removed building back. `MachineState.get_settings()` and `Simulation.apply_settings()` hold everything the player can set, so add new settings to both.
- `ProductionLog` counts what machines made in steps of 10 seconds, for the graphs. `RateHistory` is per machine and only has the last minute.
- `Exploration` holds the explored tiles, and `RuinData` the ruins. `Gathering` searches them, and `Simulation` gives what they hold and emits `ruin_searched`.
- `WorldData.PATCHES` are the two patches the trees were scattered around, so they must never change. Add others to `later_patches` in `data/exploration.tres`, where nothing grows but what regions added, which is then taken off. The older `patches` there must not change either, because the plants of the regions were scattered around them. `WorldData.patches` has all of them.
- `WorldData.get_region()` says where a tile lies. Never move a region's edge or change what it adds without a new save version, because saves refer to tiles.
- The layout of gatherables holds everything any game has. `Gatherable.exists` is false for what this one doesn't: berries in the ash in new games, and new trees too close to buildings in older ones. `get_all()` and `get_at()` leave those out.
- `DepositDefinition.drill_speed` makes a patch rich, and `counts_as` names the objective counters for buildings on it. New deposits go at the end of `DepositCatalog`.
- `TechnologyDefinition.requires` is drawn as lines, except for cards that cover several columns. Their `effect` says what they need. The tree scrolls.
- `Simulation.start_travel()` starts a trip, and `get_travel_problem()` says why there can't be one. The player stays at the first shelter until the last tick, so a game saved on the way goes on there. `TravelFade` holds the `SimulationRunner` until the screen is black, and keeps all input from the game.
- `Story` holds the logs and notes found, what has happened, and the mornings since the ending. Tell it with `story.happen(event)`, or `recall()` for older saves, which announces nothing. Events are the counters of `ObjectiveProgress` and the constants of `Story`. It emits `log_found`, `note_found` and `line_spoken`, which `LogPanel` and `StoryLine` show. Texts are `StoryText`s and times are in `StorySettings`.
- `Workers` (`Simulation.workers`) holds every `Worker` and moves them, also in unloaded chunks. `PathFinder` finds their ways. Give jobs through `workers.assign()`, and ask `get_job_problem()` whether one is possible. Statuses and problems are names of texts in `data/workers.tres`. It is off until `turn_on()`, which only `MainMenu.create_game()` and loading older saves call.
- `workers.changed` keeps `progress.has_workers`, the objective counters and `story.staff` up to date, so emit it only once everything is loaded. Ask `progress.get_objectives()`, not `ObjectiveCatalog`, for the objectives of a game. `ObjectiveDefinition.needs_workers`, `needs_wear`, `needs_places` and `needs_vehicles` leave one out.
- `Combat` (`Simulation.combat`) holds every `Enemy`, the attacks to come, the threat, what rats dropped and which buildings are damaged. Change health only through `damage_building()` and `repair_building()`, and enemies' through `hurt_enemy()`. It is Peaceful until `set_difficulty()`. All its chance comes from the seed of the world and a counter that is saved.
- `Gear` (`Simulation.gear`) holds the worn `Piece`s, and the used ones that were taken off, because items have no condition. New pieces are ordinary items. Ask it for `get_tool_speed()`, `get_walk_share()`, `get_harm_share()`, ..., which are 1 without gear, weight or wear. An item is gear if it has a `GearDefinition`. `GatherTargetDefinition.tool` says which tool helps, so set it for new targets.
- Whatever new thing hurts the player must use `gear.get_harm_share()` and call `gear.take_harm()` in each of its ticks. Gear isn't shown among the items at the top left or in the factory overview, and storage only has slots for what is there.
- `Radiation` (`Simulation.radiation`) knows every source and how strong it is somewhere, and `Ailments` (`Simulation.ailments`) holds the player's radiation and injury. Props and ruins radiate by `radiation` and `radiation_reach`. Whatever new thing hits the player must be in the `harm` that `ailments.tick()` gets. `RadiationEdge` and `DetectorClicks`, whose click is made in code, only look at the simulation.
- `Vehicles` (`Simulation.vehicles`) holds every `Vehicle` and the one the player drives. `Player` calls `Simulation.drive()` in each frame, like walking, so driving isn't part of `tick()`. Get in and out through `enter_vehicle()` and `leave_vehicle()`, and ask `PathFinder.is_closed_to_vehicles()` what stops one. Only `MainMenu.create_game()` and loading older saves add wrecks, so other worlds have none, and `ObjectiveDefinition.needs_vehicles` leaves objectives out there. Their places come from the seed and are saved, so changing the numbers needs no new `generator`.
- `Depots` (`Simulation.depots`) runs garages (`BuildingDefinition.is_garage()`) and loading docks (`is_dock()`). A garage is a machine whose `consumes` changes with its `Depots.Task`. A dock is a storage with a `MachineState.dock` (`DockState`), which holds its number, direction and filter. Set them through `Simulation.set_dock()`.
- `AutoTrucks` (`Simulation.trucks`) moves every `Vehicle` with a `route` (`TruckRoute`) in `tick()`, and emits `stopped` with one of its `PROBLEMS`, whose texts are in `data/vehicles.tres`. `RouteSearch` finds the way over the corners of tiles, a little in each tick (`route_tiles_per_tick`). Ways aren't saved, but found again. Choose docks through `trucks.set_route()`, and switch between `automatic_form` and `manual_form` through `Simulation.switch_vehicle()`, which asks `get_vehicle_lock()`. New kinds of vehicles for older saves go into `added_vehicles` in `SaveManager._upgrade`.
- `Survival` holds for how long the player is well fed. An item does that with `well_fed_seconds`, and `Simulation.use_medkit()` uses those that `restores_health()`. `WorkerSettings.better_food` replaces food in the meals of workers, and `Worker.portions` is what is left of one.
- `CargoInventory` is limited by weight. Items with `is_vehicle_part` are left out of the lists that leave out gear (`ItemDefinition.is_rare()`).
- `VehicleManager` shows a `VehicleView` per vehicle, and `VehiclePanel` is their window, with a `RouteTab` for trucks, which gets clicks before `MachinePanel`. The `Horn` makes its sound in code.
- `GearColors` colors pictures of the player with `shaders/gear_colors.gdshader`, which swaps the first row of each palette for the `palette_row` of what is worn. `SheetAnimation.tool` names the slot whose colors the tool in a sheet gets, so set it for new ones with a tool, and leave it empty for others, because the mask has a color of the tools.
- `EnemyBrain` decides what enemies do, also in unloaded chunks. All mites share one `FlowField`, which is worked out over several ticks from the nearest machines outwards. Rats and those who leave use `PathFinder.find_for_enemy()`. Ask `PathFinder.is_closed()` about enemies, and `is_solid()` about people, for whom gates are open.
- `PlacedBuilding.is_broken()` is asked wherever a building does something. Machines get the status `DAMAGED`, and broken poles are left out of the networks. Whatever new thing a building does must ask, too.
- `Defenses` (`Simulation.defenses`) aims turrets, repairs, opens gates, and does what the player does with E before `Gathering` gets it. Turrets and repair stations have `action_seconds`, `action_range` and `action_item` instead of a recipe, and `MachineState.has_task` says whether there is something to do.
- `EnemyManager` shows an `EnemyView` per enemy, and `CombatView` shots, health and dropped items. `DifficultyRow` is the choice in both menus.
- `Story.fill()` puts the number of people into `{staff}`.
- `WorkerManager` shows a `WorkerView` per worker, which only looks at the simulation. `WorkersScreen` is the list, and `WorkerAssigner` lets the player click the buildings of a job. News about workers goes through `BuildBar.show_news()`, which also works with the story turned off.
- `EndingScreen` shows everything from its `_time` alone, and pauses the tree, which stops all sound. Its own machine sounds only play from `machines_at` to `black_at`.
- The tower after the ending is `data/ruins/last_tower.tres`, not in `RuinCatalog`. `RuinData.add()` adds it, `get_added()` returns it, and it is always the last ruin.
- `MapMarkers` holds the markers. `MapView` finds the `Spot` under the mouse, and only moves where it gets the mouse, so not on the minimap.
- While a `LineEdit` has the focus, the `Player` doesn't walk or gather, because it asks for held keys directly.
- `FogView` darkens the ground below everything that stands on it. Views on unexplored tiles must hide themselves.
- `MapPicture` is the texture of the map and the minimap, with one pixel per tile. `MapView` draws it, and `MapMarker` the signs on it and in the legend.
- `PlayerAnimator` (the player's sprite) decides what the player shows and emits `struck` for every hit, which also plays the gather sound. `ActionEffects` shows effects and shaking. Both only look at the simulation.
- Animations are `SheetAnimation`s in `data/animations`, listed in `AnimationCatalog`. Gatherables, deposits and ruins extend `GatherTargetDefinition`, which names their animation and effect. Set both for new ones.
- `Simulation` brings the player back at once after dying, but the `Player` node stays until `got_up`. Use `Simulation.player_position` for where the player really is.
- `Weather` holds the event going on and the next one, both planned from a seed. Effects are in `WeatherDefinition`. Ask `weather.get_solar_share()`, `get_water_rate()`, ..., which are 1 without weather. `Simulation.turn_on_weather()` starts it, and `MainMenu.create_game()` only does so if asked. `WeatherView` draws it, and only looks at the simulation. Its numbers are in `WeatherDefinition`, too. `shaders/explored.gdshaderinc` keeps it and the `HeatShimmer` off unexplored land, with a picture of the explored tiles that `WeatherView` makes. Buildings with `collects_rain` get their speed from research and rain together (`MachineState.set_effects()`).
- Ask `Simulation.get_power_output()` for what a generator or solar panel supplies in this weather. `PowerSolver.solar_share` is rounded for all panels of a network together.
- `SmokeView`, `GlowView` and `FloatingTextView` only look at the simulation. Chimneys are the `smoke_points` of a building, and of an upgrade with its own sprites. Use `glow_radius` for machines, because only a few real lights (`light_radius`) can shine on the same ground.
- `WorldData` is the older world, and `GeneratedWorld` the one of new games. `WorldData.generator` says which one a save has. `MainMenu.create_game(world)` starts a game in either. Start from `world_data.start_tile`.
- `GeneratedWorld` plans regions, patches and ruins when it is created, and makes each chunk the first time it is asked for, in any order and without its neighbors. Plants stay apart because only the highest of the numbers around a tile gets one. Saves hold only the seed, so what a seed gives must never change: `tests/test_worlds.gd` holds fingerprints. Changing `data/world.tres`, the shares in `data/resources` and `data/regions`, or the order of ruins and deposits needs a new `generator` number.
- `WorldDressing` plans everything of a dressed world once, after patches and ruins and with random numbers of its own, so those are the same as in `WorldData.GENERATED` worlds. It keeps free tiles around everything solid, except between fences, so nothing can close a way. Yards have a gate. `pave()` fills the roads and details of a chunk. Changing `data/dressing.tres`, the footprints and shares in `data/props`, or the order in `PropCatalog` needs a new `generator` number.
- `WorldDressing` plans places, pumps and radiation last, only from generator `WorldData.DANGEROUS` on, so the rest of a world is the same as in `DRESSED` ones. Changing `data/places.tres` needs a new `generator` number, too, except `patch_strength`.
- `RuinDefinition.searches` says how often a ruin can be searched, and `Ruin.searches` how often it was. Places are listed in `data/places.tres`, not in `RuinCatalog`. A prop with `becomes` is repaired into that building instead of dismantled. Such buildings have `is_found`, and only `BuildingCatalog.find()` and `get_found()` return them.
- `PropData` (`Simulation.props`) holds the props that are left, and saves only those that are gone. `PropManager` shows a `PropView` per prop in loaded chunks. `WorldManager` draws roads and details as layers on the ground of a chunk. Ask `PathFinder.is_on_road()` about speed.
- `GatherableData.get_layout()` and `get_all()` make every chunk of a big world, which takes a second. Ask `get_at()` or `get_layout_in(chunk)` in the game.
- The size and seed of the world are in `WorldData`, not constants. Ask `world_data.size`, `has_tile()` and `has_chunk()`. `WorldData.DEFAULT_SIZE` and `DEFAULT_SEED` are those of the older world. The world the default seed gives must never change: `tests/test_exploration.gd` holds fingerprints of it.
- Loading a save from another world replaces `Simulation.world_data` and emits `world_changed`, so never keep a reference to it in views. `WorldManager` then reloads all chunks.
- `Exploration`, `FogView` and `MapPicture` only hold chunks where something is explored. The last two draw with `ChunkTextures`.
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
- `godot --headless --path . -s res://tests/test_woodcutter_and_settings.gd` includes Woodcutter > Workbench > generator for an hour
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_research.gd` checks costs, locks, effects, upgrades, saves and the research screen
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_full_research.gd` plays from an empty inventory until everything is researched, and reports the game time
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_playthrough.gd` plays from a new game to the Beacon like a player who expands, with nothing given, and reports the game time, the real time and gaps over 10 minutes. Takes several minutes
- `godot --headless --path . -s res://tests/test_tier_3.gd` checks splitters (every item counted in every tick), poles, solar panels, batteries, the Warehouse, faster machines and saves
- `godot --headless --path . -s res://tests/test_copper_and_circuits.gd` checks every recipe, the limits per input, locks and saves, and runs a circuit factory on one mixed conveyor for an hour
- `godot --headless --path . -s res://tests/test_late_game.gd` checks the rates of conveyors and splitters of both kinds, random networks of them, the Advanced Generator, and the Beacon with every way to interrupt it
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_exploration.gd` checks regions, patches, every ruin, the darkness, the map, that all old saves keep exactly the same world, and worlds of another size and seed
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_worlds.gd` checks 200 seeds: everything can be reached, the start, chunks in any order, fingerprints, roads and props, dismantling, saves and the time to start. With `-- <first> <count>` it only checks those seeds
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_new_worlds_playthrough.gd -- <seed>` plays to the Beacon in a new world, finding its own places. Check seeds 1, 2 and 3, which can run at once. Takes several minutes
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_travel.gd` checks trips between shelters far apart, dying and loading on the way, markers and their saves, and dragging, zooming and pointing on the map. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_menus.gd` checks save slots, the import, autosaves, settings and both menus
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_audio.gd` checks which sound each action plays, machine loops and ambience
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_animations.gd` checks that hits land when items are gathered, directions, effects, building, eating, sleeping and dying
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_effects.gd` checks smoke, glow, texts and shaking, and that the simulation is the same without them
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_careful_player.gd` plays five days carefully and one carelessly
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_careful_player_weather.gd` plays nine days with every weather like a careful player, whose health must stay above 40
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_story.gd` checks every text against `docs/STORY.md`, logs, notes, entries, the journal, the opening, the radio, the ending and what follows it, the setting, and saves. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_workers.gd` checks arrivals, beds, meals, every job, paths, that no item is lost, saves, objectives, the radio's number of people, and the list and assigning with real clicks. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_combat.gd` checks the threat, when and how attacks come, every enemy, ways around and through walls, light, damage, every defense, E, the waves against the Beacon, saves, and the time 40 enemies take. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_gear.gd` checks every recipe, speed, wear, warmth, damage, weight, repairs, saves and the gear screen with real clicks. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_radiation.gd` checks sources, rising and falling, effects, injuries, medicine, the detector, the suit, every place, pumps, their objectives, saves, and what the screen shows. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_vehicles.gd` checks driving at random without ever touching anything solid, getting out, fuel, cargo, every part, repairs, enemies, wrecks in 12 worlds, saves and the window. With `-- rules` or `-- game` it only runs one half. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_kitchen.gd` checks the Kitchen, meals, the Chemistry Lab, medkits, workers who eat meals, saves, and what the screen shows. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_transport.gd` checks garages, loading docks and automatic trucks: every item counted in every tick for an hour, ways, every problem, a way across a whole world, saves on the way, and the windows. With `-- rules` or `-- game` it only runs one half. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_weather.gd` checks when weather comes, warnings, every effect, saves, and that a prepared factory never stops in a dust storm. In a window, a folder after `--` gets pictures
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_quality_of_life.gd` checks picking, undo (every item counted in 3000 random steps), copying settings, the production log and its graphs
- `godot --headless --path . --fixed-fps 60 -s res://tests/test_ui.gd` checks the build bar's keys and tooltip, F and G, every way to move items in a machine's window, tips, and the theme's margins and fonts
- `godot --path . -s res://tests/test_ui_layout.gd -- <folder> <width>` checks for overlaps at 1280x720 and 1920x1080. Needs a window, and saves screenshots if given a folder. With a width (1280 or 1920) it only checks that size

Not a test: `godot --path . -s res://tests/world_pictures.gd -- <folder> <seeds...>` saves a map of each world.

Not a test: `godot --path . -s res://tests/benchmark.gd` measures the frame rate with 300 machines and 500 conveyors, by day and night, at 1x and 10x, and with 40 enemies. With a seed after `--`, in that new world.

## Saves

- Versioned JSON at `user://slot_1.json` to `slot_3.json` and `autosave.json` (`SaveSlots`), currently version 29 (`SaveManager.VERSION`).
- 1: buildings. 2: machine contents and player inventory. 3: items on belts. 4: production history. 5: gatherables that aren't full, and which buildings were free. 6: objective progress, items the player has had, and which machine inputs came by conveyor. 7: time of day, needs, and whether the player has survived the night so far. 8: shelter supplies, and the time without eating or drinking by hand. 9: upgrades, machine settings and chosen recipes. 10: research. In older saves, everything in use or ever used counts as researched. 11: splitters and battery charge. 12: playtime and the player's position. 13: ruins and explored tiles. In older saves, everything near buildings counts as explored, and ruins with a building in the way stand on the nearest free place. 14: which gatherables a game doesn't have. Older saves keep theirs, and get those of the regions where nothing is in the way. 15: how long splitters wait, and the Beacon. 16: what was made in the last 10 minutes. 17: the size and seed of the world, explored tiles per visited chunk, and only gatherables that differ from a new game. Older saves get 128x128 and seed 68. 18: which generator made the world, and in generated ones only the searched ruins. Older saves keep the older world. 19: the markers on the map. 20: the weather. Older saves have none. 21: the story. In older saves, searched ruins and what has clearly happened count. 22: the workers. Older saves have none yet. 23: enemies, the threat and damage. Older saves are Peaceful. 24: the props that are gone, and worlds with roads. Older saves keep worlds without them. 25: what the player wears, and whether there are weight and wear. Older saves have none of it. 26: radiation and injury, how often ruins with several searches were searched, and worlds with radiation, places and pumps. Older saves keep worlds without them, and start with none. 27: the vehicles, and which one the player drives. Older saves get wrecks at the edge of the explored land. 28: garages, loading docks and automatic trucks. Version 27 saves with vehicles get 3 wrecks of cargo trucks. 29: how long the player is well fed, and what workers have left of a meal, both 0 in older saves.
- `buildings.json`, from before there were slots, is moved into slot 1 once, and a copy stays as `buildings_imported.json`.
- Older versions must always load. When the format changes, raise the version and convert old saves in `SaveManager._upgrade`.
- Invalid saves are rejected without changing the running game.
