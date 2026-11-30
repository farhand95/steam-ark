class_name BoardState
extends RefCounted

## Pure data model for the two-layer 10x10 board, packets, RunState, and JSON serialization.


class PartInstance extends RefCounted:
	const BIT_RIGHT: int = 1
	const BIT_DOWN: int = 2
	const BIT_LEFT: int = 4
	const BIT_UP: int = 8

	var part_id: String
	var pos: Vector2i
	var rotation: int
	var connections: int = 0

	func _init(p_id: String = "", p_pos: Vector2i = Vector2i.ZERO, p_rot: int = 0, p_conn: int = 0) -> void:
		part_id = p_id
		pos = p_pos
		rotation = posmod(p_rot, 4)
		connections = p_conn

	func to_dict() -> Dictionary:
		var d := {"id": part_id, "x": pos.x, "y": pos.y, "rot": rotation}
		if connections != 0:
			d["conn"] = connections
		return d
	static func from_dict(d: Dictionary) -> PartInstance:
		return PartInstance.new(str(d.get("id", "")), Vector2i(int(d.get("x", 0)), int(d.get("y", 0))), int(d.get("rot", 0)), int(d.get("conn", 0)))
	static func dir_to_bit(dir: Vector2i) -> int:
		if dir == Vector2i(1, 0): return BIT_RIGHT
		if dir == Vector2i(0, 1): return BIT_DOWN
		if dir == Vector2i(-1, 0): return BIT_LEFT
		if dir == Vector2i(0, -1): return BIT_UP
		return 0


class PipeRun extends RefCounted:
	var id: int
	var cells: Array[Vector2i] = []

	func _init(p_id: int = 1, p_cells: Array[Vector2i] = []) -> void:
		id = p_id
		cells = p_cells.duplicate()


class WaterPacket extends RefCounted:
	var id: int
	var pos: Vector2i
	var prev_pos: Vector2i
	var state: PartRegistry.State
	var last_dir: Vector2i
	var mass_g: int = PartRegistry.WATER_MASS_G
	var temp_c: float = 25.0
	var stalled: bool = false
	var trapped_ticks: int = 0
	var power_mult: int = 1
	var superheated: bool = false
	var in_pipe: bool = false
	var idle_ticks: int = 0

	func _init(
		p_id: int,
		p_pos: Vector2i,
		p_state: PartRegistry.State = PartRegistry.State.WATER,
		p_dir: Vector2i = Vector2i(0, 1),
		p_mass_g: int = PartRegistry.WATER_MASS_G,
		p_temp_c: float = 25.0
	) -> void:
		id = p_id
		pos = p_pos
		prev_pos = p_pos
		state = p_state
		last_dir = p_dir
		mass_g = p_mass_g
		temp_c = p_temp_c

	func get_volume_ml() -> int:
		return mass_g * 2 if state == PartRegistry.State.STEAM else mass_g

	static func format_mass_si(p_mass_g: int) -> String:
		return "%.1f kg" % (float(p_mass_g) / 1000.0)

	static func format_volume_si(p_vol_ml: int) -> String:
		return "%.1f L" % (float(p_vol_ml) / 1000.0)


class RunState extends RefCounted:
	var stage_id: int = 1
	var stage_title: String = "Sector 4 Soup Heater"
	var round_index: int = 1
	var max_rounds: int = 3
	var quotas: Array[int] = [40, 85, 140]
	var expand_rounds: Array[int] = [3]
	var inventory: Dictionary = {}
	var toolbox_parts: Array[String] = []
	var upgrades: Array[String] = []
	var total_run_score: int = 0

	func _init() -> void:
		start_stage(1, [])

	func reset_new_run() -> void:
		start_stage(stage_id, toolbox_parts)

	func start_stage(p_stage_id: int, p_toolbox: Array[String] = []) -> void:
		var stage_def := PartRegistry.get_stage_def(p_stage_id)
		stage_id = int(stage_def["id"])
		stage_title = str(stage_def["title"])
		max_rounds = int(stage_def["rounds"])

		quotas.clear()
		for q in stage_def["quotas"]:
			quotas.append(int(q))

		expand_rounds.clear()
		for er in stage_def["expand_rounds"]:
			expand_rounds.append(int(er))

		round_index = 1
		total_run_score = 0
		upgrades.clear()
		toolbox_parts = p_toolbox.duplicate()

		inventory = {
			"water_tank": 1,
			"pump": 1,
			"boiler": 1,
			"condenser": 1,
			"turbine": 1,
			"pipe": 3,
			"pressure_valve": 1,
			"overclock_boiler": 0,
			"metal_block": 3,
			"insulator_block": 3,
			"fire_pit": 1,
			"layer_pump_fwd": 1,
			"layer_pump_bwd": 1,
		}
		for pid in toolbox_parts:
			if PartRegistry.PART_DEFS.has(pid):
				inventory[pid] = get_stock(pid) + 1

	func get_stock(part_id: String) -> int:
		return int(inventory.get(part_id, 0))

	func consume_part(part_id: String) -> bool:
		var cur := get_stock(part_id)
		if cur <= 0:
			return false
		inventory[part_id] = cur - 1
		return true

	func refund_part(part_id: String) -> void:
		inventory[part_id] = get_stock(part_id) + 1

	func get_current_quota() -> int:
		return quotas[clampi(round_index - 1, 0, quotas.size() - 1)]

	func get_upgrade_count(upgrade_id: String) -> int:
		var count := 0
		for u in upgrades:
			if u == upgrade_id:
				count += 1
		return count

	func get_max_ticks() -> int:
		return PartRegistry.BASE_MAX_TICKS + 3 * get_upgrade_count("extended_cycle")

	func apply_draft_option(option: Dictionary, board: BoardState = null) -> void:
		if option.has("parts"):
			var bundle: Dictionary = option["parts"]
			for pid in bundle.keys():
				inventory[pid] = get_stock(pid) + int(bundle[pid])
		if option.has("upgrade"):
			upgrades.append(str(option["upgrade"]))
		if option.get("expand", false) and board != null:
			board.expand_grid()


