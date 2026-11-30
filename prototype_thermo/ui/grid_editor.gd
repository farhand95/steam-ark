class_name GridEditor
extends RefCounted

## Handles grid tap, erase, rotate, and PCB pipe trace placement.


static func handle_tap(
	cell: Vector2i,
	sim: ThermoSim,
	run_state: BoardState.RunState,
	board_3d: BoardView3D,
	tool_mode: int,
	edit_layer: int,
	selected_part_id: String,
	is_contract: bool,
	is_running: bool,
	stock_fn: Callable,
	pipe_anchor: Vector2i
) -> Dictionary:
	var machine := sim.board.get_machine_at(cell)
	var pipe := sim.board.get_pipe(cell)
	if tool_mode == 2: # ERASE
		if sim.viewing_intermediate:
			if sim.intermediate_pumps.has(cell):
				var removed_ip: BoardState.PartInstance = sim.intermediate_pumps[cell]
				sim.intermediate_pumps.erase(cell)
				if is_contract:
					run_state.refund_part(removed_ip.part_id)
				return {"anchor": Vector2i(-1, -1), "edited": true}
			return {"anchor": Vector2i(-1, -1), "edited": false}
		if edit_layer == 1 and pipe != null:
			if PipeRouter.erase_pipe_run_at(sim.board, cell) and is_contract:
				run_state.refund_part("pipe")
		elif edit_layer == 0 and machine != null:
			var removed := sim.board.remove_machine(cell)
			if removed != null and is_contract:
				run_state.refund_part(removed.part_id)
		return {"anchor": Vector2i(-1, -1), "edited": true}
	elif tool_mode == 1: # ROTATE
		if sim.viewing_intermediate:
			return {"anchor": Vector2i(-1, -1), "edited": false}
		if edit_layer == 1:
			if pipe != null and pipe.part_id == "check_valve":
				pipe.rotation = posmod(pipe.rotation + 1, 4)
		else:
			sim.board.rotate_machine(cell)
		return {"anchor": pipe_anchor, "edited": true}
	elif tool_mode == 0: # PLACE
		var is_interm_part := PartRegistry.is_intermediate_part(selected_part_id)
		if is_interm_part != sim.viewing_intermediate:
			return {"anchor": Vector2i(-1, -1), "edited": false}
		if sim.viewing_intermediate:
			if int(stock_fn.call(selected_part_id)) > 0:
				if is_contract:
					if sim.intermediate_pumps.has(cell):
						run_state.refund_part((sim.intermediate_pumps[cell] as BoardState.PartInstance).part_id)
					run_state.consume_part(selected_part_id)
				sim.intermediate_pumps[cell] = BoardState.PartInstance.new(selected_part_id, cell, 0)
				return {"anchor": Vector2i(-1, -1), "edited": true}
			return {"anchor": Vector2i(-1, -1), "edited": false}
		if selected_part_id == "pipe":
			if pipe_anchor == Vector2i(-1, -1):
				if not PipeRouter.is_valid_source(sim.board, cell):
					return {"anchor": Vector2i(-1, -1), "edited": false}
				board_3d.set_pipe_preview([cell], int(stock_fn.call("pipe")) >= 1)
				return {"anchor": cell, "edited": false}
			apply_trace(pipe_anchor, cell, sim, run_state, board_3d, is_contract, stock_fn)
			return {"anchor": Vector2i(-1, -1), "edited": true}
		var is_pipe := PartRegistry.is_pipe_part(selected_part_id)
		if is_pipe and pipe != null and pipe.part_id == selected_part_id and pipe.part_id == "check_valve":
			pipe.rotation = posmod(pipe.rotation + 1, 4)
		elif is_pipe and int(stock_fn.call(selected_part_id)) > 0:
			if is_contract:
				if pipe != null:
					run_state.refund_part(pipe.part_id)
				run_state.consume_part(selected_part_id)
			sim.board.set_part(BoardState.PartInstance.new(selected_part_id, cell, 0))
		elif not is_pipe and int(stock_fn.call(selected_part_id)) > 0:
			var rot := sim.board.find_valid_machine_rotation(selected_part_id, cell, 1 if selected_part_id == "water_tank" else 0)
			if rot >= 0:
				if is_contract:
					run_state.consume_part(selected_part_id)
				sim.board.set_part(BoardState.PartInstance.new(selected_part_id, cell, rot))
				if is_running:
					sim.notify_part_placed(cell, selected_part_id)
	return {"anchor": pipe_anchor, "edited": true}


static func apply_trace(
	start_cell: Vector2i,
	end_cell: Vector2i,
	sim: ThermoSim,
	run_state: BoardState.RunState,
	board_3d: BoardView3D,
	is_contract: bool,
	stock_fn: Callable
) -> void:
	board_3d.set_pipe_preview([], true)
	if sim.viewing_intermediate or int(stock_fn.call("pipe")) < 1:
		return
	var path := PipeRouter.route_path(sim.board, start_cell, end_cell)
	if path.is_empty():
		return
	PipeRouter.add_pipe_run(sim.board, path)
	if is_contract:
		run_state.consume_part("pipe")
