class_name LayerPumpSolver
extends RefCounted

## Manages multi-layer board states, intermediate transit buffers,
## and layer_pump_fwd / layer_pump_bwd 1 L/tick cross-layer siphoning.

const FLOW_RATE_CM3: float = 1000.0


static func ensure_layers(sim: ThermoSim, count: int) -> void:
	sim.max_layers = clampi(count, 1, 3)
	while sim._layer_states.size() < sim.max_layers:
		var st := LayerState.new()
		st.board.unlocked_rect = sim.board.unlocked_rect
		sim._layer_states.append(st)
	sim.active_layer_idx = clampi(sim.active_layer_idx, 0, sim.max_layers - 1)


static func save_active_layer(sim: ThermoSim) -> void:
	if sim._layer_states.is_empty():
		return
	var st: LayerState = sim._layer_states[sim.active_layer_idx]
	st.board = sim.board
	st.packets = sim.packets
	st.common_water = sim.common_water
	st.tile_temps = sim.tile_temps
	st.tank_reserves = sim.tank_reserves
	st.intermediate_pumps = sim.intermediate_pumps
	st.boiler_queues = sim.boiler_queues
	st.condenser_buffers = sim.condenser_buffers
	st.flow_map = sim.flow_map
	st.t_split_dirs = sim.t_split_dirs


static func load_layer(sim: ThermoSim, idx: int) -> void:
	sim.active_layer_idx = clampi(idx, 0, sim.max_layers - 1)
	var st: LayerState = sim._layer_states[sim.active_layer_idx]
	sim.board = st.board
	sim.packets = st.packets
	sim.common_water = st.common_water
	sim.tile_temps = st.tile_temps
	sim.tank_reserves = st.tank_reserves
	sim.intermediate_pumps = st.intermediate_pumps
	sim.boiler_queues = st.boiler_queues
	sim.condenser_buffers = st.condenser_buffers
	sim.flow_map = st.flow_map
	sim.t_split_dirs = st.t_split_dirs


static func step_intermediate_pumps(sim: ThermoSim) -> void:
	var saved_idx := sim.active_layer_idx
	save_active_layer(sim)

	# 1. Release packets that finished their 1-tick intermediate step
	var remaining_transit: Array[Dictionary] = []
	for item in sim.intermediate_transit:
		var ticks_left := int(item["ticks_left"]) - 1
		if ticks_left <= 0:
			var tgt_layer := int(item["target_layer"])
			if tgt_layer >= 0 and tgt_layer < sim.max_layers:
				load_layer(sim, tgt_layer)
				var pkt: BoardState.WaterPacket = item["pkt"]
				pkt.pos = item["pos"]
				pkt.prev_pos = pkt.pos
				pkt.in_pipe = false
				pkt.last_dir = Vector2i(0, -1) if pkt.state == PartRegistry.State.STEAM else Vector2i(0, 1)
				sim.packets.append(pkt)
				save_active_layer(sim)
		else:
			item["ticks_left"] = ticks_left
			remaining_transit.append(item)
	sim.intermediate_transit = remaining_transit

	# 2. Suck 1 L/tick from each layer_pump_fwd / layer_pump_bwd on intermediate layer
	for layer_idx in range(sim.max_layers):
		load_layer(sim, layer_idx)
		for pos: Vector2i in sim.intermediate_pumps.keys():
			var part: BoardState.PartInstance = sim.intermediate_pumps[pos]
			var tgt_layer := -1
			if part.part_id == "layer_pump_fwd":
				tgt_layer = layer_idx + 1
			elif part.part_id == "layer_pump_bwd":
				tgt_layer = layer_idx - 1
			else:
				continue
			if tgt_layer < 0 or tgt_layer >= sim.max_layers:
				continue
			var sucked := _suck_one_liter(sim, pos)
			if sucked != null:
				sim.intermediate_transit.append({
					"pkt": sucked,
					"target_layer": tgt_layer,
					"pos": pos,
					"ticks_left": 1,
				})
				sim.machine_triggered.emit(pos, part.part_id, "pump")
		save_active_layer(sim)

	load_layer(sim, saved_idx)


static func _suck_one_liter(sim: ThermoSim, pos: Vector2i) -> BoardState.WaterPacket:
	for i in range(sim.packets.size()):
		var pkt := sim.packets[i]
		if pkt.pos == pos:
			sim.packets.remove_at(i)
			pkt.in_pipe = false
			return pkt

	if sim.common_water.has(pos):
		var cw: Dictionary = sim.common_water[pos]
		var vol := float(cw["volume"])
		if vol >= 1.0:
			var take := minf(vol, FLOW_RATE_CM3)
			var temp_c := float(cw["temp_c"])
			cw["volume"] = vol - take
			if float(cw["volume"]) < BlockThermalSolver.MIN_COMMON_WATER_VOL:
				sim.common_water.erase(pos)
			var pkt := sim.create_water_packet(pos, Vector2i(0, 1), temp_c)
			pkt.mass_g = int(round(take))
			return pkt
	return null
