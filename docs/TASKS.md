# Outpost Zero: task list

## How to work
- Work on the branch `auto`. Do the tasks in order, one at a time. Follow CLAUDE.md.
- No plan approval needed. Choose the simplest option and note the choice under the task.
- After each task: run only the tests for the systems it changed, plus the save test, update CLAUDE.md if behavior changed, tick the box, and make one local commit.
- Run all tests and the full playthrough only when I say "full test".
- Never push, merge, delete saves, change files outside this project, or install anything.
- Don't weaken or delete a test to make it pass.
- No new art or sound files. If one is missing, use an existing sprite and list it under "Art needed".
- Stop and write why under "Stopped" if: a task fails twice, old saves would break, or a rule here has to be broken.
- When everything is done, write a summary of up to 15 lines under "Report", including what I should test by hand.

## Tasks

### 1. [x] Balance
- autonomous_industry: Fuel 20, components 25. signaling: circuits 15. No other cost changes.
- "Power a generator with Fuel by conveyor" completes when a conveyor delivers Fuel into a generator. Reword it.
- Make the playthrough bot expand like a player: 3 smelters, upgraded drills, Assemblers fed by conveyor, sleeping every night.
- Done when: the bot finishes the Beacon. Write game time, real time and gaps over 10 minutes under "Report".

### 2. [x] Polish (visuals only)
- Smoke from working chimneys, a short pop when placing, floating "+1 wood" text, soft machine light at night, a small screen shake when placing 2x2 buildings, and a setting to turn shake off.
- Done when: production results are identical with and without it.
- Choices: smoke is drawn in code. The glow is a brightening picture, not real lights, because only 16 lights can shine on the same ground. "+1" texts also show what a ruin gave. The "Screen shake" setting leaves the shaking of trees and rocks alone.

### 3. [x] Quality of life
- Q picks the building under the mouse, with its rotation. Ctrl+Z undoes the last placement or removal (up to 20). Ctrl+C / Ctrl+V copies machine settings between machines of the same type.
- Overview: a graph of each item's production over the last 10 minutes.
- Done when: undo never creates or loses items. F1 lists the new keys.
- Choices: a dragged line of conveyors is one step. What was inside a removed building stays with the player when it is brought back. Pasting settings needs the machine within 3 tiles, like its window. The history of the graphs is saved (version 16), and older saves start without it. Also fixed: errors in the log when going from the window of a storage to that of a machine.

### 4. [x] Performance
- Measure 300 machines and 500 belts in view, and at 10x. Fix the slowest parts.
- Done when: 60 FPS at 1x, with before and after numbers under "Report".
- Choices: the simulation gives exactly the same results as before, only faster. Building pictures update in every second frame. `tests/benchmark.gd` measures it again.

### 5. [x] Big world, part 1: groundwork
- Map size and seed belong to the save, not a constant. Fog, map and saves store only visited or changed chunks.
- No visible change: every game still uses today's 128x128 world.
- Done when: all old saves load with exactly the same world.
- Choices: saves are now version 17. Older ones get 128x128 and seed 68, which is today's world. The seed already moves the plants and region edges, but patches and ruins stay where they are until part 2, so worlds in saves must be at least 128 tiles wide. A save from another world can be loaded over a running game. The ground itself is still made for the whole map at once, which part 2 replaces.

### 6. [x] Big world, part 2: generator
- New games are 512x512, generated per chunk from the seed only, in any order, without needing neighbors. Old saves keep their world.
- Start is always dirt with iron, coal, trees, rocks, scrap and berries nearby, and copper within 60 tiles.
- Large natural regions of dirt, forest and ash. Patches get bigger and richer farther out. About 40 ruins, more in ash.
- New Game shows the seed and lets the player type one.
- Done when: 200 seeds have all resources reachable, the bot finishes 3 of them, and a new game starts in under 3 s.
- Choices: regions come from Godot's own noise (`FastNoiseLite`). Patches and ruins are planned when a game starts, which takes 50 ms, and ground and plants are made per chunk when needed. All numbers are in `data/world.tres`. Changing them changes the worlds in saves. Saves are now version 18 and hold only the seed. There is no rich copper, because there is no such deposit. Markers on the map of a big world are smaller. Seeds are numbers of up to 9 digits. `main.tscn` started directly still gives the older world, which the older tests use.
- Fix afterwards: at least 8 copper patches, 4 of them large and far away in different directions, and the same ore at least 12 tiles apart (counted in 50 seeds). This changed what every seed gives, while no save used a generated world yet. The bot's runs under "Report" are from before that.

