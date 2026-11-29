class_name PipeRouter
extends RefCounted

## Non-crossing orthogonal shortest-path router for 1-stock A->B PipeRuns.

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]


static func is_valid_source(board: BoardState, pos: Vector2i) -> bool:
	if not board.is_in_bounds(pos) or board.pipe_layer.has(pos):
		return false
	return board.get_machine_at(pos) != null


static func route_path(board: BoardState, start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	if not is_valid_source(board, start) or not board.is_in_bounds(end) or start == end:
		return []
	if board.pipe_layer.has(end):
		return []

	var cost: Dictionary = {start: 0}
	var parent: Dictionary = {}
	var dir_to: Dictionary = {start: Vector2i.ZERO}
	var queue: Array[Vector2i] = [start]

	while not queue.is_empty():
		var best_idx := 0
		var best_cost: int = cost[queue[0]]
		for i in range(1, queue.size()):
			var c: int = cost[queue[i]]
			if c < best_cost:
				best_cost = c
				best_idx = i
		var cur: Vector2i = queue[best_idx]
		queue.remove_at(best_idx)
		if cur == end:
			break

		var cur_dir: Vector2i = dir_to[cur]
		for d in DIRS:
			var nxt: Vector2i = cur + d
			if not board.is_in_bounds(nxt) or board.pipe_layer.has(nxt):
				continue
			var step_cost := 10
			if cur_dir != Vector2i.ZERO and cur_dir != d:
				step_cost += 3
			var new_cost: int = best_cost + step_cost
			if not cost.has(nxt) or new_cost < int(cost[nxt]):
				cost[nxt] = new_cost
				parent[nxt] = cur
				dir_to[nxt] = d
				if not queue.has(nxt):
					queue.append(nxt)

	if not parent.has(end):
		return []
	var path: Array[Vector2i] = []
	var step := end
	while step != start:
		path.push_front(step)
		step = parent[step]
	path.push_front(start)
	return path


static func add_pipe_run(board: BoardState, cells: Array[Vector2i]) -> BoardState.PipeRun:
	var run := BoardState.PipeRun.new(board._next_pipe_run_id, cells)
	board._next_pipe_run_id += 1
	board.pipe_runs.append(run)
	for i in range(cells.size()):
		var c: Vector2i = cells[i]
		var conn := 0
		if i > 0:
			conn |= BoardState.PartInstance.dir_to_bit(cells[i - 1] - c)
		if i + 1 < cells.size():
			conn |= BoardState.PartInstance.dir_to_bit(cells[i + 1] - c)
		board.pipe_layer[c] = BoardState.PartInstance.new("pipe", c, 0, conn)
	return run


static func erase_pipe_run_at(board: BoardState, pos: Vector2i) -> bool:
	for idx in range(board.pipe_runs.size()):
		var run: BoardState.PipeRun = board.pipe_runs[idx]
		if run.cells.has(pos):
			for c in run.cells:
				board.pipe_layer.erase(c)
			board.pipe_runs.remove_at(idx)
			return true
	return false
