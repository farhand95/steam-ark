class_name BlockWaterView
extends RefCounted

## Manages 3D visuals for pooled common_water tiles and heated metal_block emission.

var _root: Node3D
var _water_nodes: Dictionary = {} # Vector2i -> MeshInstance3D
var _ipump_nodes: Dictionary = {} # Vector2i -> Node3D
var _tile_alpha: float = 1.0
var _interm_alpha: float = 1.0


func setup(parent: Node3D) -> void:
	_root = Node3D.new()
	_root.name = "CommonWater"
	parent.add_child(_root)


func clear() -> void:
	if _root == null:
		return
	for child in _root.get_children():
		child.queue_free()
	_water_nodes.clear()
	_ipump_nodes.clear()


func sync(common_water: Dictionary, tile_temps: Dictionary, machine_nodes: Dictionary, intermediate_pumps: Dictionary = {}) -> void:
	if _root == null:
		return

	var active: Dictionary = {}
	for pos in common_water.keys():
		active[pos] = true
		var cw: Dictionary = common_water[pos]
		var vol := float(cw.get("volume", 0.0))
		var temp_c := float(cw.get("temp_c", 25.0))
		var ratio := clampf(sqrt(maxf(0.0, vol) / 1000000.0), 0.06, 1.0)
		var mesh_inst: MeshInstance3D = _get_or_create_water(pos)
		var h := 0.90 * ratio
		mesh_inst.scale = Vector3(1.0, ratio, 1.0)
		mesh_inst.position = BoardState.grid_to_world(pos) + Vector3(0.0, -0.45 + h * 0.5, 0.0)
		var mat := mesh_inst.material_override as StandardMaterial3D
		if mat:
			var hot_t := clampf((temp_c - 25.0) / 80.0, 0.0, 1.0)
			var base_col := Color(0.12, 0.68, 1.0, 0.72).lerp(Color(0.35, 0.88, 1.0, 0.82), hot_t)
			base_col.a *= _tile_alpha
			mat.albedo_color = base_col

	for pos in _water_nodes.keys():
		if not active.has(pos):
			var dead: Node = _water_nodes[pos]
			_water_nodes.erase(pos)
			if is_instance_valid(dead):
				dead.queue_free()

	for pos in machine_nodes.keys():
		if not tile_temps.has(pos):
			continue
		var node: Node3D = machine_nodes[pos]
		if node.get_child_count() == 0:
			continue
		var mi := node.get_child(0) as MeshInstance3D
		if mi and mi.material_override is StandardMaterial3D:
			var mat := mi.material_override as StandardMaterial3D
			var heat_t := clampf((float(tile_temps[pos]) - 25.0) / 175.0, 0.0, 1.0)
			mat.emission_enabled = heat_t > 0.02
			mat.emission = Color(1.0, 0.35, 0.05)
			mat.emission_energy_multiplier = heat_t * 1.4

	for pos in _ipump_nodes.keys():
		if not intermediate_pumps.has(pos):
			var dead_ip: Node = _ipump_nodes[pos]
			_ipump_nodes.erase(pos)
			if is_instance_valid(dead_ip):
				dead_ip.queue_free()
	for pos: Vector2i in intermediate_pumps.keys():
		var part: BoardState.PartInstance = intermediate_pumps[pos]
		if not _ipump_nodes.has(pos) or not is_instance_valid(_ipump_nodes[pos]):
			var node := PartMeshFactory.create_part_node(part)
			node.position = BoardState.grid_to_world(pos) + Vector3(0.0, 0.0, 1.0)
			_root.add_child(node)
			_ipump_nodes[pos] = node
	_apply_alphas()


func set_layer_alphas(tile_alpha: float, interm_alpha: float) -> void:
	_tile_alpha = tile_alpha
	_interm_alpha = interm_alpha
	_apply_alphas()


func _apply_alphas() -> void:
	for mi: MeshInstance3D in _water_nodes.values():
		if is_instance_valid(mi) and mi.material_override is StandardMaterial3D:
			var mat := mi.material_override as StandardMaterial3D
			mat.albedo_color.a = 0.75 * _tile_alpha
	for node: Node3D in _ipump_nodes.values():
		if is_instance_valid(node):
			_set_node_alpha(node, _interm_alpha)


static func _set_node_alpha(node: Node, alpha: float) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
			if mat:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
				mat.albedo_color.a = alpha
		_set_node_alpha(child, alpha)


func _get_or_create_water(pos: Vector2i) -> MeshInstance3D:
	if _water_nodes.has(pos) and is_instance_valid(_water_nodes[pos]):
		return _water_nodes[pos]
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.92, 0.90, 0.56)
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.12, 0.68, 1.0, 0.72)
	mat.roughness = 0.15
	mi.material_override = mat
	_root.add_child(mi)
	_water_nodes[pos] = mi
	return mi
