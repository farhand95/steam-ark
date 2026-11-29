class_name ThermoBoard3D
extends Node3D

## Renders the 10x10 vertical grid (with locked/unlocked styling), 3D placeholder meshes
## for parts/packets, tweens packet movement over 0.35s per tick, and plays turbine punch juice.

const TWEEN_DURATION: float = 0.35

var _grid_root: Node3D
var _parts_root: Node3D
var _packets_root: Node3D
var _hover_cursor: MeshInstance3D

var _floor_cells: Dictionary = {} # Vector2i -> MeshInstance3D
var _part_nodes: Dictionary = {} # Vector2i -> Node3D
var _packet_nodes: Dictionary = {} # int (packet id) -> MeshInstance3D
var _packet_tweens: Dictionary = {} # int -> Tween
var _trapped_valves: Dictionary = {} # Vector2i -> bool

var _mat_even: StandardMaterial3D
var _mat_odd: StandardMaterial3D
var _mat_locked: StandardMaterial3D
var _last_unlocked_rect: Rect2i = Rect2i(2, 2, 6, 6)


func _ready() -> void:
	_grid_root = Node3D.new()
	_grid_root.name = "GridBackdrop"
	add_child(_grid_root)

	_parts_root = Node3D.new()
	_parts_root.name = "Parts"
	add_child(_parts_root)

	_packets_root = Node3D.new()
	_packets_root.name = "Packets"
	add_child(_packets_root)

	_init_floor_materials()
	_build_grid_backdrop()
	_build_hover_cursor()


func _process(_delta: float) -> void:
	if _trapped_valves.is_empty():
		return
	var pulse := 1.0 + 0.14 * sin(Time.get_ticks_msec() * 0.012)
	for pos in _trapped_valves.keys():
		if _part_nodes.has(pos):
			var node: Node3D = _part_nodes[pos]
			node.scale = Vector3(pulse, pulse, pulse)


func _init_floor_materials() -> void:
	_mat_even = StandardMaterial3D.new()
	_mat_even.albedo_color = Color(0.15, 0.17, 0.23)
	_mat_even.roughness = 0.85

	_mat_odd = StandardMaterial3D.new()
	_mat_odd.albedo_color = Color(0.18, 0.21, 0.28)
	_mat_odd.roughness = 0.85

	_mat_locked = StandardMaterial3D.new()
	_mat_locked.albedo_color = Color(0.055, 0.06, 0.08)
	_mat_locked.roughness = 0.95


func _build_grid_backdrop() -> void:
	var cell_mesh := BoxMesh.new()
	cell_mesh.size = Vector3(0.92, 0.92, 0.12)

	for y in range(ThermoData.GRID_HEIGHT):
		for x in range(ThermoData.GRID_WIDTH):
			var pos := Vector2i(x, y)
			var cell := MeshInstance3D.new()
			cell.mesh = cell_mesh
			cell.material_override = _mat_locked
			cell.position = ThermoData.grid_to_world(pos) + Vector3(0.0, 0.0, -0.48)
			_grid_root.add_child(cell)
			_floor_cells[pos] = cell


func apply_theme(theme_id: String, dir_light: DirectionalLight3D = null) -> void:
	if not _mat_even:
		_init_floor_materials()

	_mat_even.emission_enabled = false
	_mat_odd.emission_enabled = false

	match theme_id:
		"copper":
			_mat_even.albedo_color = Color(0.36, 0.20, 0.12)
			_mat_odd.albedo_color = Color(0.44, 0.25, 0.14)
			_mat_locked.albedo_color = Color(0.10, 0.07, 0.06)
			if dir_light:
				dir_light.light_color = Color(1.0, 0.85, 0.68)
		"cryo":
			_mat_even.albedo_color = Color(0.10, 0.25, 0.36)
			_mat_odd.albedo_color = Color(0.14, 0.32, 0.44)
			_mat_locked.albedo_color = Color(0.04, 0.08, 0.12)
			if dir_light:
				dir_light.light_color = Color(0.72, 0.92, 1.0)
		"neon":
			_mat_even.albedo_color = Color(0.06, 0.07, 0.11)
			_mat_even.emission_enabled = true
			_mat_even.emission = Color(0.0, 0.75, 0.95)
			_mat_even.emission_energy_multiplier = 0.22
			_mat_odd.albedo_color = Color(0.08, 0.06, 0.12)
			_mat_odd.emission_enabled = true
			_mat_odd.emission = Color(0.85, 0.15, 0.75)
			_mat_odd.emission_energy_multiplier = 0.22
			_mat_locked.albedo_color = Color(0.02, 0.02, 0.04)
			if dir_light:
				dir_light.light_color = Color(0.92, 0.95, 1.0)
		_:
			_mat_even.albedo_color = Color(0.15, 0.17, 0.23)
			_mat_odd.albedo_color = Color(0.18, 0.21, 0.28)
			_mat_locked.albedo_color = Color(0.055, 0.06, 0.08)
			if dir_light:
				dir_light.light_color = Color.WHITE

	_refresh_floor_tiles_rect(_last_unlocked_rect)


