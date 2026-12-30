# Outpost Zero: task list

## How to work
- Work on the branch `auto`. Do the tasks in order, one at a time. Follow CLAUDE.md.
- No plan approval needed. Choose the simplest option and note the choice under the task.
- After each task: run the related tests, then all tests once, update CLAUDE.md if behavior changed, tick the box, and make one local commit.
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

### 4. [ ] Performance
- Measure 300 machines and 500 belts in view, and at 10x. Fix the slowest parts.
- Done when: 60 FPS at 1x, with before and after numbers under "Report".

### 5. [ ] Big world, part 1: groundwork
- Map size and seed belong to the save, not a constant. Fog, map and saves store only visited or changed chunks.
- No visible change: every game still uses today's 128x128 world.
- Done when: all old saves load with exactly the same world.

### 6. [ ] Big world, part 2: generator
- New games are 512x512, generated per chunk from the seed only, in any order, without needing neighbors. Old saves keep their world.
- Start is always dirt with iron, coal, trees, rocks, scrap and berries nearby, and copper within 60 tiles.
- Large natural regions of dirt, forest and ash. Patches get bigger and richer farther out. About 40 ruins, more in ash.
- New Game shows the seed and lets the player type one.
- Done when: 200 seeds have all resources reachable, the bot finishes 3 of them, and a new game starts in under 3 s.

### 7. [ ] Big world, part 3: travel
- Fast travel between shelters from the map, by day only. The map can be zoomed and dragged. The player can place and name up to 20 markers.
- Done when: travel works between unloaded chunks, and markers are saved.

### 8. [ ] Weather
- Dust storm: solar makes 30%. Cold snap: warmth drops 2x, also by day. Heatwave: water drops 2x. Rain: Water Collectors work 2x.
- About one event every 2 days, 3 to 5 minutes long, none before day 3. The clock shows the forecast one day ahead. Simple visual effects drawn in code.
- Done when: a prepared factory never stops during a storm, and a careful player never drops below 40 health.

## Not now (don't do these)
Exporting the game, combat, workers, multiplayer, endless world.

## Art needed

## Stopped

## Report
