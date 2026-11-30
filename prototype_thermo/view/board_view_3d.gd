class_name BoardView3D
extends Node3D

## Renders BoardState parts and packets, tweens packet movement from prev_pos,
## plays per-machine activation animations, and toggles pipe-layer X-ray ghosting.

const TWEEN_DURATION: float = 0.35

var _env: ArkEnvironment3D
var _parts_root: Node3D
var _packets_root: Node3D
var _error_root: Node3D
var _flow_arrows_root: Node3D
var _trace_preview_root: Node3D
var _hover_cursor: MeshInstance3D
var _hover_outlet: MeshInstance3D

var _pipe_nodes: Dictionary = {} # Vector2i -> Node3D
var _machine_nodes: Dictionary = {} # Vector2i -> Node3D
var _condenser_pips: Dictionary = {} # Vector2i -> Array[MeshInstance3D]
var _packet_nodes: Dictionary = {} # int -> MeshInstance3D
var _packet_cells: Dictionary = {} # int -> Vector2i
var _packet_in_pipe: Dictionary = {} # int -> bool
var _packet_tweens: Dictionary = {} # int -> Tween
var _valve_charges: Dictionary = {} # Vector2i -> int
var _pipe_xray: bool = false
var _tile_dimmed: bool = false
var _interm_dimmed: bool = true
var spawn_environment: bool = true
var _last_board: BoardState = null
var _block_water_view: BlockWaterView = BlockWaterView.new()


func _ready() -> void:
	if spawn_environment:
		_env = ArkEnvironment3D.new()
		_env.name = "Environment"
		get_parent().call_deferred("add_child", _env)
	_parts_root = Node3D.new()
	_parts_root.name = "Parts"
	add_child(_parts_root)
	_packets_root = Node3D.new()
	_packets_root.name = "Packets"
	add_child(_packets_root)
	_block_water_view.setup(self)
	_error_root = Node3D.new()
	_error_root.name = "ErrorHighlights"
	add_child(_error_root)
	_flow_arrows_root = Node3D.new()
	_flow_arrows_root.name = "FlowArrows"
	_flow_arrows_root.visible = false
	add_child(_flow_arrows_root)
	_trace_preview_root = Node3D.new()
	_trace_preview_root.name = "TracePreview"
	add_child(_trace_preview_root)
	_build_hover_cursor()


func _build_hover_cursor() -> void:
	_hover_cursor = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.96, 0.96, 0.08)
	_hover_cursor.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.25)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.render_priority = 1
	_hover_cursor.material_override = mat
	_hover_cursor.visible = false
	add_child(_hover_cursor)

	_hover_outlet = MeshInstance3D.new()
	_hover_outlet.mesh = box
	var o_mat := mat.duplicate() as StandardMaterial3D
	_hover_outlet.material_override = o_mat
	_hover_outlet.visible = false
	add_child(_hover_outlet)


func apply_theme(theme_id: String, dir_light: DirectionalLight3D = null) -> void:
	if _env:
		_env.apply_theme(theme_id, dir_light)


func set_hover_cell(pos: Vector2i, visible_flag: bool) -> void:
	if not visible_flag:
		_hover_cursor.visible = false
		_hover_outlet.visible = false
		return
	(_hover_cursor.material_override as StandardMaterial3D).albedo_color = Color(1.0, 1.0, 1.0, 0.25)
	_hover_cursor.visible = true
	_hover_cursor.position = BoardState.grid_to_world(pos) + Vector3(0.0, 0.0, -0.3)
	_hover_outlet.visible = false


