class_name EnergySolver
extends RefCounted

## ONI-style thermal mass (m * c) and Joule energy transfer solver.


static func get_shc(state: int) -> float:
	if state == PartRegistry.State.STEAM:
		return PartRegistry.SHC_STEAM
	if state == PartRegistry.State.ICE:
		return PartRegistry.SHC_ICE
	return PartRegistry.SHC_WATER


static func get_thermal_capacity_j_per_c(packet: BoardState.WaterPacket) -> float:
	return float(packet.mass_g) * get_shc(packet.state)


static func transfer_heat(packet: BoardState.WaterPacket, def: PartRegistry.PartDef) -> float:
	if def == null or def.thermal_mode == "NONE":
		return 0.0
	var c := get_thermal_capacity_j_per_c(packet)
	if c <= 0.0:
		return 0.0

	var desired_q_j := 0.0
	match def.thermal_mode:
		"FIXED_TARGET":
			desired_q_j = c * (def.target_temp_c - packet.temp_c)
		"FIXED_DELTA":
			desired_q_j = c * def.delta_temp_c
		"FIXED_FLUX":
			desired_q_j = def.max_flux_kj * 1000.0
		_:
			return 0.0

	var max_q_j := absf(def.max_flux_kj) * 1000.0
	var clamped_q_j := clampf(desired_q_j, -max_q_j, max_q_j)
	packet.temp_c += clamped_q_j / c
	return clamped_q_j / 1000.0
