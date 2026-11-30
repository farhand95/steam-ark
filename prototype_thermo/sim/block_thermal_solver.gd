class_name BlockThermalSolver
extends RefCounted

## Headless ONI-style thermodynamic solver with Joule energy conservation,
## material thermal mass (m * c), conductive heat loss, and latent-heat vaporization.

const AMBIENT_TEMP_C: float = 25.0
const FIRE_PIT_POWER_J: float = 1500000.0 # 1500 kJ/tick
const FIRE_PIT_MAX_TEMP_C: float = 300.0
const HEAT_EXCHANGE_SCALE: float = 2500.0
const MAX_COMMON_WATER_VOL: float = 1000000.0
const MIN_COMMON_WATER_VOL: float = 0.5
const MIN_STEAM_SPAWN_G: float = 100.0
const VALVE_PRESSURE_THRESHOLD_KPA: float = 100.0
const CROSS_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func reset(sim: ThermoSim) -> void:
	sim.tile_temps.clear()
	sim.common_water.clear()
	for pos in sim.board.machine_layer.keys():
		var part: BoardState.PartInstance = sim.board.machine_layer[pos]
		if part.part_id == "metal_block":
			sim.tile_temps[pos] = AMBIENT_TEMP_C


static func step(sim: ThermoSim) -> void:
	_sync_metal_block_temps(sim)
	_apply_fire_pits(sim)
	_conduct_metal_blocks(sim)
	_convert_packets_above_blocks(sim)
	_step_common_water_flow(sim)
	_transfer_block_heat_to_water(sim)
	_flush_vaporized_steam(sim)
	merge_compatible_packets(sim)
	_step_pressure_valves(sim)


static func get_block_capacity_j(part_id: String) -> float:
	var props: Dictionary = PartRegistry.MATERIAL_PROPS.get(part_id, {})
	if props.is_empty():
		return 0.0
	return float(props["tile_mass_g"]) * float(props["shc"])


static func get_material_conductivity(mat_id: String) -> float:
	var props: Dictionary = PartRegistry.MATERIAL_PROPS.get(mat_id, {})
	return float(props.get("conductivity", 0.0))


static func _sync_metal_block_temps(sim: ThermoSim) -> void:
	for pos in sim.board.machine_layer.keys():
		var part: BoardState.PartInstance = sim.board.machine_layer[pos]
		if part.part_id == "metal_block" and not sim.tile_temps.has(pos):
			sim.tile_temps[pos] = AMBIENT_TEMP_C
	for pos in sim.tile_temps.keys():
		var part := sim.board.get_machine_at(pos)
		if part == null or part.part_id != "metal_block":
			sim.tile_temps.erase(pos)


static func _apply_fire_pits(sim: ThermoSim) -> void:
	var c_metal := get_block_capacity_j("metal_block")
	for pos: Vector2i in _sorted_machine_positions(sim.board):
		var part: BoardState.PartInstance = sim.board.machine_layer[pos]
		if part.part_id != "fire_pit":
			continue
		var target: Vector2i = pos + Vector2i(0, -1)
		if not sim.board.is_in_bounds(target):
			continue
		var above_part := sim.board.get_machine_at(target)
		if above_part != null:
			if above_part.part_id == "insulator_block":
				continue
			if above_part.part_id == "metal_block":
				var t_cur: float = float(sim.tile_temps.get(target, AMBIENT_TEMP_C))
				var max_q := c_metal * maxf(0.0, FIRE_PIT_MAX_TEMP_C - t_cur)
				var q_in := minf(FIRE_PIT_POWER_J, max_q)
				sim.tile_temps[target] = t_cur + q_in / c_metal
				sim.total_heat_added_kj += q_in / 1000.0
				sim.machine_triggered.emit(pos, "fire_pit", "heat")
				continue
		if sim.common_water.has(target):
			var q_cw := _apply_joules_to_common_water(sim.common_water, target, FIRE_PIT_POWER_J)
			sim.total_heat_added_kj += q_cw / 1000.0
			sim.machine_triggered.emit(pos, "fire_pit", "heat")
		for pkt in sim.packets:
			if pkt.pos == target and not pkt.in_pipe and not pkt.stalled:
				var q_p := _apply_joules_to_packet(pkt, FIRE_PIT_POWER_J)
				sim.total_heat_added_kj += q_p / 1000.0
				sim.machine_triggered.emit(pos, "fire_pit", "heat")