func _refresh_floor_tiles(board: ThermoData.BoardState) -> void:
	_last_unlocked_rect = board.unlocked_rect
	_refresh_floor_tiles_rect(_last_unlocked_rect)


func _refresh_floor_tiles_rect(unlocked_rect: Rect2i) -> void:
	for pos in _floor_cells.keys():
		var cell: MeshInstance3D = _floor_cells[pos]
		var unlocked := unlocked_rect.has_point(pos)
		if unlocked:
			cell.material_override = _mat_even if (pos.x + pos.y) % 2 == 0 else _mat_odd
			cell.position.z = -0.40
			cell.scale = Vector3.ONE
		else:
			cell.material_override = _mat_locked
			cell.position.z = -0.50
			cell.scale = Vector3(0.94, 0.94, 0.7)


func _build_hover_cursor() -> void:
	_hover_cursor = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.96, 0.96, 0.08)
	_hover_cursor.mesh = box

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.25)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_cursor.material_override = mat
	_hover_cursor.visible = false
	add_child(_hover_cursor)


func set_hover_cell(pos: Vector2i, visible_flag: bool) -> void:
	if not visible_flag:
		_hover_cursor.visible = false
		return
	_hover_cursor.visible = true
	_hover_cursor.position = ThermoData.grid_to_world(pos) + Vector3(0.0, 0.0, -0.3)


func sync_board(board: ThermoData.BoardState) -> void:
	_refresh_floor_tiles(board)

	for child in _parts_root.get_children():
		child.queue_free()
	_part_nodes.clear()
	_trapped_valves.clear()

	for pos in board.parts.keys():
		var part: ThermoData.PartInstance = board.parts[pos]
		var node := _create_part_node(part)
		node.position = ThermoData.grid_to_world(part.pos)
		_parts_root.add_child(node)
		_part_nodes[pos] = node


func clear_packets() -> void:
	for tw in _packet_tweens.values():
		if is_instance_valid(tw):
			tw.kill()
	_packet_tweens.clear()
	_reset_valve_scales()

	for child in _packets_root.get_children():
		child.queue_free()
	_packet_nodes.clear()


func _reset_valve_scales() -> void:
	for pos in _trapped_valves.keys():
		if _part_nodes.has(pos):
			_part_nodes[pos].scale = Vector3.ONE
	_trapped_valves.clear()


