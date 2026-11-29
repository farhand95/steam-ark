class_name ThermoSim
extends RefCounted

## Pure headless water/steam thermodynamics simulation engine with ONI-style
## 1-packet-per-tile backpressure and PipeValidator flow_map routing.

signal tick_completed(tick: int, power: int, packets: Array)
signal turbine_scored(grid_pos: Vector2i, points: int)
signal condenser_updated(grid_pos: Vector2i, current_mass: int, max_mass: int)
signal machine_triggered(grid_pos: Vector2i, part_id: String, action: String)
signal simulation_reset
signal simulation_finished(final_power: int, quota_met: bool)

const MAX_PACKETS: int = 40
const STEAM_TURBINE_POWER: int = 10
const WATER_TURBINE_POWER: int = 2

var board: BoardState = BoardState.new()
var packets: Array[BoardState.WaterPacket] = []
var current_tick: int = 0
var max_ticks: int = PartRegistry.BASE_MAX_TICKS
var power_score: int = 0
var target_quota: int = 40
var steam_bonus: int = 0
var water_bonus: int = 0
var infinite_mode: bool = false
var total_heat_added_kj: float = 0.0
var total_heat_removed_kj: float = 0.0
var turbine_work_kj: float = 0.0

var flow_map: Dictionary = {} # Vector2i -> Vector2i
var t_split_dirs: Dictionary = {} # Vector2i -> Array[Vector2i]
var boiler_queues: Dictionary = {} # Vector2i -> Array[Dictionary]
var condenser_buffers: Dictionary = {} # Vector2i -> int

var _next_packet_id: int = 1
var _pending_tank_spawns: Array[Vector2i] = []
var _t_merge_rr: Dictionary = {} # Vector2i -> int
var _t_split_rr: Dictionary = {} # Vector2i -> int


func configure_from_run(run_state: BoardState.RunState) -> void:
	max_ticks = run_state.get_max_ticks()
	target_quota = run_state.get_current_quota()
	steam_bonus = 5 * run_state.get_upgrade_count("copper_coils")
	water_bonus = 4 * run_state.get_upgrade_count("hydro_fins")


func reset() -> void:
	packets.clear()
	_pending_tank_spawns.clear()
	boiler_queues.clear()
	condenser_buffers.clear()
	_t_merge_rr.clear()
	_t_split_rr.clear()
	current_tick = 0
	power_score = 0
	total_heat_added_kj = 0.0
	total_heat_removed_kj = 0.0
	turbine_work_kj = 0.0
	_next_packet_id = 1
	var vres := PipeValidator.validate(board)
	flow_map = vres.flow_map if vres.ok else {}
	t_split_dirs = vres.t_split_dirs if vres.ok else {}
	simulation_reset.emit()


func is_finished() -> bool:
	return false if infinite_mode else current_tick >= max_ticks


func queue_tank_spawn(pos: Vector2i) -> void:
	if not _pending_tank_spawns.has(pos):
		_pending_tank_spawns.append(pos)


func trigger_all_tanks() -> void:
	var sorted_positions := board.machine_layer.keys()
	sorted_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	for pos in sorted_positions:
		var part: BoardState.PartInstance = board.machine_layer[pos]
		if part.part_id == "water_tank":
			queue_tank_spawn(pos)


func notify_part_placed(pos: Vector2i, part_id: String) -> void:
	if part_id == "water_tank" and current_tick >= 1:
		queue_tank_spawn(pos)


func create_water_packet(pos: Vector2i, dir: Vector2i, temp_c: float = 25.0) -> BoardState.WaterPacket:
	var pkt := BoardState.WaterPacket.new(_next_packet_id, pos, PartRegistry.State.WATER, dir, PartRegistry.WATER_MASS_G, temp_c)
	_next_packet_id += 1
	return pkt


func step_tick() -> void:
	if is_finished():
		return

	current_tick += 1
	var occupied: Dictionary = {}
	for pkt in packets:
		pkt.prev_pos = pkt.pos
		occupied[pkt.pos] = pkt

	var processed_ids: Dictionary = {}
	_emit_queued_boiler_steam(processed_ids, occupied)
	_spawn_tank_packets(occupied)
	ThermalRules.process_inlet_reactions(self, processed_ids, occupied)

	_resolve_lockstep_move(processed_ids, false)
	_resolve_lockstep_move(processed_ids, true)

	tick_completed.emit(current_tick, power_score, packets)
	if not infinite_mode and current_tick >= max_ticks:
		simulation_finished.emit(power_score, power_score >= target_quota)


func _packet_bucket(pkt: BoardState.WaterPacket) -> int:
	if pkt.in_pipe:
		return 0
	return 2 if pkt.state == PartRegistry.State.STEAM else 1


