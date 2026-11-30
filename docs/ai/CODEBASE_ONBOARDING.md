# Onboarding Guide: Mobile Game Monopoly & Water Thermodynamics

## Overview
This repository (`F:\Github\Game\mobile-game-monopoly`) is a Godot `4.7.2-stable` mobile-landscape (`1280×720`) project housing two decoupled game modules over shared UI, dialogue, and network infrastructure, plus a Cloudflare Worker + Turso (libSQL) backend (`worker/`). Currently, `project.godot` boots into `res://prototype_thermo/thermo_prototype.tscn` (the 3-Stage Water Thermodynamics Roguelike), while Monopoly Tycoon scaffolding lives isolated under `res://games/monopoly/`.

## Tech Stack
| Layer | Technology | Version | Purpose |
|---|---|---|---|
| Game Engine | Godot Engine | 4.7.2-stable | 3D/2D rendering (`Forward Plus`), Jolt Physics, UI |
| Game Logic | GDScript | Godot 4 | Typed `RefCounted` simulation + `Node` controllers |
| Dialogue | Dialogue Manager | 4.1.0 | Branching dialogue (`addons/dialogue_manager`) |
| Editor QA | `godot-ai` MCP | 4.4.2 | Live editor/game log inspection & scene runner |
| Backend API | Cloudflare Workers | Wrangler 3.100 | Edge HTTP API (`worker/src/index.ts`, TypeScript 5.7) |
| Database | Turso (libSQL) | `@libsql/client` 0.14 | Persistent player/venture/visit storage (`worker/schema.sql`) |

## Architecture
- **Active Game (`prototype_thermo/`)**: Modular 4-layer split (all `.gd` files capped at `< 400` lines):
  - `data/` — Pure `RefCounted` schemas & registries (`part_registry.gd`, `board_state.gd`, `profile_store.gd`). Defines `PartDef` thermal specs, `MATERIAL_PROPS` (SI/ONI constants in `cm³`), `PipeRun`s, `WaterPacket` (`mass_g`, `get_volume_ml()`), `RunState`, and `user://thermo_profile.json` persistence.
  - `sim/` — Headless deterministic simulation (`thermo_sim.gd`, `thermal_rules.gd`, `energy_solver.gd`, `flow_solver.gd`, `block_thermal_solver.gd`, `layer_pump_solver.gd`, `pipe_router.gd`, `pipe_validator.gd`). Runs `m·c` Joule heat transfer, energy-conserving block conduction (`metal_block` / `insulator_block`), `fire_pit` heating, `common_water` pooling/dripping, latent-heat vaporization, pressure-gated `pressure_valve`, multi-layer intermediate transit (`layer_pump_fwd` / `layer_pump_bwd`), and `benchmark_board_json(..., 25)`.
  - `view/` — 3D rendering (`board_view_3d.gd`, `ark_environment_3d.gd`, `camera_rig.gd`, `part_mesh_factory.gd`, `pipe_mesh_factory.gd`, `machine_anim.gd`, `block_water_view.gd`). Renders `1×1` machines, blocks, `common_water` pools, intermediate-layer pumps (`z = ±0.65`), multi-layer Z-offsets, pipe X-ray + flow arrows, and tweened packets.
  - `ui/` — Thin HUD/modal controllers (`hud_controller.gd`, `grid_editor.gd`, `hub_overlay.gd`, `draft_shop_overlay.gd`, `debug_overlay.gd`) + `thermo_prototype.gd` orchestrator (including `Debug: ON/OFF` telemetry, `Pause`, `0.25x`–`2x` speed, and `Layer: 1/N` switcher).
- **Monopoly Module (`games/monopoly/`)**: Turn-state scaffold (`MonopolyGameManager`, `BoardManager`, `MonopolyTileData`) wired to shared `DialogueRunner` and `VignetteFilter`.
- **Backend (`worker/`)**: Excluded from Godot import via `worker/.gdignore`. Exposes REST endpoints backed by Turso (`players`, `ventures`, `visits`, `iap_receipts`).

## Key Entry Points
- **Godot Project Config**: `project.godot` (`run/main_scene="res://prototype_thermo/thermo_prototype.tscn"`)
- **Thermodynamics Main**: `prototype_thermo/thermo_prototype.tscn` & `prototype_thermo/thermo_prototype.gd`
- **Monopoly Main**: `games/monopoly/scenes/main.tscn` & `games/monopoly/scenes/main.gd`
- **Shared Dialogue & Filter**: `ui/dialogue_ui/dialogue_ui.tscn`, `ui/vignette/vignette.tscn`, `systems/dialogue/dialogue_runner.gd`
- **DB Client (Dev)**: `systems/network/env_loader.gd`, `systems/network/turso_client.gd` (reads `.env`)
- **Cloudflare Worker**: `worker/src/index.ts`, `worker/schema.sql`, `worker/wrangler.toml`

