<p align="center">
  <img src="docs/images/banner.png" alt="Outpost Zero: an open-world survival sandbox where your factory keeps you alive">
</p>

<p align="center">
  <a href="https://github.com/Fotatoe24/Outpost-zero/releases/latest"><b>Download for Windows</b></a>
  &nbsp;·&nbsp; Free &nbsp;·&nbsp; Single-player &nbsp;·&nbsp; Early version
</p>

> For nine days you followed a voice on the radio.
> It said there was shelter here. It said there was work.
> When you arrived, the radio went quiet.

**Outpost Zero** is a 2D isometric survival and factory game. You start alone in an abandoned industrial yard with nothing in your pockets. Chop wood, mine ore by hand and light a fire before the first night. Then build machines to do the work for you, until your factory feeds you, powers itself and reaches out to whoever is still listening.

## Screenshots

| | |
|---|---|
| ![A factory with conveyors](docs/images/factory.png) | ![A night at the outpost](docs/images/night.png) |
| ![Exploring by pickup](docs/images/explore.png) | ![Turrets holding off an attack](docs/images/combat.png) |

## Features

- **Build a factory that runs itself.** Drills, smelters, assemblers, conveyors, splitters, power networks and 30 technologies. When something stops, the game tells you why.
- **Survive.** Keep up your food, water and warmth through cold nights, dust storms, heatwaves and radiation, then automate all of it.
- **Explore a new world every game.** Generated maps of 512 x 512 tiles with forests, an ash wasteland, old roads, railways and ruins to search. Share a seed to share a world.
- **Fix up a ride.** Find a wrecked quad, pickup or truck, build the missing parts in your factory and drive it home. Later, trucks drive themselves.
- **Take in survivors.** Up to 9 people may find you. Give them a bed, food and a job.
- **Defend it, or don't.** Smoke attracts trouble. Hold it off with turrets, walls and repairs, or choose Peaceful and just build.
- **Find out what happened here.** Search the ruins for notes, and listen to the radio.

<p align="center"><img src="docs/images/art.png" alt="Machines, vehicles, enemies and people from the game"></p>

## Install

1. Download the `.zip` from the [latest release](https://github.com/Fotatoe24/Outpost-zero/releases/latest) and extract it.
2. Run `OutpostZero.exe`.

Windows may show a warning because the game isn't signed. Choose **More info**, then **Run anyway**.

## Controls

| Key | Action |
|---|---|
| **WASD** | Walk or drive |
| **E** | Hold to gather, search, repair or sleep. Tap to get in or out of a vehicle |
| **1-9**, **left click** | Pick and place a building. Drag to lay conveyors |
| **R** / **Q** / **X** | Rotate / copy the building under the mouse / remove it |
| **F** / **G** / **H** | Eat / drink / heal |
| **Tab** / **Y** / **M** | Factory overview / research / map |
| **I** / **P** / **J** | Gear / workers / journal |
| **Ctrl+Z** | Undo the last building |
| **F1** | Show all controls |

## First steps

1. Gather 20 wood and build a Workbench.
2. Build a campfire and a Water Collector before night falls.
3. Build a generator and a smelter, then dig up some coal and iron ore by hand.
4. Turn the ingots into Mechanical Components and build your first drill.
5. Connect it with conveyors, and stop doing it yourself.

## Status

This is an **early version**. Expect bugs and rough balance, and keep more than one save. Found a problem, or got stuck or bored somewhere? Please [open an issue](https://github.com/Fotatoe24/Outpost-zero/issues) and say what you were doing. That helps a lot.

**Planned:** more sandbox options.

## Run it from source

1. Install [Godot 4.4.1](https://godotengine.org/download/archive/4.4.1-stable/) (standard version).
2. Clone this repository, import `project.godot` in Godot, and press **F5**.

The simulation is separate from everything you see, and all machines, recipes and balance values are data files in `data/`.

**Spoiler warning:** `docs/STORY.md` and `data/story.tres` contain the whole story, including the ending.

## Credits

Made by [Louis Phillip Falaminiano](https://github.com/Fotatoe24) with [Godot Engine](https://godotengine.org/). Code, art, sound and writing were made with the help of Claude.

Fonts: Pixelify Sans and Barlow Semi Condensed, both under the SIL Open Font License. The licenses are in `assets/ui_kit/fonts`.

© 2026 Louis Phillip Falaminiano. All rights reserved.
