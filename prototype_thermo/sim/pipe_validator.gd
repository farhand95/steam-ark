class_name PipeValidator
extends RefCounted

## Builds directed flow_map (Vector2i -> Vector2i) from BoardState.pipe_runs.
## Hanging/open-ended pipes are always valid and naturally vent into open air.


class ValidationResult extends RefCounted:
	var ok: bool = true
	var flow_map: Dictionary = {} # Vector2i -> Vector2i
	var t_split_dirs: Dictionary = {} # Kept for ThermoSim compatibility
	var error_tiles: Array[Vector2i] = []
	var reason: String = ""


static func validate(board: BoardState) -> ValidationResult:
	var res := ValidationResult.new()
	for run in board.pipe_runs:
		for i in range(run.cells.size() - 1):
			var u: Vector2i = run.cells[i]
			var v: Vector2i = run.cells[i + 1]
			res.flow_map[u] = v - u
	return res
