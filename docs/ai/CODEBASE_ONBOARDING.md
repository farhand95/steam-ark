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
- **Active Game (`prototype_thermo/`)**: Strict MVC-style split:
  - `ThermoData` (pure data classes, `RunState`, `BoardState` JSON serialization, `STAGES`, `DRAFT_POOL`, `GUILD_REWARDS`).
  - `ThermoProfile` (local JSON persistence at `user://thermo_profile.json`, idle credit accrual, toolbox loadout, themes).
  - `ThermoSim` (headless deterministic tick engine + `benchmark_board_json()`).
  - `ThermoBoard3D` (3D mesh/tween renderer + `apply_theme()`).
  - `thermo_prototype.gd` (UI overlays: Ark Hub, Ark Shop, Draft, Guild Reward, Fail; camera zoom/pan; procedural chime audio).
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
1. Player places/rotates/erases parts in `thermo_prototype.gd` (`_handle_grid_tap`) → updates `sim.board` (`ThermoData.BoardState`).
2. In `HOME_WORKSHOP`, edits auto-save `sim.board.to_json()` to `profile.home_board_json` and run `ThermoSim.benchmark_board_json(json, 20)` synchronously to set `home_credits_per_min = power * 0.5`.
3. During `RUN`, `Timer` (`0.35s / speed_mult`) calls `sim.step_tick()` → emits `tick_completed` and `turbine_scored` → `ThermoBoard3D` tweens packets over `tick_duration` and punches turbines.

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
  | Add a part, stage, or draft card | `prototype_thermo/thermo_data.gd` & `thermo_sim.gd` |
  | Modify 3D meshes or board themes | `prototype_thermo/thermo_board_3d.gd` |
  | Change Hub, Shop, or HUD | `prototype_thermo/thermo_prototype.tscn` & `.gd` |
  | Change local save schema / idle math | `prototype_thermo/thermo_profile.gd` |
  | Add backend endpoints or tables | `worker/src/index.ts` & `worker/schema.sql` |