func set_hover_preview(anchor: Vector2i, part_id: String, rot: int, valid: bool, visible_flag: bool) -> void:
	if not visible_flag:
		_hover_cursor.visible = false
		_hover_outlet.visible = false
		return
	var col := Color(0.25, 0.95, 0.45, 0.35) if valid else Color(0.95, 0.25, 0.25, 0.35)
	(_hover_cursor.material_override as StandardMaterial3D).albedo_color = col
	_hover_cursor.visible = true
	_hover_cursor.position = BoardState.grid_to_world(anchor) + Vector3(0.0, 0.0, -0.28)
	var def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(part_id, null)
	if def and def.size.x > 1:
		(_hover_outlet.material_override as StandardMaterial3D).albedo_color = col
		_hover_outlet.visible = true
		_hover_outlet.position = BoardState.grid_to_world(anchor + BoardState.rot_to_dir(rot)) + Vector3(0.0, 0.0, -0.28)
	else:
		_hover_outlet.visible = false


func sync_board(board: BoardState) -> void:
	_last_board = board
	if _env:
		_env.refresh_floor_tiles(board.unlocked_rect)

	for child in _parts_root.get_children():
		child.queue_free()
	_pipe_nodes.clear()
	_machine_nodes.clear()
	_condenser_pips.clear()
	_valve_charges.clear()

	for run in board.pipe_runs:
		var node := PipeMeshFactory.create_pipe_run_node(run)
		node.position = Vector3(0.0, 0.0, -0.25)
		_parts_root.add_child(node)

	for pos in board.machine_layer.keys():
		var machine: BoardState.PartInstance = board.machine_layer[pos]
		var node := PartMeshFactory.create_part_node(machine)
		node.position = BoardState.grid_to_world(machine.pos)
		_parts_root.add_child(node)
		_machine_nodes[pos] = node

		if machine.part_id == "condenser":
			_condenser_pips[pos] = PartMeshFactory.attach_condenser_pips(node)

	_apply_layer_dimming()


func set_layer_dimming(tile_dimmed: bool, interm_dimmed: bool) -> void:
	_tile_dimmed = tile_dimmed
	_interm_dimmed = interm_dimmed
	_apply_layer_dimming()


func _apply_layer_dimming() -> void:
	var tile_alpha := 0.25 if _tile_dimmed else 1.0
	var interm_alpha := 0.25 if _interm_dimmed else 1.0
	_block_water_view.set_layer_alphas(tile_alpha, interm_alpha)
	if _error_root:
		_error_root.visible = not _tile_dimmed
	if _trace_preview_root:
		_trace_preview_root.visible = not _tile_dimmed
	if _tile_dimmed and _hover_cursor:
		_hover_cursor.visible = false
		_hover_outlet.visible = false
	if _parts_root:
		BlockWaterView._set_node_alpha(_parts_root, tile_alpha)
	if _packets_root:
		BlockWaterView._set_node_alpha(_packets_root, tile_alpha)
	_apply_pipe_xray()


func set_error_tiles(tiles: Array[Vector2i]) -> void:
	for child in _error_root.get_children():
		child.queue_free()
	if tiles.is_empty():
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.94, 0.94, 0.14)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.18, 0.18, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.15, 0.15)
	mat.emission_energy_multiplier = 1.1
	for t in tiles:
		var m := MeshInstance3D.new()
		m.mesh = box
		m.material_override = mat
		m.position = BoardState.grid_to_world(t) + Vector3(0.0, 0.0, -0.18)
		_error_root.add_child(m)