static func _conduct_metal_blocks(sim: ThermoSim) -> void:
	if sim.tile_temps.is_empty():
		return
	var c_metal := get_block_capacity_j("metal_block")
	if c_metal <= 0.0:
		return
	var next_temps := sim.tile_temps.duplicate()
	var positions := sim.tile_temps.keys()
	positions.sort_custom(_sort_vec2i)

	for pos: Vector2i in positions:
		var t_here: float = float(sim.tile_temps[pos])
		var cooler: Array[Vector2i] = []
		for dir in CROSS_DIRS:
			var npos: Vector2i = pos + dir
			if sim.tile_temps.has(npos) and float(sim.tile_temps[npos]) < t_here:
				cooler.append(npos)
		if cooler.is_empty():
			continue
		var n_count := float(cooler.size())
		for npos in cooler:
			var t_nb: float = float(sim.tile_temps[npos])
			var q_flux := 0.5 * c_metal * (t_here - t_nb) / n_count
			var dt := q_flux / c_metal
			next_temps[pos] = float(next_temps[pos]) - dt
			next_temps[npos] = float(next_temps[npos]) + dt
	sim.tile_temps = next_temps


static func _convert_packets_above_blocks(sim: ThermoSim) -> void:
	var remaining: Array[BoardState.WaterPacket] = []
	for pkt in sim.packets:
		if not pkt.in_pipe and pkt.state == PartRegistry.State.WATER:
			_add_common_water(sim.common_water, pkt.pos, float(pkt.mass_g), pkt.temp_c)
			continue
		remaining.append(pkt)
	sim.packets = remaining


static func _step_common_water_flow(sim: ThermoSim) -> void:
	if sim.common_water.is_empty():
		return

	var cells := sim.common_water.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y > b.y or (a.y == b.y and a.x < b.x)
	)
	for pos: Vector2i in cells:
		if not sim.common_water.has(pos):
			continue
		var cw: Dictionary = sim.common_water[pos]
		var vol: float = float(cw["volume"])
		if vol < MIN_COMMON_WATER_VOL:
			if float(cw.get("steam_buf_g", 0.0)) < MIN_COMMON_WATER_VOL:
				sim.common_water.erase(pos)
			continue
		var below: Vector2i = pos + Vector2i(0, 1)
		if not sim.board.is_in_bounds(below):
			sim.common_water.erase(pos)
			continue
		if not _is_solid_at(sim.board, below):
			var b_vol := float(sim.common_water[below]["volume"]) if sim.common_water.has(below) else 0.0
			var space := MAX_COMMON_WATER_VOL - b_vol
			if space > MIN_COMMON_WATER_VOL:
				var fall := minf(vol, space)
				_add_common_water(sim.common_water, below, fall, float(cw["temp_c"]))
				vol -= fall
				cw["volume"] = vol
				if vol < MIN_COMMON_WATER_VOL and float(cw.get("steam_buf_g", 0.0)) < MIN_COMMON_WATER_VOL:
					sim.common_water.erase(pos)

	var next_water: Dictionary = {}
	for pos in sim.common_water.keys():
		next_water[pos] = (sim.common_water[pos] as Dictionary).duplicate()

	var side_cells := sim.common_water.keys()
	side_cells.sort_custom(_sort_vec2i)
	for pos: Vector2i in side_cells:
		var cw: Dictionary = sim.common_water[pos]
		var vol: float = float(cw["volume"])
		var temp_c: float = float(cw["temp_c"])
		if vol < MIN_COMMON_WATER_VOL:
			continue
		var below: Vector2i = pos + Vector2i(0, 1)
		var resting := not sim.board.is_in_bounds(below) or _is_solid_at(sim.board, below) or (sim.common_water.has(below) and float(sim.common_water[below]["volume"]) >= MAX_COMMON_WATER_VOL - 1.0)
		if not resting:
			continue
		var drip := vol * 0.25
		if drip < MIN_COMMON_WATER_VOL:
			continue
		for dx in [-1, 1]:
			var spos: Vector2i = pos + Vector2i(dx, 0)
			if _is_solid_at(sim.board, spos):
				continue
			if not sim.board.is_in_bounds(spos):
				next_water[pos]["volume"] = maxf(0.0, float(next_water[pos]["volume"]) - drip)
				continue
			var s_vol := float(sim.common_water[spos]["volume"]) if sim.common_water.has(spos) else 0.0
			if vol - s_vol >= 1.0 and s_vol < MAX_COMMON_WATER_VOL:
				var eq_cap := (vol - s_vol) * 0.45
				var move_amt := minf(minf(drip, eq_cap), MAX_COMMON_WATER_VOL - s_vol)
				if move_amt >= MIN_COMMON_WATER_VOL:
					next_water[pos]["volume"] = maxf(0.0, float(next_water[pos]["volume"]) - move_amt)
					_add_common_water(next_water, spos, move_amt, temp_c)

	for pos in next_water.keys():
		if float(next_water[pos]["volume"]) < MIN_COMMON_WATER_VOL and float(next_water[pos].get("steam_buf_g", 0.0)) < MIN_COMMON_WATER_VOL:
			next_water.erase(pos)
	sim.common_water = next_water


