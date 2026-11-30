class_name FlowSolver
extends RefCounted

## Headless pipe-priority routing, 4-way elbow deflection, and gravity/buoyancy fallback.


static func default_flow_dir(state: PartRegistry.State) -> Vector2i:
	if state == PartRegistry.State.STEAM:
		return Vector2i(0, -1)
	return Vector2i(0, 1)


static func is_open_air_blocked(pos: Vector2i, board: BoardState) -> bool:
	var machine := board.get_machine_at(pos)
	return machine != null and PartRegistry.is_solid_machine(machine.part_id)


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


static func _packet_bucket(pkt: BoardState.WaterPacket) -> int:
	if pkt.in_pipe:
		return 0
	return 2 if pkt.state == PartRegistry.State.STEAM else 1


static func resolve_lockstep_move(sim: ThermoSim, processed_ids: Dictionary, superheated_second_step: bool) -> void:
	var intended: Dictionary = {} # id -> Vector2i
	var exiting: Dictionary = {} # id -> bool
	var occ_by_bucket_pos: Dictionary = {} # Vector3i(x, y, bucket) -> WaterPacket
	var liquid_vol: Dictionary = {} # Vector2i -> int mL
	var gas_vol: Dictionary = {} # Vector2i -> int mL

	for pkt in sim.packets:
		occ_by_bucket_pos[Vector3i(pkt.pos.x, pkt.pos.y, _packet_bucket(pkt))] = pkt
		if not pkt.in_pipe:
			if pkt.state == PartRegistry.State.STEAM:
				gas_vol[pkt.pos] = int(gas_vol.get(pkt.pos, 0)) + pkt.get_volume_ml()
			else:
				liquid_vol[pkt.pos] = int(liquid_vol.get(pkt.pos, 0)) + pkt.get_volume_ml()

	for pkt in sim.packets:
		if pkt.stalled or processed_ids.has(pkt.id):
			intended[pkt.id] = pkt.pos
			continue
		if superheated_second_step and not (pkt.superheated and pkt.state == PartRegistry.State.STEAM):
			intended[pkt.id] = pkt.pos
			continue
		if not superheated_second_step and pkt.trapped_ticks > 0:
			pkt.trapped_ticks -= 1
			if pkt.trapped_ticks > 0:
				sim.machine_triggered.emit(pkt.pos, "pressure_valve", "charge")
				intended[pkt.id] = pkt.pos
				continue
			pkt.power_mult = 3
			sim.machine_triggered.emit(pkt.pos, "pressure_valve", "release")
		elif superheated_second_step and pkt.trapped_ticks > 0:
			intended[pkt.id] = pkt.pos
			continue

		if pkt.in_pipe and not sim.board.pipe_layer.has(pkt.pos):
			pkt.in_pipe = false

		var move_dir := Vector2i.ZERO
		if pkt.in_pipe:
			move_dir = compute_move_dir(pkt, sim.board, sim.flow_map, sim.t_split_dirs, sim._t_split_rr)
		else:
			move_dir = open_air_move_dir(pkt, sim.board, liquid_vol, gas_vol, sim.current_tick)
		var target := pkt.pos + move_dir
		if not sim.board.is_in_bounds(target):
			exiting[pkt.id] = true
		else:
			intended[pkt.id] = target

	# 1. Head-on swap collision check (same bucket only)
	for pkt in sim.packets:
		if exiting.has(pkt.id) or intended[pkt.id] == pkt.pos:
			continue
		var tgt: Vector2i = intended[pkt.id]
		var key := Vector3i(tgt.x, tgt.y, _packet_bucket(pkt))
		if occ_by_bucket_pos.has(key):
			var other: BoardState.WaterPacket = occ_by_bucket_pos[key]
			if not exiting.has(other.id) and intended[other.id] == pkt.pos:
				intended[pkt.id] = pkt.pos
				intended[other.id] = other.pos

	# 2. Competing merge collision check (allow combining if same state & within tile volume cap)
	var target_groups: Dictionary = {} # Vector3i -> Array[BoardState.WaterPacket]
	for pkt in sim.packets:
		if exiting.has(pkt.id) or intended[pkt.id] == pkt.pos:
			continue
		var tgt: Vector2i = intended[pkt.id]
		var bkey := Vector3i(tgt.x, tgt.y, _packet_bucket(pkt))
		if not target_groups.has(bkey):
			target_groups[bkey] = []
		(target_groups[bkey] as Array).append(pkt)
	for bkey in target_groups.keys():
		var group: Array = target_groups[bkey]
		if group.size() <= 1:
			continue
		var total_vol := 0
		var first_state: int = (group[0] as BoardState.WaterPacket).state
		var can_merge := true
		for c: BoardState.WaterPacket in group:
			total_vol += c.get_volume_ml()
			if c.state != first_state or total_vol > PartRegistry.TILE_VOLUME_CAP_ML:
				can_merge = false
				break
		if not can_merge:
			for c in group:
				intended[c.id] = c.pos

	# 3. Backpressure chain propagation (same bucket only, unless mergeable within cap)
	var changed := true
	while changed:
		changed = false
		var blocked_cells: Dictionary = {}
		var cell_vols: Dictionary = {}
		for pkt in sim.packets:
			if not exiting.has(pkt.id) and intended[pkt.id] == pkt.pos:
				var bk := Vector3i(pkt.pos.x, pkt.pos.y, _packet_bucket(pkt))
				blocked_cells[bk] = pkt
				cell_vols[bk] = int(cell_vols.get(bk, 0)) + pkt.get_volume_ml()
		for pkt in sim.packets:
			if not exiting.has(pkt.id) and intended[pkt.id] != pkt.pos:
				var t: Vector2i = intended[pkt.id]
				var bk := Vector3i(t.x, t.y, _packet_bucket(pkt))
				if blocked_cells.has(bk):
					var blocker: BoardState.WaterPacket = blocked_cells[bk]
					if blocker.state == pkt.state and int(cell_vols[bk]) + pkt.get_volume_ml() <= PartRegistry.TILE_VOLUME_CAP_ML:
						cell_vols[bk] = int(cell_vols[bk]) + pkt.get_volume_ml()
					else:
						intended[pkt.id] = pkt.pos
						changed = true

	# 4. Commit non-overlapping moves
	var next_packets: Array[BoardState.WaterPacket] = []
	for pkt in sim.packets:
		if exiting.has(pkt.id):
			continue
		var tgt: Vector2i = intended[pkt.id]
		if tgt != pkt.pos:
			if sim.t_split_dirs.has(pkt.pos):
				sim._t_split_rr[pkt.pos] = int(sim._t_split_rr.get(pkt.pos, 0)) + 1
			pkt.last_dir = tgt - pkt.pos
			pkt.pos = tgt
			pkt.idle_ticks = 0
			if pkt.in_pipe and not sim.board.pipe_layer.has(tgt):
				pkt.in_pipe = false
			var machine := sim.board.get_machine(pkt.pos)
			if machine != null and machine.part_id == "pressure_valve" and pkt.in_pipe and sim.board.pipe_layer.has(pkt.pos) and pkt.power_mult < 3:
				pkt.trapped_ticks = 3
				sim.machine_triggered.emit(pkt.pos, "pressure_valve", "charge")
		elif not pkt.in_pipe:
			pkt.idle_ticks += 1
			var m_here := sim.board.get_machine_at(pkt.pos)
			if pkt.state == PartRegistry.State.STEAM and pkt.pos.y <= sim.board.unlocked_rect.position.y and pkt.idle_ticks >= 1:
				if m_here == null or (m_here.part_id != "condenser" and m_here.part_id != "turbine"):
					continue
			if pkt.state == PartRegistry.State.WATER and pkt.pos.y >= sim.board.unlocked_rect.end.y - 1 and pkt.idle_ticks >= 2:
				if m_here == null or (m_here.part_id != "pump" and m_here.part_id != "boiler" and m_here.part_id != "overclock_boiler"):
					continue
		else:
			pkt.idle_ticks = 0
		next_packets.append(pkt)
	sim.packets = next_packets