var grid_size: Vector2i = Vector2i(PartRegistry.GRID_WIDTH, PartRegistry.GRID_HEIGHT)
var unlocked_rect: Rect2i = Rect2i(2, 2, 6, 6)
var pipe_layer: Dictionary = {} # Vector2i -> PartInstance
var pipe_runs: Array[PipeRun] = []
var _next_pipe_run_id: int = 1
var machine_layer: Dictionary = {} # Vector2i (anchor) -> PartInstance
var _machine_occupancy: Dictionary = {} # Vector2i (any occupied cell) -> PartInstance


static func rot_to_dir(rot: int) -> Vector2i:
	match posmod(rot, 4):
		0: return Vector2i(1, 0)
		1: return Vector2i(0, 1)
		2: return Vector2i(-1, 0)
		_: return Vector2i(0, -1)


static func get_occupied_cells(part: PartInstance) -> Array[Vector2i]:
	var def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(part.part_id, null)
	if def and def.size.x > 1:
		return [part.pos, part.pos + rot_to_dir(part.rotation)]
	return [part.pos]


static func get_outlet_cell(part: PartInstance) -> Vector2i:
	var def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(part.part_id, null)
	if def and def.has_inlet_outlet:
		return part.pos + rot_to_dir(part.rotation)
	return part.pos


