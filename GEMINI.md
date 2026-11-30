# Steam Ark: Developer & Agent Guide

> **Scope:** Godot `4.7.2-stable` mobile-landscape (`1280×720`) workspace (`prototype_thermo/` active roguelike, `games/monopoly/` scaffolding, shared `systems/`/`ui/`, and `worker/` Cloudflare + Turso backend).

## Tech Stack
- **Engine:** Godot `4.7.2-stable` (`Forward Plus`, Jolt Physics, `emulate_touch_from_mouse=true`)
- **Language:** Typed GDScript (`class_name`)
- **Backend / DB:** Cloudflare Worker (TypeScript, Wrangler 3) → Turso (libSQL)
- **Plugins / Save:** `DialogueManager` 4.1.0, `godot-ai` MCP, `user://thermo_profile.json` (`ProfileStore`)

## Rules & Architecture
- **Coding Rules:** Read `docs/ai/godot-coding-rules.md` before editing `.gd` or `.tscn` files. **Hard cap: 400 lines max per `.gd` file.**
- **Headless Isolation:** Keep `prototype_thermo/data/` and `prototype_thermo/sim/` free of `Node3D`/`Control` so `ThermoSim.benchmark_board_json()` runs headless.
- **Coordinates & Input:** `Vector2i(x, y)` → `Vector3(x, -y, 0)`. Handle `InputEventMouseButton` (`MOUSE_BUTTON_LEFT`) only (never duplicate `InputEventScreenTouch`).
- **Secrets:** Never bundle `TURSO_AUTH_TOKEN` in client builds; route DB calls through `worker/`.

## Commands
- **Run Scene (Godot MCP):** `scene_open("res://prototype_thermo/thermo_prototype.tscn")` → `project_run(mode="main")` → `logs_read("editor"|"game")`
- **Worker:** `cd worker && npm run dev` / `npm run typecheck` / `npm run deploy`

## Key Entry Points
- **Active Scene:** `prototype_thermo/thermo_prototype.tscn` (`thermo_prototype.gd`)
- **Thermodynamics:** `prototype_thermo/{data,sim,view,ui}/`
- **Monopoly / Shared / Backend:** `games/monopoly/scenes/main.tscn`, `systems/`, `ui/`, `worker/src/index.ts`
- **Full Onboarding:** `docs/ai/CODEBASE_ONBOARDING.md`
