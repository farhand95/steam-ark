class_name PartMeshFactory
extends RefCounted

## Procedural 3D mesh builders for 1x1 pipes/valves, 2x1 Inlet->Outlet machines,
## directional port markers, coupling flanges, condenser pips, and temp-colored packets.


static func _make_box_mesh(sz: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = sz
	mi.mesh = box
	mi.material_override = mat
	return mi


static func create_part_node(part: BoardState.PartInstance) -> Node3D:
	var root := Node3D.new()
	var def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(part.part_id, null)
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
			_add_io_marker(root, Vector3(0.0, -0.36, 0.0), false)
		"pump":
			var body := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.30
			cyl.bottom_radius = 0.38
			cyl.height = 0.58
			body.mesh = cyl
			body.material_override = mat
			root.add_child(body)
			var grille := MeshInstance3D.new()
			var g_box := BoxMesh.new()
			g_box.size = Vector3(0.72, 0.16, 0.44)
			grille.mesh = g_box
			grille.position = Vector3(0.0, 0.24, 0.0)
			var g_mat := StandardMaterial3D.new()
			g_mat.albedo_color = Color(0.82, 0.65, 0.22)
			g_mat.roughness = 0.35
			grille.material_override = g_mat
			root.add_child(grille)
			_add_io_marker(root, Vector3(0.0, 0.0, 0.28), false)
		"boiler":
			var body := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.82, 0.82, 0.46)
			body.mesh = box
			mat.emission_enabled = true
			mat.emission = Color(0.9, 0.3, 0.05)
			mat.emission_energy_multiplier = 0.6
			body.material_override = mat
			root.add_child(body)
		"metal_block":
			var body := _make_box_mesh(Vector3(0.94, 0.94, 0.64), mat)
			mat.metallic = 0.72
			mat.roughness = 0.25
			root.add_child(body)
		"insulator_block":
			mat.roughness = 0.88
			root.add_child(_make_box_mesh(Vector3(0.94, 0.94, 0.64), mat))
			var c_mat := StandardMaterial3D.new()
			c_mat.albedo_color = Color(0.16, 0.14, 0.22)
			c_mat.roughness = 0.95
			root.add_child(_make_box_mesh(Vector3(0.64, 0.64, 0.68), c_mat))
		"fire_pit":
			var b_mat := StandardMaterial3D.new()
			b_mat.albedo_color = Color(0.24, 0.18, 0.16)
			b_mat.roughness = 0.75
			var base := _make_box_mesh(Vector3(0.84, 0.46, 0.56), b_mat)
			base.position = Vector3(0.0, -0.2, 0.0)
			root.add_child(base)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.45, 0.08)
			mat.emission_energy_multiplier = 1.4
			var flame := _make_box_mesh(Vector3(0.56, 0.34, 0.38), mat)
			flame.position = Vector3(0.0, 0.18, 0.0)
			root.add_child(flame)
		"layer_pump_fwd", "layer_pump_bwd":
			var ring := _make_box_mesh(Vector3(0.76, 0.76, 0.42), mat)
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 0.55
			root.add_child(ring)
			var arrow_z := 0.26 if part.part_id == "layer_pump_fwd" else -0.26
			_add_io_marker(root, Vector3(0.0, 0.0, arrow_z), false)
		"overclock_boiler":
			var furnace := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.86, 0.86, 0.52)
			furnace.mesh = box
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.2, 0.75)
			mat.emission_energy_multiplier = 0.8
			furnace.material_override = mat
			root.add_child(furnace)
			var trim := MeshInstance3D.new()
			var t_box := BoxMesh.new()
			t_box.size = Vector3(0.88, 0.14, 0.54)
			trim.mesh = t_box
			trim.position = Vector3(0.0, 0.36, 0.0)
			var t_mat := StandardMaterial3D.new()
			t_mat.albedo_color = Color(1.0, 0.85, 0.2)
			trim.material_override = t_mat
			root.add_child(trim)
		"turbine":
			var housing := MeshInstance3D.new()
			var h_cyl_body := CylinderMesh.new()
			h_cyl_body.top_radius = 0.40
			h_cyl_body.bottom_radius = 0.40
			h_cyl_body.height = 0.36
			housing.mesh = h_cyl_body
			housing.rotation_degrees.x = 90.0
			housing.position = Vector3(0.0, 0.0, -0.06)
			housing.material_override = mat
			root.add_child(housing)

			var rotor := Node3D.new()
			rotor.name = "Rotor"
			rotor.position = Vector3(0.0, 0.0, 0.20)
			var r_mat := mat.duplicate() as StandardMaterial3D
			r_mat.albedo_color = Color(1.0, 0.9, 0.35)
			var hub := MeshInstance3D.new()
			var h_cyl := CylinderMesh.new()
			h_cyl.top_radius = 0.14
			h_cyl.bottom_radius = 0.14
			h_cyl.height = 0.20
			hub.mesh = h_cyl
			hub.rotation_degrees.x = 90.0
			hub.material_override = r_mat
			rotor.add_child(hub)
			for angle in [0.0, 90.0]:
				var blade := MeshInstance3D.new()
				var b_box := BoxMesh.new()
				b_box.size = Vector3(0.72, 0.14, 0.16)
				blade.mesh = b_box
				blade.rotation_degrees.z = angle
				blade.material_override = r_mat
				rotor.add_child(blade)
			root.add_child(rotor)
		"condenser":
			var block := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.82, 0.82, 0.46)
			block.mesh = box
			block.material_override = mat
			root.add_child(block)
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

	return root


