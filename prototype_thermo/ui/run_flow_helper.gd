class_name RunFlowHelper
extends RefCounted

## Static helpers for home workshop benchmarking, stock queries, and round-clear rewards.


static func save_and_benchmark_home(sim: ThermoSim, profile: ProfileStore) -> void:
	profile.home_board_json = sim.board.to_json()
	var bench := ThermoSim.benchmark_board_json(profile.home_board_json, 20)
	profile.home_power_benchmark = bench
	profile.home_credits_per_min = float(bench) * 0.5
	if profile.last_claim_unix <= 0:
		profile.last_claim_unix = int(Time.get_unix_time_from_system())
	profile.save_profile()


static func get_available_stock(part_id: String, mode: int, sim: ThermoSim, run_state: BoardState.RunState, profile: ProfileStore) -> int:
	if mode == 2: # SANDBOX
		return 999
	if mode == 1: # HOME_WORKSHOP
		var layer := sim.board.pipe_layer if PartRegistry.is_pipe_part(part_id) else sim.board.machine_layer
		var placed := 0
		for part in layer.values():
			if part.part_id == part_id:
				placed += 1
		return maxi(0, profile.get_permanent_stock(part_id) - placed)
	return run_state.get_stock(part_id)


static func evaluate_round_clear(final_power: int, run_state: BoardState.RunState, profile: ProfileStore) -> Dictionary:
	run_state.total_run_score += final_power
	var eval := PartRegistry.evaluate_efficiency_tier(final_power, run_state.get_current_quota())
	var pct := int(eval["pct"])
	var cr := int(eval["credits"])
	var rr := int(eval["bonus_rerolls"])
	if cr > 0:
		profile.credits += cr
		profile.save_profile()
	var is_final := run_state.round_index >= run_state.max_rounds
	var suffix := "Claim Guild Reward →" if is_final else "Continue to Draft →"
	var banner_txt := "Stage Cleared! %s" % suffix if is_final else "Quota Met (%d%%)! %s" % [pct, suffix]
	if rr > 0:
		banner_txt = "MASTER ENGINEER (%d%%)! +%d Cr, +%d Reroll — %s" % [pct, cr, rr, suffix]
	elif cr > 0:
		banner_txt = "OVERDRIVE (%d%%)! +%d Cr — %s" % [pct, cr, suffix]
	return {"banner": banner_txt, "bonus_rerolls": rr}
