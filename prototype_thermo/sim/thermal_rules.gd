class_name ThermalRules
extends RefCounted

## Headless Rankine-cycle thermodynamics:
## - 1x1 Universal Thermal Exchangers (boiler, overclock_boiler, condenser) for both open-air & piped fluid
## - 2x1 Directional Turbine (Inlet -> Outlet) accepting both open-air & piped steam

const BOIL_TEMP_C: float = 105.0
const CONDENSE_TEMP_C: float = 95.0
const TURBINE_MIN_TEMP_C: float = 150.0
const TURBINE_TEMP_DROP_C: float = 50.0


static func process_inlet_reactions(sim: ThermoSim, processed_ids: Dictionary, occupied: Dictionary) -> void:
	var next_packets: Array[BoardState.WaterPacket] = []

	for pkt in sim.packets:
		if pkt.stalled:
			next_packets.append(pkt)
			continue

		var machine := sim.board.get_machine(pkt.pos)
		if machine == null:
			next_packets.append(pkt)
			continue

		match machine.part_id:
			"pump":
				if not pkt.in_pipe and sim.board.pipe_layer.has(machine.pos) and sim.flow_map.has(machine.pos):
					pkt.in_pipe = true
					pkt.last_dir = sim.flow_map[machine.pos]
					sim.machine_triggered.emit(machine.pos, "pump", "pump")
				next_packets.append(pkt)
				continue

			"boiler", "overclock_boiler":
				var is_oc := (machine.part_id == "overclock_boiler")
				var b_def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(machine.part_id, null)
				var dq_kj := EnergySolver.transfer_heat(pkt, b_def)
				if dq_kj > 0.0:
					sim.total_heat_added_kj += dq_kj
				if (pkt.state == PartRegistry.State.WATER or pkt.state == PartRegistry.State.ICE) and pkt.temp_c >= BOIL_TEMP_C:
					pkt.state = PartRegistry.State.STEAM
					pkt.mass_g = PartRegistry.STEAM_MASS_G
					pkt.superheated = is_oc
					pkt.last_dir = Vector2i(0, -1)
					sim.machine_triggered.emit(machine.pos, machine.part_id, "boil")
					if not sim.boiler_queues.has(machine.pos):
						sim.boiler_queues[machine.pos] = []
					var q: Array = sim.boiler_queues[machine.pos]
					q.append({"mass_g": PartRegistry.STEAM_MASS_G, "superheated": is_oc, "temp_c": pkt.temp_c, "in_pipe": pkt.in_pipe})
				else:
					if is_oc:
						pkt.superheated = true
					sim.machine_triggered.emit(machine.pos, machine.part_id, "boil")
				next_packets.append(pkt)
				continue

			"condenser":
				var c_def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get("condenser", null)
				var c_dq_kj := EnergySolver.transfer_heat(pkt, c_def)
				if c_dq_kj < 0.0:
					sim.total_heat_removed_kj += absf(c_dq_kj)
				if pkt.state == PartRegistry.State.STEAM and pkt.temp_c <= CONDENSE_TEMP_C:
					var buf := int(sim.condenser_buffers.get(machine.pos, 0)) + pkt.mass_g
					if buf >= PartRegistry.WATER_MASS_G:
						buf -= PartRegistry.WATER_MASS_G
						pkt.state = PartRegistry.State.WATER
						pkt.mass_g = PartRegistry.WATER_MASS_G
						pkt.temp_c = maxf(20.0, pkt.temp_c)
						pkt.superheated = false
						pkt.last_dir = Vector2i(0, 1)
						sim.machine_triggered.emit(machine.pos, "condenser", "condense")
						next_packets.append(pkt)
					else:
						occupied.erase(pkt.pos)
						sim.machine_triggered.emit(machine.pos, "condenser", "absorb")
					sim.condenser_buffers[machine.pos] = buf
					sim.condenser_updated.emit(machine.pos, buf, PartRegistry.WATER_MASS_G)
					continue
				next_packets.append(pkt)
				continue

			"turbine":
				if pkt.state == PartRegistry.State.STEAM:
					if pkt.temp_c >= TURBINE_MIN_TEMP_C:
						var t_def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get("turbine", null)
						var t_dq_kj := EnergySolver.transfer_heat(pkt, t_def)
						var work_kj := absf(t_dq_kj)
						sim.turbine_work_kj += work_kj
						var base_pts := int(round(work_kj * PartRegistry.POWER_PER_KJ)) + sim.steam_bonus
						var total_pts := base_pts * pkt.power_mult
						if pkt.temp_c < TURBINE_MIN_TEMP_C:
							pkt.superheated = false
						pkt.power_mult = 1
						sim.power_score += total_pts
						sim.turbine_scored.emit(machine.pos, total_pts)
						sim.machine_triggered.emit(machine.pos, "turbine", "score")
					else:
						sim.machine_triggered.emit(machine.pos, "turbine", "cold")
				next_packets.append(pkt)
				continue

		next_packets.append(pkt)

	sim.packets = next_packets