static func _add_io_marker(parent: Node3D, pos: Vector3, is_inlet: bool) -> void:
	var marker := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.34, 0.12) if is_inlet else Vector3(0.26, 0.22, 0.12)
	marker.mesh = box
	marker.position = pos
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color(0.35, 0.92, 1.0) if is_inlet else Color(1.0, 0.62, 0.15)
	m_mat.emission_enabled = true
	m_mat.emission = m_mat.albedo_color
	m_mat.emission_energy_multiplier = 0.65
	marker.material_override = m_mat
	parent.add_child(marker)


static func _build_elbow_mesh(root: Node3D, mat: StandardMaterial3D, rot_val: int) -> void:
	var arm_cyl := CylinderMesh.new()
	arm_cyl.top_radius = 0.18
	arm_cyl.bottom_radius = 0.18
	arm_cyl.height = 0.45
	var joint_sphere := SphereMesh.new()
	joint_sphere.radius = 0.22
	joint_sphere.height = 0.44
	var joint := MeshInstance3D.new()
	joint.mesh = joint_sphere
	joint.material_override = mat.duplicate()
	root.add_child(joint)

	var arm_dirs: Array[Vector2] = []
	match posmod(rot_val, 4):
		0: arm_dirs = [Vector2(0, 1), Vector2(1, 0)]
		1: arm_dirs = [Vector2(0, -1), Vector2(1, 0)]
		2: arm_dirs = [Vector2(0, -1), Vector2(-1, 0)]
		3: arm_dirs = [Vector2(0, 1), Vector2(-1, 0)]

	for d in arm_dirs:
		var arm := MeshInstance3D.new()
		arm.mesh = arm_cyl
		arm.material_override = mat.duplicate()
		arm.position = Vector3(d.x * 0.225, d.y * 0.225, 0.0)
		if absf(d.x) > 0.5:
			arm.rotation_degrees.z = 90.0
		root.add_child(arm)

	var flow := MeshInstance3D.new()
	flow.name = "FlowIndicator"
	var f_sphere := SphereMesh.new()
	f_sphere.radius = 0.25
	f_sphere.height = 0.50
	flow.mesh = f_sphere
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_color = Color(0.45, 0.50, 0.56)
	f_mat.roughness = 0.4
	flow.material_override = f_mat
	root.add_child(flow)


static func _build_straight_pipe_mesh(root: Node3D, mat: StandardMaterial3D, rot_val: int) -> void:
	var conduit := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.19
	cyl.bottom_radius = 0.19
	cyl.height = 0.90
	conduit.mesh = cyl
	conduit.material_override = mat.duplicate()
	conduit.rotation_degrees.z = 90.0 if posmod(rot_val, 2) == 0 else 0.0
	root.add_child(conduit)

	var collar := MeshInstance3D.new()
	var c_cyl := CylinderMesh.new()
	c_cyl.top_radius = 0.24
	c_cyl.bottom_radius = 0.24
	c_cyl.height = 0.24
	collar.name = "FlowIndicator"
	collar.mesh = c_cyl
	var c_mat := StandardMaterial3D.new()
	c_mat.albedo_color = Color(0.45, 0.50, 0.56)
	c_mat.roughness = 0.4
	collar.material_override = c_mat
	collar.rotation_degrees.z = conduit.rotation_degrees.z
	root.add_child(collar)