static func _transfer_block_heat_to_water(sim: ThermoSim) -> void:
	var c_metal := get_block_capacity_j("metal_block")
	var k_eff := sqrt(get_material_conductivity("metal_block") * get_material_conductivity("water"))
	for pos: Vector2i in sim.tile_temps.keys():
		var t_block: float = float(sim.tile_temps[pos])
		for dir in CROSS_DIRS:
			var npos: Vector2i = pos + dir
			if not sim.board.is_in_bounds(npos):
				continue
			var n_part := sim.board.get_machine_at(npos)
			if n_part != null and n_part.part_id == "insulator_block":
				continue
			if sim.common_water.has(npos):
				var cw: Dictionary = sim.common_water[npos]
				var t_w: float = float(cw["temp_c"])
				if t_block > t_w + 0.1:
					var c_cw := float(cw["volume"]) * PartRegistry.SHC_WATER
					var q_cond := k_eff * HEAT_EXCHANGE_SCALE * (t_block - t_w)
					var q_eq := c_metal * (t_block - t_w) if t_w >= ThermalRules.BOIL_TEMP_C - 0.01 else (c_metal * c_cw / maxf(1.0, c_metal + c_cw)) * (t_block - t_w)
					var q_used := _apply_joules_to_common_water(sim.common_water, npos, minf(q_cond, q_eq))
					t_block -= q_used / c_metal
			for pkt in sim.packets:
				if pkt.pos == npos and not pkt.in_pipe and not pkt.stalled and t_block > pkt.temp_c + 0.1:
					var c_pkt := EnergySolver.get_thermal_capacity_j_per_c(pkt)
					var q_cond_p := k_eff * HEAT_EXCHANGE_SCALE * (t_block - pkt.temp_c)
					var q_eq_p := (c_metal * c_pkt / maxf(1.0, c_metal + c_pkt)) * (t_block - pkt.temp_c)
					var q_used_p := _apply_joules_to_packet(pkt, minf(q_cond_p, q_eq_p))
					t_block -= q_used_p / c_metal
		sim.tile_temps[pos] = t_block


