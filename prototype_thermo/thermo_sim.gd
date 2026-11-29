class_name ThermoSim
extends RefCounted

## Pure headless water/steam thermodynamics simulation engine.
## Supports finite roguelike rounds and infinite/live-edit endless mode.

signal tick_completed(tick: int, power: int, packets: Array)
signal turbine_scored(grid_pos: Vector2i, points: int)
signal simulation_reset
signal simulation_finished(final_power: int, quota_met: bool)

const MAX_PACKETS: int = 24
const STEAM_TURBINE_POWER: int = 10
const WATER_TURBINE_POWER: int = 2

var board: ThermoData.BoardState = ThermoData.BoardState.new()
var packets: Array[ThermoData.WaterPacket] = []
var current_tick: int = 0
var max_ticks: int = ThermoData.BASE_MAX_TICKS
var power_score: int = 0
var target_quota: int = 20
var steam_bonus: int = 0
var water_bonus: int = 0
var infinite_mode: bool = false

var _next_packet_id: int = 1
var _pending_tank_spawns: Array[Vector2i] = []


func configure_from_run(run_state: ThermoData.RunState) -> void:
	max_ticks = run_state.get_max_ticks()
	target_quota = run_state.get_current_quota()
	steam_bonus = 5 * run_state.get_upgrade_count("copper_coils")
	water_bonus = 4 * run_state.get_upgrade_count("hydro_fins")


func reset() -> void:
	packets.clear()
	_pending_tank_spawns.clear()
	current_tick = 0
	power_score = 0
	_next_packet_id = 1
	simulation_reset.emit()


func is_finished() -> bool:
	if infinite_mode:
		return false
	return current_tick >= max_ticks


func queue_tank_spawn(pos: Vector2i) -> void:
	if not _pending_tank_spawns.has(pos):
		_pending_tank_spawns.append(pos)


func trigger_all_tanks() -> void:
	var sorted_positions := board.parts.keys()
	sorted_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	for pos in sorted_positions:
		var part: ThermoData.PartInstance = board.parts[pos]
		if part.part_id == "water_tank":
			queue_tank_spawn(pos)


func notify_part_placed(pos: Vector2i, part_id: String) -> void:
	if part_id == "overclock_boiler":
		var kept: Array[ThermoData.WaterPacket] = []
		for pkt in packets:
			if pkt.pos != pos:
				kept.append(pkt)
		packets = kept
	elif part_id == "water_tank" and current_tick >= 1:
		queue_tank_spawn(pos)


func step_tick() -> void:
	if is_finished():
		return

	current_tick += 1

	# 1. Spawn water packets on Tick 1 or from live-placed / pulsed tanks
	if current_tick == 1:
		_pending_tank_spawns.clear()
		var sorted_positions := board.parts.keys()
		sorted_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.y < b.y or (a.y == b.y and a.x < b.x)
		)
		for pos in sorted_positions:
			var part: ThermoData.PartInstance = board.parts[pos]
			if part.part_id == "water_tank" and packets.size() < MAX_PACKETS:
				_spawn_water_at(pos)
	elif not _pending_tank_spawns.is_empty():
		for pos in _pending_tank_spawns:
			var part := board.get_part(pos)
			if part != null and part.part_id == "water_tank" and packets.size() < MAX_PACKETS:
				_spawn_water_at(pos)
		_pending_tank_spawns.clear()

	# 2. Apply overclock_boiler heating to any packet resting directly above it
	_apply_overclock_heating()

	# 3. Move each packet deterministically (supports 2 micro-steps for superheated steam)
	var surviving_packets: Array[ThermoData.WaterPacket] = []
	var spawned_clones: Array[ThermoData.WaterPacket] = []

	for pkt in packets:
		if pkt.trapped_ticks > 0:
			pkt.trapped_ticks -= 1
			if pkt.trapped_ticks > 0:
				surviving_packets.append(pkt)
				continue
			pkt.power_mult = 3

		var steps := 2 if (pkt.superheated and pkt.state == ThermoData.State.STEAM) else 1
		var alive := true

		for _step_idx in range(steps):
			var cur_part := board.get_part(pkt.pos)
			if cur_part != null and cur_part.part_id == "splitter":
				var total_active := surviving_packets.size() + spawned_clones.size() + 1
				var split_dirs := _get_split_dirs(pkt.last_dir)
				if total_active < MAX_PACKETS:
					var clone := ThermoData.WaterPacket.new(
						_next_packet_id,
						pkt.pos,
						pkt.state,
						split_dirs[1]
					)
					_next_packet_id += 1
					clone.power_mult = pkt.power_mult
					clone.superheated = pkt.superheated
					if _advance_packet_one_step(clone, split_dirs[1]):
						spawned_clones.append(clone)

				if not _advance_packet_one_step(pkt, split_dirs[0]):
					alive = false
					break
			else:
				var move_dir := _compute_move_dir(pkt)
				if not _advance_packet_one_step(pkt, move_dir):
					alive = false
					break

			if pkt.trapped_ticks > 0:
				break

		if alive:
			surviving_packets.append(pkt)

	for clone in spawned_clones:
		if surviving_packets.size() < MAX_PACKETS:
			surviving_packets.append(clone)

	packets = surviving_packets
	_apply_overclock_heating()
	tick_completed.emit(current_tick, power_score, packets)

	if not infinite_mode and current_tick >= max_ticks:
		simulation_finished.emit(power_score, power_score >= target_quota)


