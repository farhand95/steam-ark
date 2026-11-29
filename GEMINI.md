# Mobile Game Monopoly / Water Thermodynamics: Developer & Agent Guide

> **Scope:** Godot 4.7 mobile game workspace containing the active 3D Water Thermodynamics Roguelike (`prototype_thermo/`), Monopoly Tycoon scaffolding (`games/monopoly/`), shared UI/dialogue/network systems, and a Cloudflare Worker + Turso (libSQL) backend (`worker/`).  
> **Working Directory:** `F:\Github\Game\mobile-game-monopoly`

---

## Tech Stack
- **Engine:** Godot `4.7.2-stable` (`Forward Plus`, Jolt Physics, `1280×720` landscape `canvas_items` stretch, `emulate_touch_from_mouse=true`)
- **Language:** GDScript (Godot 4 typed `class_name` scripts)
- **Backend / DB:** Cloudflare Worker (TypeScript + Wrangler 3 + `@libsql/client/web`) → Turso (libSQL)
- **Dialogue / Plugins:** `DialogueManager` 4.1.0 (`addons/dialogue_manager`), `godot-ai` MCP (`addons/godot_ai`)
- **Local Persistence:** `user://thermo_profile.json` via `ProfileStore`

---

## Code Style & Architecture
- **Headless Simulation Isolation:** Keep `data/` (`PartRegistry`, `BoardState`, `ProfileStore`) and `sim/` (`ThermoSim`, `ThermalRules`, `EnergySolver`, `FlowSolver`, `PipeRouter`, `PipeValidator`) strictly free of `Node3D`/`Control` dependencies so simulation and benchmarking (`ThermoSim.benchmark_board_json`) run deterministically headless.
- **Coordinate Mapping:** Grid coordinates `Vector2i(x, y)` (`0..9`) map to `Vector3(x, -y, 0)` (`+y` = gravity down, `-y` = rising steam).
- **Single-Pointer Input:** Handle `InputEventMouseButton` (`MOUSE_BUTTON_LEFT`) only—never handle both `InputEventScreenTouch` and `InputEventMouseButton` when `emulate_touch_from_mouse=true`, or taps double-fire.
- **Security / Secrets:** `.env` and `worker/.dev.vars` are gitignored. Never bundle read-write `TURSO_AUTH_TOKEN` in exported mobile builds; route client DB calls through `worker/`.

---

## Build & Verification Commands
- **Run Active Scene (Godot MCP):** `scene_open(path="res://prototype_thermo/thermo_prototype.tscn")` → `project_run(mode="main")` → `logs_read(source="editor"|"game")`
- **Worker Dev / Typecheck:** `cd worker && npm run dev` / `npm run typecheck`
- **Worker Deploy:** `cd worker && npm run deploy`

---

## Key Entry Points
- **Active Main Scene:** `prototype_thermo/thermo_prototype.tscn` (`prototype_thermo/thermo_prototype.gd`)
- **Thermodynamics Core:** `prototype_thermo/data/` (`part_registry.gd`, `board_state.gd`, `profile_store.gd`), `prototype_thermo/sim/` (`thermo_sim.gd`, `thermal_rules.gd`, `energy_solver.gd`, `flow_solver.gd`, `pipe_router.gd`, `pipe_validator.gd`), `prototype_thermo/view/` (`board_view_3d.gd`, `part_mesh_factory.gd`, `pipe_mesh_factory.gd`), `prototype_thermo/ui/` (`hud_controller.gd`, `grid_editor.gd`)
- **Monopoly Scaffolding:** `games/monopoly/scenes/main.tscn` (`games/monopoly/systems/`)
- **Shared Systems:** `systems/dialogue/`, `systems/network/`, `ui/dialogue_ui/`, `ui/vignette/`
- **Backend API & Schema:** `worker/src/index.ts`, `worker/schema.sql`
- **Detailed Onboarding:** `docs/ai/CODEBASE_ONBOARDING.md`

# Project Agent Pointers
- **Godot 4 Architecture & Coding Rules:** Read `docs/ai/godot-coding-rules.md` before creating, refactoring, or modifying any `.gd` or `.tscn` files.
- **Hard Rule:** Never let any `.gd` file exceed 400 lines. Refactor into focused modules first if an edit would cross that limit.