func sync_packets(packets: Array, tween_duration: float = TWEEN_DURATION) -> void:
	_reset_valve_scales()
	var active_ids: Dictionary = {}
	var dur := maxf(0.05, tween_duration)

	for pkt in packets:
		active_ids[pkt.id] = true
		if pkt.trapped_ticks > 0:
			_trapped_valves[pkt.pos] = true

		var target_pos := ThermoData.grid_to_world(pkt.pos) + Vector3(0.0, 0.0, 0.25)
		var node: MeshInstance3D

		if _packet_nodes.has(pkt.id):
			node = _packet_nodes[pkt.id]
			if _packet_tweens.has(pkt.id) and is_instance_valid(_packet_tweens[pkt.id]):
				_packet_tweens[pkt.id].kill()
			var tw := create_tween()
			tw.tween_property(node, "position", target_pos, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_packet_tweens[pkt.id] = tw
		else:
			node = _create_packet_node(pkt)
			node.position = ThermoData.grid_to_world(pkt.pos - pkt.last_dir) + Vector3(0.0, 0.0, 0.25)
			_packets_root.add_child(node)
			_packet_nodes[pkt.id] = node
			var tw := create_tween()
			tw.tween_property(node, "position", target_pos, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_packet_tweens[pkt.id] = tw

		_update_packet_visual(node, pkt)

	var existing_ids := _packet_nodes.keys()
	for id in existing_ids:
		if not active_ids.has(id):
			if _packet_tweens.has(id) and is_instance_valid(_packet_tweens[id]):
				_packet_tweens[id].kill()
			_packet_tweens.erase(id)
			var dead_node: Node = _packet_nodes[id]
			_packet_nodes.erase(id)
			if is_instance_valid(dead_node):
				dead_node.queue_free()


func punch_turbine(grid_pos: Vector2i) -> void:
	if not _part_nodes.has(grid_pos):
		return
	var node: Node3D = _part_nodes[grid_pos]
	if not is_instance_valid(node):
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(node, "scale", Vector3(1.25, 1.25, 1.25), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "rotation_degrees:z", node.rotation_degrees.z + 90.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(node, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _create_part_node(part: ThermoData.PartInstance) -> Node3D:
	var root := Node3D.new()
	var def: ThermoData.PartDef = ThermoData.PART_DEFS.get(part.part_id, null)
	var col := def.color if def else Color.WHITE

	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.45

	match part.part_id:
		"water_tank":
			var mesh_inst := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.36
			cyl.bottom_radius = 0.36
			cyl.height = 0.72
			mesh_inst.mesh = cyl
			mesh_inst.material_override = mat
			root.add_child(mesh_inst)
		"angled_pipe":
			var bar := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.85, 0.18, 0.35)
			bar.mesh = box
			bar.material_override = mat
			bar.rotation_degrees.z = -45.0 if part.rotation == 0 else 45.0
			root.add_child(bar)
		"pipe":
			var frame := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.75, 0.75, 0.25)
			frame.mesh = box
			var pmat := mat.duplicate() as StandardMaterial3D
			pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			pmat.albedo_color.a = 0.55
			frame.material_override = pmat
			root.add_child(frame)
		"boiler":
			var body := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.76, 0.76, 0.45)
			body.mesh = box
			mat.emission_enabled = true
			mat.emission = Color(0.9, 0.3, 0.05)
			mat.emission_energy_multiplier = 0.6
			body.material_override = mat
			root.add_child(body)
		"turbine":
			var hub := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.32
			cyl.bottom_radius = 0.32
			cyl.height = 0.35
			hub.mesh = cyl
			hub.rotation_degrees.x = 90.0
			hub.material_override = mat
			root.add_child(hub)
			var blade := MeshInstance3D.new()
			var b_box := BoxMesh.new()
			b_box.size = Vector3(0.82, 0.14, 0.2)
			blade.mesh = b_box
			blade.material_override = mat
			root.add_child(blade)
		"condenser":
			var block := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.76, 0.76, 0.45)
			block.mesh = prism
			block.material_override = mat
			root.add_child(block)
		"splitter":
			var diamond := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.78, 0.78, 0.42)
			diamond.mesh = prism
			diamond.rotation_degrees.z = 180.0
			mat.emission_enabled = true
			mat.emission = Color(0.55, 0.15, 0.85)
			mat.emission_energy_multiplier = 0.4
			diamond.material_override = mat
			root.add_child(diamond)
		"pressure_valve":
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.18
			torus.outer_radius = 0.38
			ring.mesh = torus
			ring.rotation_degrees.x = 90.0
			mat.emission_enabled = true
			mat.emission = Color(0.65, 0.1, 0.12)
			mat.emission_energy_multiplier = 0.35
			ring.material_override = mat
			root.add_child(ring)
		"overclock_boiler":
			var furnace := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.84, 0.84, 0.55)
			furnace.mesh = box
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.2, 0.75)
			mat.emission_energy_multiplier = 0.8
			furnace.material_override = mat
			root.add_child(furnace)
			var trim := MeshInstance3D.new()
			var t_box := BoxMesh.new()
			t_box.size = Vector3(0.9, 0.16, 0.58)
			trim.mesh = t_box
			var t_mat := StandardMaterial3D.new()
			t_mat.albedo_color = Color(1.0, 0.85, 0.2)
			trim.material_override = t_mat
			trim.position.y = 0.36
			root.add_child(trim)

	return root


func _create_packet_node(pkt: ThermoData.WaterPacket) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.48
	inst.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.roughness = 0.25
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inst.material_override = mat
	_update_packet_visual(inst, pkt)
	return inst


func _update_packet_visual(node: MeshInstance3D, pkt: ThermoData.WaterPacket) -> void:
	var mat := node.material_override as StandardMaterial3D
	if not mat:
		return
	var mult_scale := 1.18 if pkt.power_mult >= 3 else 1.0
	match pkt.state:
		ThermoData.State.ICE:
			mat.albedo_color = Color(0.75, 0.92, 1.0, 0.95)
			node.scale = Vector3(0.95, 0.95, 0.95) * mult_scale
		ThermoData.State.WATER:
			mat.albedo_color = Color(0.15, 0.62, 1.0, 0.92)
			node.scale = Vector3(1.0, 1.0, 1.0) * mult_scale
		ThermoData.State.STEAM:
			if pkt.superheated:
				mat.albedo_color = Color(1.0, 0.75, 0.95, 0.85)
				node.scale = Vector3(1.32, 1.32, 1.32) * mult_scale
			else:
				mat.albedo_color = Color(0.95, 0.97, 1.0, 0.72)
				node.scale = Vector3(1.2, 1.2, 1.2) * mult_scale