static func _apply_joules_to_common_water(map: Dictionary, pos: Vector2i, q_joules: float) -> float:
	if q_joules <= 0.0 or not map.has(pos):
		return 0.0
	var cw: Dictionary = map[pos]
	var vol_g: float = float(cw["volume"])
	if vol_g <= 0.0:
		return 0.0
	var temp_c: float = float(cw["temp_c"])
	var c_water := vol_g * PartRegistry.SHC_WATER
	var q_sensible := minf(q_joules, c_water * maxf(0.0, ThermalRules.BOIL_TEMP_C - temp_c))
	temp_c += q_sensible / c_water
	cw["temp_c"] = temp_c

	var q_rem := q_joules - q_sensible
	var q_latent := 0.0
	if q_rem > 0.0 and temp_c >= ThermalRules.BOIL_TEMP_C - 0.001:
		var vap_g := minf(vol_g, q_rem / PartRegistry.LATENT_HEAT_VAPOR_J_PER_G)
		q_latent = vap_g * PartRegistry.LATENT_HEAT_VAPOR_J_PER_G
		cw["volume"] = maxf(0.0, vol_g - vap_g)
		cw["steam_buf_g"] = float(cw.get("steam_buf_g", 0.0)) + vap_g
	return q_sensible + q_latent


static func _apply_joules_to_packet(pkt: BoardState.WaterPacket, q_joules: float) -> float:
	if q_joules <= 0.0:
		return 0.0
	var c_pkt := EnergySolver.get_thermal_capacity_j_per_c(pkt)
	if c_pkt <= 0.0:
		return 0.0
	var q_sensible := q_joules
	if pkt.state != PartRegistry.State.STEAM:
		q_sensible = minf(q_joules, c_pkt * maxf(0.0, ThermalRules.BOIL_TEMP_C - pkt.temp_c))
	pkt.temp_c += q_sensible / c_pkt
	var q_rem := q_joules - q_sensible
	if q_rem > 0.0 and pkt.state != PartRegistry.State.STEAM and pkt.temp_c >= ThermalRules.BOIL_TEMP_C - 0.001:
		var needed_j := float(pkt.mass_g) * PartRegistry.LATENT_HEAT_VAPOR_J_PER_G
		if q_rem >= needed_j * 0.25:
			pkt.state = PartRegistry.State.STEAM
			pkt.mass_g = mini(pkt.mass_g, PartRegistry.STEAM_MASS_G)
			pkt.last_dir = Vector2i(0, -1)
			return q_sensible + minf(q_rem, needed_j)
	return q_sensible


static func _flush_vaporized_steam(sim: ThermoSim) -> void:
	var cells := sim.common_water.keys()
	cells.sort_custom(_sort_vec2i)
	for pos: Vector2i in cells:
		if sim.packets.size() >= ThermoSim.MAX_PACKETS:
			break
		var cw: Dictionary = sim.common_water[pos]
		var buf_g: float = float(cw.get("steam_buf_g", 0.0))
		var vol_g: float = float(cw["volume"])
		if buf_g >= MIN_STEAM_SPAWN_G or (vol_g < MIN_COMMON_WATER_VOL and buf_g >= MIN_COMMON_WATER_VOL):
			var spawn_mass := int(round(minf(buf_g, float(PartRegistry.STEAM_MASS_G))))
			if spawn_mass > 0:
				var pkt := BoardState.WaterPacket.new(
					sim.alloc_packet_id(),
					pos,
					PartRegistry.State.STEAM,
					Vector2i(0, -1),
					spawn_mass,
					maxf(ThermalRules.BOIL_TEMP_C, float(cw["temp_c"]))
				)
				pkt.prev_pos = pos
				sim.packets.append(pkt)
				cw["steam_buf_g"] = maxf(0.0, buf_g - float(spawn_mass))
		if float(cw["volume"]) < MIN_COMMON_WATER_VOL and float(cw.get("steam_buf_g", 0.0)) < MIN_COMMON_WATER_VOL:
			sim.common_water.erase(pos)


