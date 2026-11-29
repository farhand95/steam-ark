class_name FlowSolver
extends RefCounted

## Headless pipe-priority routing, 4-way elbow deflection, and gravity/buoyancy fallback.


static func default_flow_dir(state: PartRegistry.State) -> Vector2i:
	if state == PartRegistry.State.STEAM:
		return Vector2i(0, -1)
	return Vector2i(0, 1)


static func is_open_air_blocked(pos: Vector2i, board: BoardState) -> bool:
	var machine := board.get_machine_at(pos)
	return machine != null and machine.part_id == "water_tank"


static func compute_move_dir(
	pkt: BoardState.WaterPacket,
	board: BoardState,
	flow_map: Dictionary = {},
	_t_split_dirs: Dictionary = {},
	_t_split_rr: Dictionary = {}
) -> Vector2i:
	if pkt.in_pipe and board.pipe_layer.has(pkt.pos):
		if flow_map.has(pkt.pos):
			return flow_map[pkt.pos]
		pkt.in_pipe = false

	var dir := default_flow_dir(pkt.state)
	var target := pkt.pos + dir
	if board.is_in_bounds(target) and is_open_air_blocked(target, board):
		return Vector2i.ZERO
	return dir


static func open_air_move_dir(
	pkt: BoardState.WaterPacket,
	board: BoardState,
	liquid_vol: Dictionary,
	gas_vol: Dictionary,
	lateral_bias: int
) -> Vector2i:
	var is_gas := (pkt.state == PartRegistry.State.STEAM)
	var vol_map := gas_vol if is_gas else liquid_vol
	var primary := Vector2i(0, -1) if is_gas else Vector2i(0, 1)
	var p_tgt := pkt.pos + primary
	if board.is_in_bounds(p_tgt) and not is_open_air_blocked(p_tgt, board) and int(vol_map.get(p_tgt, 0)) + pkt.get_volume_ml() <= PartRegistry.TILE_VOLUME_CAP_ML:
		return primary
	var lat_order: Array = [-1, 1] if (pkt.id + lateral_bias) % 2 == 0 else [1, -1]
	for dx in lat_order:
		var s_tgt := pkt.pos + Vector2i(dx, 0)
		if board.is_in_bounds(s_tgt) and not is_open_air_blocked(s_tgt, board) and int(vol_map.get(s_tgt, 0)) + pkt.get_volume_ml() <= PartRegistry.TILE_VOLUME_CAP_ML:
			return Vector2i(dx, 0)
	return Vector2i.ZERO


static func deflect_elbow(dir: Vector2i, rot: int, state: PartRegistry.State) -> Vector2i:
	match posmod(rot, 4):
		0: # └ Up (0,-1) & Right (1,0)
			if dir == Vector2i(0, 1):
				return Vector2i(1, 0)
			if dir == Vector2i(-1, 0):
				return Vector2i(0, -1)
			if dir == Vector2i.ZERO:
				return Vector2i(1, 0)
		1: # ┌ Down (0,1) & Right (1,0)
			if dir == Vector2i(0, -1):
				return Vector2i(1, 0)
			if dir == Vector2i(-1, 0):
				return Vector2i(0, 1)
			if dir == Vector2i.ZERO:
				return Vector2i(1, 0)
		2: # ┐ Down (0,1) & Left (-1,0)
			if dir == Vector2i(0, -1):
				return Vector2i(-1, 0)
			if dir == Vector2i(1, 0):
				return Vector2i(0, 1)
			if dir == Vector2i.ZERO:
				return Vector2i(-1, 0)
		3: # ┘ Up (0,-1) & Left (-1,0)
			if dir == Vector2i(0, 1):
				return Vector2i(-1, 0)
			if dir == Vector2i(1, 0):
				return Vector2i(0, -1)
			if dir == Vector2i.ZERO:
				return Vector2i(-1, 0)
	return default_flow_dir(state)
