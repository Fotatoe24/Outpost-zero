# Outpost Zero — Recommended Tech Stack

**Game:** Outpost Zero  
**Genre:** Isometric open-world industrial automation / incremental / survival / management  
**Engine:** Godot 4.x  
**Primary language:** GDScript  
**Target platform:** Windows PC initially

## 1. Recommended Stack

| Area | Technology | Purpose | Cost |
|---|---|---|---|
| Game engine | [Godot 4](https://godotengine.org/) | Isometric 2D rendering, physics, scenes, UI, animation | Free |
| Programming | GDScript | Gameplay logic, production simulation, automation, AI | Free |
| Pixel art | [Aseprite](https://www.aseprite.org/) or [LibreSprite](https://libresprite.github.io/) | Sprites, tilesets, spritesheets, animations | Paid / Free |
| Map editing | [Tiled](https://www.mapeditor.org/) | Optional map and terrain editing | Free |
| Audio editing | [Audacity](https://www.audacityteam.org/) | Sound effects and audio cleanup | Free |
| Version control | [Git](https://git-scm.com/) + [GitHub](https://github.com/) | Source control, backups, collaboration | Free |
| Code editor | [Visual Studio Code](https://code.visualstudio.com/) | Script editing and project navigation | Free |

**Recommendation:** Use Godot 4 with GDScript as the core stack. It is a practical fit for a solo developer building an isometric 2D simulation, and it avoids unnecessary engine and hosting costs.

## 2. Isometric Visual Direction

Use a **2D isometric, diamond-grid world** with an industrial, post-apocalyptic art direction.

Visual goals:
- Isometric factory floors and terrain.
- Clearly readable machines and buildings.
- Visible conveyor belts and transported items.
- Industrial lighting, smoke, sparks, and machine animations.
- A progression from a small, damaged shelter to a large automated industrial outpost.

## 3. Godot Implementation

| System | Godot implementation |
|---|---|
| Isometric world | `TileMapLayer` with an isometric TileSet |
| Open world | One handcrafted map split into chunks, loaded around the player with `ResourceLoader` threaded loading |
| Camera | `Camera2D` |
| Player movement | `CharacterBody2D` |
| Building placement | Custom diamond-grid coordinate system |
| Depth sorting | Y-sorting / controlled Z-index |
| Production | Centralized production simulation manager |
| Conveyors | Grid-based item transportation |
| Electricity | Generator radius in the MVP; cables and poles later |
| Inventory | Data-driven resource definitions |
| Machines | Reusable scenes with configurable data |
| Research | Data-driven technology tree |
| UI | Godot `Control` nodes |
| Saving | Versioned JSON or Godot Resource serialization |

### Isometric Grid

Use a diamond-shaped grid for building and machine placement instead of allowing every structure to be placed at arbitrary coordinates.

This simplifies:
- Machine placement and rotation.
- Conveyor connections.
- Building footprints and collision.
- Resource transportation.
- Construction boundaries.
- Grid-based pathfinding.

Keep grid coordinates separate from screen coordinates. Convert between them through shared grid utility functions so that placement, selection, and rendering use the same coordinate rules.

### Open World Chunks

Split the world into fixed-size chunks, for example 32 x 32 tiles.

- Load chunks near the player and unload distant ones.
- Save only what changed in each chunk, not the whole map.
- Keep machines, inventories, conveyors, and power in the simulation, so production continues in unloaded chunks.
- Start with one region of about 128 x 128 tiles. Add regions only after the factory loop works.

## 4. Recommended Project Structure

```text
OutpostZero/
├── assets/
│   ├── sprites/
│   ├── tilesets/
│   ├── animations/
│   ├── audio/
│   └── fonts/
├── scenes/
│   ├── world/
│   ├── player/
│   ├── buildings/
│   ├── machines/
│   ├── conveyors/
│   └── ui/
├── scripts/
│   ├── systems/
│   │   ├── world_manager.gd
│   │   ├── grid_system.gd
│   │   ├── production_manager.gd
│   │   ├── resource_manager.gd
│   │   ├── power_manager.gd
│   │   ├── survival_manager.gd
│   │   └── save_manager.gd
│   ├── entities/
│   └── utilities/
├── data/
│   ├── resources/
│   ├── buildings/
│   ├── recipes/
│   └── technologies/
└── project.godot
```

This is a suggested starting structure. Adjust it as the project grows, while keeping simulation logic separate from scene presentation.

## 5. Core Architecture Recommendations

### Data-driven machines

Define machine properties in reusable data resources rather than hardcoding each machine's behavior.

Suggested properties:
- Machine ID and display name.
- Footprint and rotation rules.
- Input and output recipes.
- Production duration.
- Electricity consumption.
- Storage capacity.
- Maintenance requirements.
- Upgrade level.

### Centralized production simulation

Use a consistent production simulation system for all machines. Machines should not each implement their own unrelated production loop.

A machine should operate only when:
1. It is enabled.
2. Required input resources are available.
3. Required power is available.
4. Output storage has sufficient capacity.
5. The machine is not broken or blocked.

### Separate simulation from visuals

The simulation should determine machine state and production. Animations should display that state rather than control it.

For example, a smelter can complete a production cycle through simulation even when its animation is not currently visible.

### Performance

A large factory may contain hundreds of machines. Avoid running expensive physics or per-frame logic for every machine.

Prefer:
- Centralized simulation updates.
- Production ticks at a suitable interval.
- Grid-based connections for logistics.
- Event-driven updates when inventory or power changes.
- Lightweight visual updates for off-screen machines.

## 6. Suggested Development Order

1. Create the Godot project and isometric test scene.
2. Implement the diamond-grid coordinate and placement system.
3. Add camera controls and basic player interaction.
4. Implement resource gathering and inventory.
5. Add building placement and construction costs.
6. Implement machine input, output, and recipes.
7. Add the first production chain: **Mining Drill → Conveyor → Smelter → Storage**.
8. Implement electricity generation and distribution.
9. Add survival systems for food, water, and health.
10. Add research, upgrades, and progression.
11. Implement save/load and autosave.
12. Polish art, animation, audio, UI, and performance.

## 7. First Technical Prototype

Do not begin by implementing the entire game. First build a small playable factory prototype.

### Prototype requirements
- One small isometric map, stored as chunks.
- A controllable player or basic placement cursor.
- Diamond-grid building placement.
- One mining drill.
- One conveyor belt.
- One smelter.
- One storage container.
- A basic resource inventory.
- A simple electricity source.
- Machine status and production-rate UI.

### Prototype acceptance criteria
- Buildings snap to the correct grid cells.
- Machines occupy the correct grid footprint.
- Ore is produced when the drill has power.
- Ore travels along a valid conveyor route.
- The smelter consumes ore and produces ingots.
- Ingots reach storage.
- Production stops correctly when power, inputs, or output space are unavailable.
- The factory state can be saved and loaded.

## 8. Important Design Decision

**Keep the industrial simulation independent from the isometric presentation.**

The grid and simulation should own building positions, machine connections, inventory, production, and power. Godot scenes and animations should visualize those systems.

This separation will make it easier to:
- Change art assets without rewriting production logic.
- Add more machines and recipes.
- Support larger factories.
- Debug production bottlenecks.
- Optimize simulation performance.
- Add features such as workers and multiple outposts later.

## 9. Official Resources

- [Godot Engine](https://godotengine.org/)
- [Godot Documentation](https://docs.godotengine.org/)
- [Godot 2D documentation](https://docs.godotengine.org/en/stable/tutorials/2d/index.html)
- [Aseprite](https://www.aseprite.org/)
- [LibreSprite](https://libresprite.github.io/)
- [Tiled Map Editor](https://www.mapeditor.org/)
- [Audacity](https://www.audacityteam.org/)

---

**Final recommendation:** Godot 4 + GDScript + Aseprite/LibreSprite + Git/GitHub. Build the isometric grid and the first complete automated production chain before expanding the game.
