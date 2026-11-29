# Godot 4 Coding & Architecture Rules

## 1. Strict Modularity & File Size Limits
- **Soft Cap:** 300 lines per `.gd` file. **Hard Cap:** 400 lines.
- If a feature pushes a script past 350–400 lines, split it by responsibility before adding new logic.
- **Directory Layout (per game/prototype module):**
  - `data/` — Pure `RefCounted` / `Resource` schemas, registries, JSON save/load (`part_registry.gd`, `board_state.gd`, `profile_store.gd`). Zero `Node` or 3D/UI dependencies.
  - `sim/` — Headless deterministic simulation (`thermo_sim.gd`, `thermal_rules.gd`, `flow_solver.gd`). Must run without a viewport or scene tree.
  - `view/` — 3D meshes, camera rig, animations, pixel-art viewport (`board_view_3d.gd`, `ark_environment_3d.gd`, `camera_rig.gd`, `part_mesh_factory.gd`).
  - `ui/` — Thin HUD/modal controllers (`hud_controller.gd`, `hub_overlay.gd`, `draft_overlay.gd`, `shop_overlay.gd`). Never put simulation math in UI scripts.

## 2. GDScript Standards
- **Static Typing Everywhere:** Type all variables, parameters, return values, and typed arrays (`Array[WaterPacket]`, `Dictionary`). Avoid untyped `var x = ...` unless inferred unambiguously (`var x := 0`).
- **Data-Driven Parts:** Never hardcode part stats in `if/elif` chains across multiple files. Define footprint (`size: Vector2i`), port offsets (`inlet_offset`, `outlet_offset`), thermal deltas, and costs in one central `PartDef` registry.
- **Signal-Down / Call-Up:** `sim/` emits typed signals (`tick_completed`, `machine_triggered`, `packet_stalled`); `view/` and `ui/` listen to them. `sim/` must never hold references to `Node3D` or `Control`.
- **Single Source of Truth for Grid Coordinates:** All grid-to-world math and multi-tile occupancy lookups go through `BoardState` helpers.

## 3. Multi-Tile & Input Hygiene
- Multi-tile parts store one anchor `pos: Vector2i` plus `rotation: int` (`0..3`) and register all occupied cells in `BoardState`. Erasing any occupied cell removes and refunds the entire part.
- Keep mouse/touch input handling in one dedicated input controller; never duplicate `InputEventMouseButton` and `InputEventScreenTouch` for the same action when `emulate_touch_from_mouse=true`.

## 4. Verification Gate (Required After Every Edit)
- Run the scene via Godot MCP (or headless check) and confirm **0 parser errors** and **0 runtime errors**.
- Whenever touching `sim/` or `data/`, verify a headless 20-tick benchmark test passes with deterministic output.