func set_pipe_preview(path: Array[Vector2i], valid: bool) -> void:
	for child in _trace_preview_root.get_children():
		child.queue_free()
	if path.is_empty():
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.62, 0.62, 0.14)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.95, 0.45, 0.45) if valid else Color(0.95, 0.25, 0.25, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for p in path:
		var m := MeshInstance3D.new()
		m.mesh = box
		m.material_override = mat
		m.position = BoardState.grid_to_world(p) + Vector3(0.0, 0.0, -0.22)
		_trace_preview_root.add_child(m)


func set_flow_arrows(flow_map: Dictionary) -> void:
	for child in _flow_arrows_root.get_children():
		child.queue_free()
	for pos in flow_map.keys():
		var dir: Vector2i = flow_map[pos]
		if dir == Vector2i.ZERO:
			continue
		var arrow := PipeMeshFactory.create_flow_arrow(dir)
		arrow.position = BoardState.grid_to_world(pos) + Vector3(0.0, 0.0, 0.02)
		_flow_arrows_root.add_child(arrow)


func set_pipe_xray(enabled: bool) -> void:
	if _pipe_xray == enabled:
		return
	_pipe_xray = enabled
	_apply_layer_dimming()


func _apply_pipe_xray() -> void:
	if _flow_arrows_root:
		_flow_arrows_root.visible = _pipe_xray and not _tile_dimmed
	var m_alpha := 0.25 if _tile_dimmed else (0.28 if _pipe_xray else 1.0)
	for node in _machine_nodes.values():
		if not is_instance_valid(node):
			continue
		for child in node.get_children():
			if child is MeshInstance3D:
				var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
				if mat:
					if m_alpha < 0.99:
						mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						mat.albedo_color.a = m_alpha
					else:
						mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
						mat.albedo_color.a = 1.0

	for id in _packet_nodes.keys():
		var p_node: MeshInstance3D = _packet_nodes[id]
		if is_instance_valid(p_node):
			var in_pipe: bool = bool(_packet_in_pipe.get(id, false))
			p_node.visible = _pipe_xray or not in_pipe


func update_condenser_fill(pos: Vector2i, current_mass: int, _max_mass: int) -> void:
	if _condenser_pips.has(pos):
		PartMeshFactory.update_condenser_pips(_condenser_pips[pos], current_mass)


func clear_packets() -> void:
	_block_water_view.clear()
	for tw in _packet_tweens.values():
		if is_instance_valid(tw):
			tw.kill()
	_packet_tweens.clear()
	_reset_valve_scales()

	for child in _packets_root.get_children():
		child.queue_free()
	_packet_nodes.clear()
	_packet_cells.clear()
	_packet_in_pipe.clear()
	_fade_inactive_pipes({}, 0.1)
	for pos in _condenser_pips.keys():
		update_condenser_fill(pos, 0, 6)


func _reset_valve_scales() -> void:
	for pos in _valve_charges.keys():
		if _machine_nodes.has(pos):
			_machine_nodes[pos].scale = Vector3.ONE
			var mi := _get_primary_mesh(_machine_nodes[pos])
			if mi and mi.material_override is StandardMaterial3D:
				(mi.material_override as StandardMaterial3D).emission_energy_multiplier = 0.35
	_valve_charges.clear()


func sync_packets(packets: Array, tween_duration: float = TWEEN_DURATION) -> void:
	var active_ids: Dictionary = {}
	var active_pipe_colors: Dictionary = {} # Vector2i -> Color
	var dur := maxf(0.05, tween_duration)

	for pkt in packets:
		active_ids[pkt.id] = true
		_packet_cells[pkt.id] = pkt.pos
		_packet_in_pipe[pkt.id] = pkt.in_pipe
		var target_pos := BoardState.grid_to_world(pkt.pos) + Vector3(0.0, 0.0, 0.05)
		var node: MeshInstance3D

		if _packet_nodes.has(pkt.id):
			node = _packet_nodes[pkt.id]
			if _packet_tweens.has(pkt.id) and is_instance_valid(_packet_tweens[pkt.id]):
				_packet_tweens[pkt.id].kill()
		else:
			node = PartMeshFactory.create_packet_node(pkt)
			node.position = BoardState.grid_to_world(pkt.prev_pos) + Vector3(0.0, 0.0, 0.05)
			_packets_root.add_child(node)
			_packet_nodes[pkt.id] = node

		var tw := create_tween()
		tw.tween_property(node, "position", target_pos, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_packet_tweens[pkt.id] = tw
		PartMeshFactory.update_packet_visual(node, pkt)

		var in_pipe: bool = pkt.in_pipe
		node.visible = _pipe_xray or not in_pipe
		if in_pipe and _last_board != null:
			if _last_board.pipe_layer.has(pkt.pos):
				active_pipe_colors[pkt.pos] = _get_flow_color(pkt)
			if _last_board.pipe_layer.has(pkt.prev_pos) and not active_pipe_colors.has(pkt.prev_pos):
				active_pipe_colors[pkt.prev_pos] = _get_flow_color(pkt)

	for pos in active_pipe_colors.keys():
		_pulse_pipe_flow(pos, active_pipe_colors[pos], dur)
	_fade_inactive_pipes(active_pipe_colors, dur)
	for id in _packet_nodes.keys():
		if not active_ids.has(id):
			if _packet_tweens.has(id) and is_instance_valid(_packet_tweens[id]):
				_packet_tweens[id].kill()
			_packet_tweens.erase(id)
			_packet_cells.erase(id)
			_packet_in_pipe.erase(id)
			var dead_node: Node = _packet_nodes[id]
			_packet_nodes.erase(id)
			if is_instance_valid(dead_node):
				dead_node.queue_free()
	if _tile_dimmed and _packets_root:
		BlockWaterView._set_node_alpha(_packets_root, 0.25)
func sync_world_state(common_water: Dictionary, tile_temps: Dictionary, intermediate_pumps: Dictionary = {}) -> void:
	_block_water_view.sync(common_water, tile_temps, _machine_nodes, intermediate_pumps)


func get_packet_world_pos(packet_id: int, fallback_grid_pos: Vector2i) -> Vector3:
	if _packet_nodes.has(packet_id) and is_instance_valid(_packet_nodes[packet_id]):
		return (_packet_nodes[packet_id] as Node3D).position
	return BoardState.grid_to_world(fallback_grid_pos) + Vector3(0.0, 0.0, 0.05)


func _get_flow_color(pkt: BoardState.WaterPacket) -> Color:
	if pkt.state == PartRegistry.State.STEAM:
		return Color(1.0, 0.88, 0.45) if pkt.temp_c >= ThermalRules.TURBINE_MIN_TEMP_C else Color(0.55, 0.62, 0.70)
	return Color(0.15, 0.72, 1.0)
func _pulse_pipe_flow(pos: Vector2i, col: Color, dur: float) -> void:
	if not _pipe_nodes.has(pos):
		return
	var flow := (_pipe_nodes[pos] as Node3D).get_node_or_null("FlowIndicator") as MeshInstance3D
	if not flow or not (flow.material_override is StandardMaterial3D):
		return
	var mat := flow.material_override as StandardMaterial3D
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.2
	flow.scale = Vector3(1.18, 1.18, 1.18)
	var tw := create_tween()
	tw.tween_property(flow, "scale", Vector3.ONE, dur * 0.85).set_ease(Tween.EASE_OUT)


func _fade_inactive_pipes(active_pipes: Dictionary, dur: float) -> void:
	for pos in _pipe_nodes.keys():
		if active_pipes.has(pos):
			continue
		var flow := (_pipe_nodes[pos] as Node3D).get_node_or_null("FlowIndicator") as MeshInstance3D
		if not flow or not (flow.material_override is StandardMaterial3D):
			continue
		var mat := flow.material_override as StandardMaterial3D
		if mat.emission_enabled:
			var tw := create_tween().set_parallel(true)
			tw.tween_property(mat, "albedo_color", Color(0.45, 0.50, 0.56), dur * 0.6)
			tw.tween_property(mat, "emission_energy_multiplier", 0.0, dur * 0.6)
			tw.chain().tween_callback(func(): mat.emission_enabled = false)


func _get_primary_mesh(node: Node3D) -> MeshInstance3D:
	return MachineAnim.get_primary_mesh(node)


func punch_turbine(grid_pos: Vector2i, tick_duration: float = TWEEN_DURATION) -> void:
	if _machine_nodes.has(grid_pos):
		MachineAnim.punch_turbine(self, _machine_nodes[grid_pos], tick_duration)


func play_machine_trigger(grid_pos: Vector2i, part_id: String, action: String, tick_duration: float = TWEEN_DURATION) -> void:
	if _machine_nodes.has(grid_pos):
		MachineAnim.play_trigger(self, _machine_nodes[grid_pos], grid_pos, part_id, action, tick_duration, _valve_charges)