func is_in_grid(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < grid_size.x and pos.y >= 0 and pos.y < grid_size.y
func is_in_bounds(pos: Vector2i) -> bool:
	return unlocked_rect.has_point(pos)
func is_max_expanded() -> bool:
	return unlocked_rect == Rect2i(0, 0, grid_size.x, grid_size.y)
func expand_grid() -> bool:
	if is_max_expanded():
		return false
	var full_rect := Rect2i(0, 0, grid_size.x, grid_size.y)
	var next_rect := unlocked_rect.grow(1).intersection(full_rect)
	if next_rect == unlocked_rect:
		return false
	unlocked_rect = next_rect
	return true
func is_cell_passable(pos: Vector2i) -> bool:
	if not is_in_bounds(pos):
		return false
	if pipe_layer.has(pos):
		return true
	var machine: PartInstance = _machine_occupancy.get(pos, null)
	return machine == null or not PartRegistry.is_solid_machine(machine.part_id)
func get_pipe(pos: Vector2i) -> PartInstance:
	return pipe_layer.get(pos, null)
func get_machine(pos: Vector2i) -> PartInstance:
	return machine_layer.get(pos, null)
func get_machine_at(cell: Vector2i) -> PartInstance:
	return _machine_occupancy.get(cell, null)
func get_part(pos: Vector2i) -> PartInstance:
	return _machine_occupancy[pos] if _machine_occupancy.has(pos) else pipe_layer.get(pos, null)


func can_place_machine(part_id: String, anchor: Vector2i, rot: int, ignore_part: PartInstance = null) -> bool:
	if not PartRegistry.PART_DEFS.has(part_id):
		return false
	var temp := PartInstance.new(part_id, anchor, rot)
	for cell in get_occupied_cells(temp):
		if not is_in_bounds(cell):
			return false
		var existing: PartInstance = _machine_occupancy.get(cell, null)
		if existing != null and existing != ignore_part:
			return false
	return true


func find_valid_machine_rotation(part_id: String, anchor: Vector2i, start_rot: int = 0) -> int:
	for offset in range(4):
		var r := posmod(start_rot + offset, 4)
		if can_place_machine(part_id, anchor, r):
			return r
	return -1


func rotate_machine(cell: Vector2i) -> bool:
	var m := get_machine_at(cell)
	if m == null:
		return false
	for offset in range(1, 4):
		var next_rot := posmod(m.rotation + offset, 4)
		if can_place_machine(m.part_id, m.pos, next_rot, m):
			for old_c in get_occupied_cells(m):
				_machine_occupancy.erase(old_c)
			m.rotation = next_rot
			for new_c in get_occupied_cells(m):
				_machine_occupancy[new_c] = m
			return true
	return false


func set_part(part: PartInstance) -> void:
	if not is_in_bounds(part.pos) or not PartRegistry.PART_DEFS.has(part.part_id):
		return
	if PartRegistry.is_pipe_part(part.part_id):
		pipe_layer[part.pos] = part
	else:
		if not can_place_machine(part.part_id, part.pos, part.rotation):
			return
		machine_layer[part.pos] = part
		for c in get_occupied_cells(part):
			_machine_occupancy[c] = part


func remove_pipe(pos: Vector2i) -> void:
	pipe_layer.erase(pos)


func remove_machine(cell: Vector2i) -> PartInstance:
	var m: PartInstance = _machine_occupancy.get(cell, null)
	if m == null:
		return null
	machine_layer.erase(m.pos)
	for c in get_occupied_cells(m):
		_machine_occupancy.erase(c)
	return m


func remove_part(pos: Vector2i) -> void:
	remove_machine(pos)
	pipe_layer.erase(pos)


func clear() -> void:
	pipe_layer.clear()
	pipe_runs.clear()
	_next_pipe_run_id = 1
	machine_layer.clear()
	_machine_occupancy.clear()
	unlocked_rect = Rect2i(2, 2, 6, 6)


func _serialize_layer(layer: Dictionary) -> Array:
	var out: Array = []
	var sorted_keys := layer.keys()
	sorted_keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	for key in sorted_keys:
		var part: PartInstance = layer[key]
		out.append(part.to_dict())
	return out


func to_json() -> String:
	return JSON.stringify({
		"grid_size": [grid_size.x, grid_size.y],
		"unlocked_rect": [
			unlocked_rect.position.x,
			unlocked_rect.position.y,
			unlocked_rect.size.x,
			unlocked_rect.size.y,
		],
		"pipe_runs": _serialize_pipe_runs(),
		"machines": _serialize_layer(machine_layer),
	})


func _serialize_pipe_runs() -> Array:
	var out: Array = []
	for run in pipe_runs:
		var pts: Array = []
		for c in run.cells:
			pts.append([c.x, c.y])
		out.append({"id": run.id, "cells": pts})
	return out


func from_json(json_str: String) -> bool:
	var parsed: Variant = JSON.parse_string(json_str)
	if not (parsed is Dictionary):
		return false

	var data: Dictionary = parsed
	var size_arr: Variant = data.get("grid_size", [PartRegistry.GRID_WIDTH, PartRegistry.GRID_HEIGHT])
	if size_arr is Array and size_arr.size() >= 2:
		grid_size = Vector2i(int(size_arr[0]), int(size_arr[1]))

	var rect_arr: Variant = data.get("unlocked_rect", [2, 2, 6, 6])
	if rect_arr is Array and rect_arr.size() >= 4:
		unlocked_rect = Rect2i(int(rect_arr[0]), int(rect_arr[1]), int(rect_arr[2]), int(rect_arr[3]))
	else:
		unlocked_rect = Rect2i(2, 2, 6, 6)

	pipe_layer.clear()
	pipe_runs.clear()
	_next_pipe_run_id = 1
	machine_layer.clear()
	_machine_occupancy.clear()

	var raw_machines: Variant = data.get("machines", [])
	if raw_machines is Array:
		for item in raw_machines:
			if item is Dictionary:
				set_part(PartInstance.from_dict(item))

	var raw_runs: Variant = data.get("pipe_runs", [])
	if raw_runs is Array:
		for r in raw_runs:
			if r is Dictionary and r.get("cells") is Array:
				var cells: Array[Vector2i] = []
				for pt in r["cells"]:
					if pt is Array and pt.size() >= 2:
						cells.append(Vector2i(int(pt[0]), int(pt[1])))
				if cells.size() >= 2:
					PipeRouter.add_pipe_run(self, cells)

	return true


static func grid_to_world(pos: Vector2i) -> Vector3:
	return Vector3(float(pos.x), -float(pos.y), 0.0)