func _resolve_lockstep_move(processed_ids: Dictionary, superheated_second_step: bool) -> void:
	var intended: Dictionary = {} # id -> Vector2i
	var exiting: Dictionary = {} # id -> bool
	var occ_by_bucket_pos: Dictionary = {} # Vector3i(x, y, bucket) -> WaterPacket
	var liquid_vol: Dictionary = {} # Vector2i -> int mL
	var gas_vol: Dictionary = {} # Vector2i -> int mL

	for pkt in packets:
		occ_by_bucket_pos[Vector3i(pkt.pos.x, pkt.pos.y, _packet_bucket(pkt))] = pkt
		if not pkt.in_pipe:
			if pkt.state == PartRegistry.State.STEAM:
				gas_vol[pkt.pos] = int(gas_vol.get(pkt.pos, 0)) + pkt.get_volume_ml()
			else:
				liquid_vol[pkt.pos] = int(liquid_vol.get(pkt.pos, 0)) + pkt.get_volume_ml()

	for pkt in packets:
		if pkt.stalled or processed_ids.has(pkt.id):
			intended[pkt.id] = pkt.pos
			continue
		if superheated_second_step and not (pkt.superheated and pkt.state == PartRegistry.State.STEAM):
			intended[pkt.id] = pkt.pos
			continue
		if not superheated_second_step and pkt.trapped_ticks > 0:
			pkt.trapped_ticks -= 1
			if pkt.trapped_ticks > 0:
				machine_triggered.emit(pkt.pos, "pressure_valve", "charge")
				intended[pkt.id] = pkt.pos
				continue
			pkt.power_mult = 3
			machine_triggered.emit(pkt.pos, "pressure_valve", "release")
		elif superheated_second_step and pkt.trapped_ticks > 0:
			intended[pkt.id] = pkt.pos
			continue

		if pkt.in_pipe and not board.pipe_layer.has(pkt.pos):
			pkt.in_pipe = false

		var move_dir := Vector2i.ZERO
		if pkt.in_pipe:
			move_dir = FlowSolver.compute_move_dir(pkt, board, flow_map, t_split_dirs, _t_split_rr)
		else:
			move_dir = FlowSolver.open_air_move_dir(pkt, board, liquid_vol, gas_vol, current_tick)
		var target := pkt.pos + move_dir
		if not board.is_in_bounds(target):
			exiting[pkt.id] = true
		else:
			intended[pkt.id] = target

	# 1. Head-on swap collision check (same bucket only)
	for pkt in packets:
		if exiting.has(pkt.id) or intended[pkt.id] == pkt.pos:
			continue
		var tgt: Vector2i = intended[pkt.id]
		var key := Vector3i(tgt.x, tgt.y, _packet_bucket(pkt))
		if occ_by_bucket_pos.has(key):
			var other: BoardState.WaterPacket = occ_by_bucket_pos[key]
			if not exiting.has(other.id) and intended[other.id] == pkt.pos:
				intended[pkt.id] = pkt.pos
				intended[other.id] = other.pos

	# 2. Competing merge collision check (same bucket only)
	var target_groups: Dictionary = {} # Vector3i -> Array[BoardState.WaterPacket]
	for pkt in packets:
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
		for c in group:
			intended[c.id] = c.pos

	# 3. Backpressure chain propagation (same bucket only)
	var changed := true
	while changed:
		changed = false
		var blocked_cells: Dictionary = {}
		for pkt in packets:
			if not exiting.has(pkt.id) and intended[pkt.id] == pkt.pos:
				blocked_cells[Vector3i(pkt.pos.x, pkt.pos.y, _packet_bucket(pkt))] = true
		for pkt in packets:
			if not exiting.has(pkt.id) and intended[pkt.id] != pkt.pos:
				var t: Vector2i = intended[pkt.id]
				if blocked_cells.has(Vector3i(t.x, t.y, _packet_bucket(pkt))):
					intended[pkt.id] = pkt.pos
					changed = true

	# 4. Commit non-overlapping moves
	var next_packets: Array[BoardState.WaterPacket] = []
	for pkt in packets:
		if exiting.has(pkt.id):
			continue
		var tgt: Vector2i = intended[pkt.id]
		if tgt != pkt.pos:
			if t_split_dirs.has(pkt.pos):
				_t_split_rr[pkt.pos] = int(_t_split_rr.get(pkt.pos, 0)) + 1
			pkt.last_dir = tgt - pkt.pos
			pkt.pos = tgt
			pkt.idle_ticks = 0
			if pkt.in_pipe and not board.pipe_layer.has(tgt):
				pkt.in_pipe = false
			var machine := board.get_machine(pkt.pos)
			if machine != null and machine.part_id == "pressure_valve" and pkt.in_pipe and board.pipe_layer.has(pkt.pos) and pkt.power_mult < 3:
				pkt.trapped_ticks = 3
				machine_triggered.emit(pkt.pos, "pressure_valve", "charge")
		elif not pkt.in_pipe:
			pkt.idle_ticks += 1
			var m_here := board.get_machine_at(pkt.pos)
			if pkt.state == PartRegistry.State.STEAM and pkt.pos.y <= board.unlocked_rect.position.y and pkt.idle_ticks >= 1:
				if m_here == null or (m_here.part_id != "condenser" and m_here.part_id != "turbine"):
					continue
			if pkt.state == PartRegistry.State.WATER and pkt.pos.y >= board.unlocked_rect.end.y - 1 and pkt.idle_ticks >= 2:
				if m_here == null or (m_here.part_id != "pump" and m_here.part_id != "boiler" and m_here.part_id != "overclock_boiler"):
					continue
		else:
			pkt.idle_ticks = 0
		next_packets.append(pkt)
	packets = next_packets