func _spawn_water_at(pos: Vector2i) -> void:
	packets.append(ThermoData.WaterPacket.new(
		_next_packet_id,
		pos,
		ThermoData.State.WATER,
		Vector2i(0, 1)
	))
	_next_packet_id += 1


func _advance_packet_one_step(pkt: ThermoData.WaterPacket, move_dir: Vector2i) -> bool:
	var next_pos := pkt.pos + move_dir
	if not board.is_in_bounds(next_pos):
		return false

	var dest_part := board.get_part(next_pos)
	if dest_part != null and dest_part.part_id == "overclock_boiler":
		return true

	pkt.pos = next_pos
	pkt.last_dir = move_dir
	_apply_tile_effect(pkt)
	return true


func _get_split_dirs(last_dir: Vector2i) -> Array[Vector2i]:
	if last_dir == Vector2i(1, 0) or last_dir == Vector2i(-1, 0):
		return [Vector2i(0, -1), Vector2i(0, 1)]
	return [Vector2i(-1, 0), Vector2i(1, 0)]


func _compute_move_dir(pkt: ThermoData.WaterPacket) -> Vector2i:
	var part := board.get_part(pkt.pos)
	if part != null:
		match part.part_id:
			"angled_pipe":
				return _deflect_angled(pkt.last_dir, part.rotation)
			"pipe":
				if pkt.last_dir != Vector2i.ZERO:
					return pkt.last_dir

	match pkt.state:
		ThermoData.State.STEAM:
			return Vector2i(0, -1)
		ThermoData.State.WATER, ThermoData.State.ICE:
			return Vector2i(0, 1)

	return Vector2i(0, 1)


func _deflect_angled(dir: Vector2i, rot: int) -> Vector2i:
	if posmod(rot, 2) == 0:
		return Vector2i(dir.y, dir.x)
	return Vector2i(-dir.y, -dir.x)


func _apply_tile_effect(pkt: ThermoData.WaterPacket) -> void:
	var part := board.get_part(pkt.pos)
	if part == null:
		return

	match part.part_id:
		"boiler":
			if pkt.state == ThermoData.State.ICE:
				pkt.state = ThermoData.State.WATER
			elif pkt.state == ThermoData.State.WATER:
				pkt.state = ThermoData.State.STEAM
		"condenser":
			if pkt.state == ThermoData.State.STEAM:
				pkt.state = ThermoData.State.WATER
				pkt.superheated = false
		"pressure_valve":
			if pkt.power_mult < 3:
				pkt.trapped_ticks = 3
		"turbine":
			var base_pts := 0
			if pkt.state == ThermoData.State.STEAM:
				base_pts = STEAM_TURBINE_POWER + steam_bonus
			elif pkt.state == ThermoData.State.WATER:
				base_pts = WATER_TURBINE_POWER + water_bonus

			if base_pts > 0:
				var heat_mult := 2 if (pkt.superheated and pkt.state == ThermoData.State.STEAM) else 1
				var total_pts := base_pts * heat_mult * pkt.power_mult
				power_score += total_pts
				pkt.power_mult = 1
				turbine_scored.emit(pkt.pos, total_pts)


func _apply_overclock_heating() -> void:
	for pkt in packets:
		var below_part := board.get_part(pkt.pos + Vector2i(0, 1))
		if below_part != null and below_part.part_id == "overclock_boiler":
			if pkt.state == ThermoData.State.ICE:
				pkt.state = ThermoData.State.WATER
			elif pkt.state == ThermoData.State.WATER:
				pkt.state = ThermoData.State.STEAM
				pkt.superheated = true
			elif pkt.state == ThermoData.State.STEAM:
				pkt.superheated = true


static func benchmark_board_json(json_str: String, ticks: int = 20) -> int:
	if json_str.is_empty():
		return 0
	var bench_sim := ThermoSim.new()
	if not bench_sim.board.from_json(json_str):
		return 0
	bench_sim.board.unlocked_rect = Rect2i(0, 0, ThermoData.GRID_WIDTH, ThermoData.GRID_HEIGHT)
	bench_sim.max_ticks = ticks
	bench_sim.infinite_mode = false
	bench_sim.reset()
	for _i in range(ticks):
		bench_sim.step_tick()
	return bench_sim.power_score
