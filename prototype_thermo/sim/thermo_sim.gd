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
var tank_reserves: Dictionary = {} # Vector2i -> float cm³
var tile_temps: Dictionary = {} # Vector2i -> float
var common_water: Dictionary = {} # Vector2i -> Dictionary {volume, temp_c}
var intermediate_pumps: Dictionary = {} # Vector2i -> PartInstance
var max_layers: int = 2
var active_layer_idx: int = 0
var viewing_intermediate: bool = false
var _layer_states: Array[LayerState] = []
var intermediate_transit: Array[Dictionary] = []
var _next_packet_id: int = 1
var _pending_tank_spawns: Array[Vector2i] = []
var _t_merge_rr: Dictionary = {} # Vector2i -> int
var _t_split_rr: Dictionary = {} # Vector2i -> int


func configure_from_run(run_state: BoardState.RunState) -> void:
	max_ticks = run_state.get_max_ticks()
	target_quota = run_state.get_current_quota()
	steam_bonus = 5 * run_state.get_upgrade_count("copper_coils")
	water_bonus = 4 * run_state.get_upgrade_count("hydro_fins")
	LayerPumpSolver.ensure_layers(self, mini(3, run_state.stage_id + 1))


func set_active_layer(idx: int) -> void:
	LayerPumpSolver.ensure_layers(self, max_layers)
	LayerPumpSolver.save_active_layer(self)
	LayerPumpSolver.load_layer(self, idx)


func set_max_layers(count: int) -> void:
	LayerPumpSolver.ensure_layers(self, count)


func get_layer_state(idx: int) -> LayerState:
	LayerPumpSolver.ensure_layers(self, max_layers)
	if idx == active_layer_idx:
		LayerPumpSolver.save_active_layer(self)
	return _layer_states[clampi(idx, 0, max_layers - 1)]


func reset() -> void:
	packets.clear()
	_pending_tank_spawns.clear()
	boiler_queues.clear()
	condenser_buffers.clear()
	_t_merge_rr.clear()
	_t_split_rr.clear()
	BlockThermalSolver.reset(self)
	intermediate_transit.clear()
	LayerPumpSolver.ensure_layers(self, max_layers)
	var saved_idx := active_layer_idx
	LayerPumpSolver.save_active_layer(self)
	for i in range(max_layers):
		LayerPumpSolver.load_layer(self, i)
		packets.clear()
		boiler_queues.clear()
		condenser_buffers.clear()
		tank_reserves.clear()
		BlockThermalSolver.reset(self)
		var vres := PipeValidator.validate(board)
		flow_map = vres.flow_map if vres.ok else {}
		t_split_dirs = vres.t_split_dirs if vres.ok else {}
		LayerPumpSolver.save_active_layer(self)
	LayerPumpSolver.load_layer(self, saved_idx)
	current_tick = 0
	power_score = 0
	total_heat_added_kj = 0.0
	total_heat_removed_kj = 0.0
	turbine_work_kj = 0.0
	_next_packet_id = 1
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


func alloc_packet_id() -> int:
	var id := _next_packet_id
	_next_packet_id += 1
	return id


func create_water_packet(pos: Vector2i, dir: Vector2i, temp_c: float = 25.0) -> BoardState.WaterPacket:
	var pkt := BoardState.WaterPacket.new(_next_packet_id, pos, PartRegistry.State.WATER, dir, PartRegistry.WATER_MASS_G, temp_c)
	_next_packet_id += 1
	return pkt


func step_tick() -> void:
	if is_finished():
		return

	current_tick += 1
	LayerPumpSolver.ensure_layers(self, max_layers)
	var saved_idx := active_layer_idx
	LayerPumpSolver.save_active_layer(self)
	for i in range(max_layers):
		LayerPumpSolver.load_layer(self, i)
		var occupied: Dictionary = {}
		for pkt in packets:
			pkt.prev_pos = pkt.pos
			occupied[pkt.pos] = pkt
		var processed_ids: Dictionary = {}
		_emit_queued_boiler_steam(processed_ids, occupied)
		_spawn_tank_packets(occupied)
		ThermalRules.process_inlet_reactions(self, processed_ids, occupied)
		FlowSolver.resolve_lockstep_move(self, processed_ids, false)
		FlowSolver.resolve_lockstep_move(self, processed_ids, true)
		BlockThermalSolver.step(self)
		LayerPumpSolver.save_active_layer(self)
	LayerPumpSolver.load_layer(self, saved_idx)
	LayerPumpSolver.step_intermediate_pumps(self)

	tick_completed.emit(current_tick, power_score, packets)
	if not infinite_mode and current_tick >= max_ticks:
		simulation_finished.emit(power_score, power_score >= target_quota)


func _spawn_tank_packets(occupied: Dictionary) -> void:
	var sorted_positions := board.machine_layer.keys()
	sorted_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	for pos: Vector2i in sorted_positions:
		var part: BoardState.PartInstance = board.machine_layer[pos]
		if part.part_id != "water_tank" or packets.size() >= MAX_PACKETS:
			continue
		if not tank_reserves.has(pos):
			tank_reserves[pos] = 1000000.0
		var rem := float(tank_reserves[pos])
		if rem > 0.0 and not occupied.has(pos):
			var has_pipe_out := flow_map.has(pos)
			var flow := minf(rem, 1000.0 if has_pipe_out else 2000.0)
			tank_reserves[pos] = rem - flow
			_spawn_water_at(pos, occupied, int(round(flow)))
	_pending_tank_spawns.clear()


func _spawn_water_at(pos: Vector2i, occupied: Dictionary, mass_g: int = PartRegistry.WATER_MASS_G) -> void:
	if occupied.has(pos):
		return
	machine_triggered.emit(pos, "water_tank", "spawn")
	var has_pipe_out := flow_map.has(pos)
	var init_dir: Vector2i = flow_map[pos] if has_pipe_out else Vector2i(0, 1)
	var pkt := create_water_packet(pos, init_dir, 25.0)
	pkt.mass_g = mass_g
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