func _spawn_tank_packets(occupied: Dictionary) -> void:
	if current_tick == 1:
		_pending_tank_spawns.clear()
		var sorted_positions := board.machine_layer.keys()
		sorted_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.y < b.y or (a.y == b.y and a.x < b.x)
		)
		for pos in sorted_positions:
			var part: BoardState.PartInstance = board.machine_layer[pos]
			if part.part_id == "water_tank" and packets.size() < MAX_PACKETS:
				_spawn_water_at(pos, occupied)
	elif not _pending_tank_spawns.is_empty():
		for pos in _pending_tank_spawns:
			var part := board.get_machine(pos)
			if part != null and part.part_id == "water_tank" and packets.size() < MAX_PACKETS:
				_spawn_water_at(pos, occupied)
		_pending_tank_spawns.clear()


func _spawn_water_at(pos: Vector2i, occupied: Dictionary) -> void:
	if occupied.has(pos):
		return
	machine_triggered.emit(pos, "water_tank", "spawn")
	var has_pipe_out := flow_map.has(pos)
	var init_dir: Vector2i = flow_map[pos] if has_pipe_out else Vector2i(0, 1)
	var pkt := create_water_packet(pos, init_dir, 25.0)
	pkt.prev_pos = pos
	pkt.in_pipe = has_pipe_out
	packets.append(pkt)
	occupied[pos] = pkt


func _emit_queued_boiler_steam(processed_ids: Dictionary, occupied: Dictionary) -> void:
	if boiler_queues.is_empty():
		return
	var sorted_boilers := boiler_queues.keys()
	sorted_boilers.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	for b_pos in sorted_boilers:
		var queue: Array = boiler_queues[b_pos]
		if queue.is_empty():
			continue
		var machine := board.get_machine(b_pos)
		if machine == null or (machine.part_id != "boiler" and machine.part_id != "overclock_boiler"):
			queue.clear()
			continue
		if packets.size() >= MAX_PACKETS:
			continue
		var outlet: Vector2i = b_pos
		if not board.is_in_bounds(outlet) or occupied.has(outlet):
			continue
		var item: Dictionary = queue.pop_front()
		var pkt := BoardState.WaterPacket.new(
			_next_packet_id,
			outlet,
			PartRegistry.State.STEAM,
			Vector2i(0, -1),
			int(item.get("mass_g", PartRegistry.STEAM_MASS_G)),
			float(item.get("temp_c", 180.0))
		)
		pkt.prev_pos = b_pos
		pkt.superheated = bool(item.get("superheated", false))
		pkt.in_pipe = bool(item.get("in_pipe", false))
		_next_packet_id += 1
		packets.append(pkt)
		occupied[outlet] = pkt
		processed_ids[pkt.id] = true
		machine_triggered.emit(b_pos, machine.part_id, "boil")


static func benchmark_board_json(json_str: String, ticks: int = 25) -> int:
	if json_str.is_empty():
		return 0
	var bench_sim := ThermoSim.new()
	if not bench_sim.board.from_json(json_str):
		return 0
	bench_sim.board.unlocked_rect = Rect2i(0, 0, PartRegistry.GRID_WIDTH, PartRegistry.GRID_HEIGHT)
	var vres := PipeValidator.validate(bench_sim.board)
	if not vres.ok:
		return 0
	bench_sim.flow_map = vres.flow_map
	bench_sim.max_ticks = ticks
	bench_sim.infinite_mode = false
	bench_sim.reset()
	for _i in range(ticks):
		bench_sim.step_tick()
	return bench_sim.power_score