## Directory Map
```text
.agents/skills/        → Workspace AI skills (codebase-onboarding)
addons/                → dialogue_manager (4.1.0), godot_ai MCP plugin
assets/                → Shared pixel fonts (m5x7, monogram-extended), SFX, themes
games/monopoly/        → Monopoly Tycoon scaffolding (scenes, board, dialogue)
prototype_thermo/      → Active 10x10 Water Thermodynamics Roguelike & Home Workshop
systems/dialogue/      → Shared CharacterProfile, CharacterDatabase, DialogueRunner
systems/network/       → EnvLoader (.env) and TursoClient (/v2/pipeline)
ui/                    → Shared DialogueUI and breathing VignetteFilter shader
worker/                → Cloudflare Worker + Turso SQL schema (ignored by Godot)
```

## Core Data Flows
### 1. Thermodynamics Tick & Home Benchmark
1. Player places/erases machines or traces A→B `PipeRun`s via `GridEditor` (`ui/grid_editor.gd` + `sim/pipe_router.gd`) → updates `sim.board` (`BoardState`).
2. In `HOME_WORKSHOP`, edits auto-save `sim.board.to_json()` to `profile.home_board_json` and run `ThermoSim.benchmark_board_json(json, 25)` synchronously to set `home_credits_per_min = power * 0.5`.
3. During `RUN`, `Timer` (`0.35s / speed_mult`) calls `sim.step_tick()` → `ThermalRules` + `EnergySolver` + `FlowSolver` → emits `tick_completed` and `turbine_scored` → `BoardView3D` tweens packets and animates machines.

### 2. Worker API Routes (`worker/src/index.ts`)
- `GET /health` → `SELECT 1` connectivity check
- `GET /players/:id` / `PUT /players/:id/state` → upsert player cash, gems, `state_json`
- `GET /ventures/:id` / `POST /ventures/:id/interact` → visit & log interactions
- `POST /iap/verify` → `501` placeholder for Play/StoreKit verification

## Conventions & Gotchas
- **Naming**: `snake_case.gd`/`.tscn` files; `PascalCase` `class_name`s.
- **Inner Class Scoping**: In GDScript 4, inner classes (e.g. `ThermoData.BoardState`) must qualify outer constants/statics (`ThermoData.PART_DEFS`, `ThermoData.GRID_WIDTH`).
- **Dialogue Preload**: Use runtime `load()` (`DialogueRunner.play_path`) rather than `preload()` on `.dialogue` files to avoid boot parse errors if the import plugin hasn't run.
- **Input Double-Fire**: `emulate_touch_from_mouse=true` is enabled; listen only to `InputEventMouseButton` for grid taps.
- **Git History**: Not a git repository (`.git` absent); no git branch/commit conventions to detect.

## Common Tasks
- **Run & Verify Game**: Use `godot-ai` MCP (`project_run(mode="main")` + `logs_read(source="editor"|"game")`) or open `project.godot` in Godot 4.7.2.
- **Typecheck Worker**: `cd worker && npm run typecheck`
- **Where to Look**:
  | I want to... | Look at... |
  |---|---|
  | Add a part, stage, or draft card | `prototype_thermo/data/part_registry.gd` & `board_state.gd` |
  | Modify thermal math, flow, or pipe routing | `prototype_thermo/sim/` (`energy_solver.gd`, `thermal_rules.gd`, `block_thermal_solver.gd`, `layer_pump_solver.gd`, `flow_solver.gd`, `pipe_router.gd`) |
  | Material & thermodynamics constants | `docs/ai/materials-physics.md` & `prototype_thermo/data/part_registry.gd` |
  | Modify 3D meshes, pipes, or board themes | `prototype_thermo/view/` (`board_view_3d.gd`, `part_mesh_factory.gd`, `pipe_mesh_factory.gd`) |
  | Change Hub, Shop, or HUD | `prototype_thermo/thermo_prototype.tscn` & `prototype_thermo/ui/` |
  | Change local save schema / idle math | `prototype_thermo/data/profile_store.gd` |
  | Add backend endpoints or tables | `worker/src/index.ts` & `worker/schema.sql` |