static func create_inlet_connector() -> Node3D:
	var root := Node3D.new()
	var collar := MeshInstance3D.new()
	var oct := CylinderMesh.new()
	oct.radial_segments = 8
	oct.top_radius = 0.30
	oct.bottom_radius = 0.30
	oct.height = 0.18
	collar.mesh = oct
	collar.rotation_degrees.x = 90.0
	var c_mat := StandardMaterial3D.new()
	c_mat.albedo_color = Color(0.32, 0.90, 1.0)
	c_mat.emission_enabled = true
	c_mat.emission = Color(0.20, 0.75, 0.95)
	c_mat.emission_energy_multiplier = 0.45
	collar.material_override = c_mat
	root.add_child(collar)

	var gasket := MeshInstance3D.new()
	var g_cyl := CylinderMesh.new()
	g_cyl.radial_segments = 8
	g_cyl.top_radius = 0.21
	g_cyl.bottom_radius = 0.21
	g_cyl.height = 0.22
	gasket.mesh = g_cyl
	gasket.rotation_degrees.x = 90.0
	var g_mat := StandardMaterial3D.new()
	g_mat.albedo_color = Color(0.92, 0.96, 1.0)
	gasket.material_override = g_mat
	root.add_child(gasket)
	return root


static func create_outlet_connector() -> Node3D:
	var root := Node3D.new()
	var manifold := MeshInstance3D.new()
	var hex := CylinderMesh.new()
	hex.radial_segments = 6
	hex.top_radius = 0.32
	hex.bottom_radius = 0.25
	hex.height = 0.20
	manifold.mesh = hex
	manifold.rotation_degrees.x = 90.0
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color(1.0, 0.65, 0.16)
	m_mat.emission_enabled = true
	m_mat.emission = Color(0.95, 0.55, 0.10)
	m_mat.emission_energy_multiplier = 0.45
	manifold.material_override = m_mat
	root.add_child(manifold)

	var flange := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.48, 0.24, 0.16)
	flange.mesh = box
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_color = Color(0.25, 0.85, 0.45)
	flange.material_override = f_mat
	root.add_child(flange)
	return root


static func attach_condenser_pips(machine_node: Node3D) -> Array[MeshInstance3D]:
	var pips: Array[MeshInstance3D] = []
	var pip_box := BoxMesh.new()
	pip_box.size = Vector3(0.22, 0.14, 0.08)
	for i in range(2):
		var pip := MeshInstance3D.new()
		pip.mesh = pip_box
		pip.position = Vector3(-0.16 + float(i) * 0.32, -0.22, 0.25)
		var p_mat := StandardMaterial3D.new()
		p_mat.albedo_color = Color(0.12, 0.16, 0.20)
		p_mat.roughness = 0.4
		pip.material_override = p_mat
		machine_node.add_child(pip)
		pips.append(pip)
	return pips


static func update_condenser_pips(pips: Array, current_mass: int) -> void:
	var lit_count := 2 if current_mass >= 5 else (1 if current_mass >= 2 else 0)
	for i in range(pips.size()):
		var pip: MeshInstance3D = pips[i]
		if not is_instance_valid(pip):
			continue
		var mat := pip.material_override as StandardMaterial3D
		if mat:
			if i < lit_count:
				mat.albedo_color = Color(0.25, 0.92, 1.0)
				mat.emission_enabled = true
				mat.emission = Color(0.25, 0.92, 1.0)
				mat.emission_energy_multiplier = 0.9
			else:
				mat.albedo_color = Color(0.12, 0.16, 0.20)
				mat.emission_enabled = false


static func create_packet_node(pkt: BoardState.WaterPacket) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.48
	inst.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.25
	inst.material_override = mat
	update_packet_visual(inst, pkt)
	return inst


static func update_packet_visual(node: MeshInstance3D, pkt: BoardState.WaterPacket) -> void:
	var mat := node.material_override as StandardMaterial3D
	if not mat:
		return
	var mult_scale := 1.18 if pkt.power_mult >= 3 else 1.0
	mat.emission_enabled = false
	match pkt.state:
		PartRegistry.State.ICE:
			mat.albedo_color = Color(0.75, 0.92, 1.0, 0.95)
			node.scale = Vector3(0.95, 0.95, 0.95) * mult_scale
		PartRegistry.State.WATER:
			mat.albedo_color = Color(0.15, 0.62, 1.0, 0.92)
			node.scale = Vector3(1.0, 1.0, 1.0) * mult_scale
		PartRegistry.State.STEAM:
			if pkt.superheated:
				mat.albedo_color = Color(1.0, 0.78, 0.95, 1.0)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.55, 0.92)
				mat.emission_energy_multiplier = 0.65
				node.scale = Vector3(0.85, 0.85, 0.85) * mult_scale
			elif pkt.temp_c >= ThermalRules.TURBINE_MIN_TEMP_C:
				mat.albedo_color = Color(1.0, 0.96, 0.86, 1.0)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.88, 0.62)
				mat.emission_energy_multiplier = 0.38
				node.scale = Vector3(1.05, 1.05, 1.05) * mult_scale
			else:
				mat.albedo_color = Color(0.55, 0.60, 0.66, 1.0)
				node.scale = Vector3(0.92, 0.92, 0.92) * mult_scale