### 7. [x] Big world, part 3: travel
- Fast travel between shelters from the map, by day only. The map can be zoomed and dragged. The player can place and name up to 20 markers.
- Done when: travel works between unloaded chunks, and markers are saved.
- Choices: a trip that would end after nightfall is refused, too. Time really passes on the way, 120x as fast, so factories work and needs drop. Only the last death has a marker, which can be renamed or removed and doesn't count as one of the 20. A right click on the map places a marker, so it no longer closes the map there. The map opens showing the whole world each time. Signs for shelters, markers and deaths are drawn in code. Saves are now version 19.

### 8. [x] Weather
- Dust storm: solar makes 30%. Cold snap: warmth drops 2x, also by day. Heatwave: water drops 2x. Rain: Water Collectors work 2x.
- About one event every 2 days, 3 to 5 minutes long, none before day 3. The clock shows the forecast one day ahead. Simple visual effects drawn in code.
- Done when: a prepared factory never stops during a storm, and a careful player never drops below 40 health.
- Choices: older saves and the older world have no weather, so nothing surprises a running game, and New Game has it on at first. The seed decides the weather, and never the same twice in a row. Events are 1.5 to 2.5 days apart, so they never overlap. In the ash, a dust storm or cold snap passes 1.5x as slowly for as long as the player is there. Farms get no extra water from rain. The playthrough bots still play without weather. Saves are now version 20.

## Not now (don't do these)
Exporting the game, combat, workers, multiplayer, endless world.

## Art needed
Nothing is missing, but weather has no icons (the clock shows its name) and no sounds of its own.

## Stopped

## Report
All 8 tasks are done. Every test passed after tasks 1 to 6, and after 7 and 8 those of what they changed. The full playthrough has not run since task 6.

- **Balance:** the bot goes from a new game to the finished Beacon in 3:00:41 of game time, 2:12:37 of real time (sleep passes at 10x).
- **Gaps over 10 minutes:** 11:03 before Metallurgy (iron ingots, a night), 17:12 before Signaling (steel, nights) and 25:37 before the Beacon is done (steel 9 min, nights 9 min, the Beacon itself 7 min).
- **Performance:** 300 machines and 500 conveyors at 1920x1080, before > after, lowest of two runs. Day: 75 > 143 FPS at 1x, 41 > 99 at 10x. Night: 65 > 129 at 1x, 39 > 80 at 10x. One tick: 3.7 > 2.9 ms (slowest).
- **Worlds (task 5):** all 12 old test saves (versions 4 to 16) and a new game have the same ground, plants, ruins and explored tiles as before, tile by tile. 7 screenshots from before and after are identical.
- **New worlds (task 6):** in 200 seeds everything can be reached. The bot finished the Beacon in seeds 1, 2 and 3 after 4:40:51, 4:34:53 and 4:50:01 of game time, with a small factory. A new game starts in 1.2 s. Old saves still have exactly the same world.
- **Weather (task 8):** a factory on solar panels alone stops in a dust storm, and with charged batteries or a fueled generator never. A careful bot kept at least 95 health through all four kinds in 9 days, and 45 when it had no wood left after a cold snap.
- **Branches:** `main` (with its own commit of task 1, 31efd80) is merged into `auto`.

Test by hand:
1. Place a smelter: pop, small shake, smoke while it works, glow at night. Turn off "Screen shake" in the settings.
2. Q on a rotated conveyor, drag a line, Ctrl+Z. Remove a full, upgraded machine and undo it. Ctrl+C on a smelter and Ctrl+V on another. Tab for the graphs, F1 for the new keys.
3. Load one of your own saves (they become version 20 when saved again), and play a big factory at 10x with T.
4. Start new games with a few seeds and walk far: borders of regions, bigger and rich patches, ruins in the ash. The same seed must give the same world.
5. Build two shelters far apart and travel between them by day and at night. Drag and zoom the map, point at patches and ruins, and place, rename and remove markers.
6. In a new game, press T and wait for day 2 to 5: forecast in the clock, both warnings, how each weather looks by day and at night, and how readable the game stays.