static func merge_compatible_packets(sim: ThermoSim) -> void:
	var by_key: Dictionary = {} # Vector3i(x, y, state*2 + in_pipe) -> Array[BoardState.WaterPacket]
	var next_packets: Array[BoardState.WaterPacket] = []

	for pkt in sim.packets:
		var bucket := int(pkt.state) * 2 + (1 if pkt.in_pipe else 0)
		var key := Vector3i(pkt.pos.x, pkt.pos.y, bucket)
		if not by_key.has(key):
			by_key[key] = [pkt]
			next_packets.append(pkt)
			continue
		var merged := false
		for target: BoardState.WaterPacket in by_key[key]:
			if target.get_volume_ml() + pkt.get_volume_ml() <= PartRegistry.TILE_VOLUME_CAP_ML:
				var total_mass := target.mass_g + pkt.mass_g
				if total_mass > 0:
					target.temp_c = (float(target.mass_g) * target.temp_c + float(pkt.mass_g) * pkt.temp_c) / float(total_mass)
				target.mass_g = total_mass
				target.superheated = target.superheated or pkt.superheated
				target.power_mult = maxi(target.power_mult, pkt.power_mult)
				merged = true
				break
		if not merged:
			(by_key[key] as Array).append(pkt)
			next_packets.append(pkt)
	sim.packets = next_packets


static func get_packet_pressure_kpa(pkt: BoardState.WaterPacket) -> float:
	if pkt.state == PartRegistry.State.STEAM:
		var temp_k := maxf(1.0, pkt.temp_c + 273.15)
		return 100.0 * (float(pkt.mass_g) / float(PartRegistry.STEAM_MASS_G)) * (temp_k / 373.15)
	return 100.0 * (float(pkt.get_volume_ml()) / float(PartRegistry.TILE_VOLUME_CAP_ML))


static func _step_pressure_valves(sim: ThermoSim) -> void:
	for pos: Vector2i in _sorted_machine_positions(sim.board):
		var part: BoardState.PartInstance = sim.board.machine_layer[pos]
		if part.part_id != "pressure_valve":
			continue
		var below: Vector2i = pos + Vector2i(0, 1)
		var above: Vector2i = pos + Vector2i(0, -1)
		if not sim.board.is_in_bounds(above) or _is_solid_at(sim.board, above):
			continue
		var waiting_pkt: BoardState.WaterPacket = null
		var above_vol := 0
		for pkt in sim.packets:
			if not pkt.in_pipe and pkt.pos == below:
				waiting_pkt = pkt
			elif not pkt.in_pipe and pkt.pos == above:
				above_vol += pkt.get_volume_ml()
		if waiting_pkt == null:
			continue
		if get_packet_pressure_kpa(waiting_pkt) > VALVE_PRESSURE_THRESHOLD_KPA:
			if above_vol + waiting_pkt.get_volume_ml() <= PartRegistry.TILE_VOLUME_CAP_ML:
				waiting_pkt.pos = above
				waiting_pkt.last_dir = Vector2i(0, -1)
				waiting_pkt.power_mult = 3
				sim.machine_triggered.emit(pos, "pressure_valve", "release")
		else:
			sim.machine_triggered.emit(pos, "pressure_valve", "charge")


static func _add_common_water(map: Dictionary, pos: Vector2i, add_vol: float, add_temp: float) -> void:
	if add_vol <= 0.0:
		return
	if map.has(pos):
		var cw: Dictionary = map[pos]
		var old_vol: float = float(cw["volume"])
		var old_temp: float = float(cw["temp_c"])
		var total := old_vol + add_vol
		cw["temp_c"] = (old_vol * old_temp + add_vol * add_temp) / total if total > 0.0 else add_temp
		cw["volume"] = minf(MAX_COMMON_WATER_VOL, total)
	else:
		map[pos] = {"volume": minf(MAX_COMMON_WATER_VOL, add_vol), "temp_c": add_temp, "steam_buf_g": 0.0}


static func _is_solid_at(board: BoardState, pos: Vector2i) -> bool:
	var m := board.get_machine_at(pos)
	return m != null and PartRegistry.is_solid_machine(m.part_id)


static func _sorted_machine_positions(board: BoardState) -> Array[Vector2i]:
	var keys: Array[Vector2i] = []
	for k in board.machine_layer.keys(): keys.append(k as Vector2i)
	keys.sort_custom(_sort_vec2i)
	return keys
static func _sort_vec2i(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)
