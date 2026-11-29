class_name PipeMeshFactory
extends RefCounted

## 3D mesh builders for 1-Way Check Valve, 3-Way T-Pipe, and live Pipe Flow Arrows.


static func build_check_valve_mesh(root: Node3D, mat: StandardMaterial3D, rot_val: int) -> void:
	var conduit := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.19
	cyl.bottom_radius = 0.19
	cyl.height = 0.90
	conduit.mesh = cyl
	conduit.rotation_degrees.z = 90.0
	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_color = Color(0.50, 0.55, 0.62)
	p_mat.roughness = 0.45
	conduit.material_override = p_mat
	root.add_child(conduit)

	var body := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(0.42, 0.46, 0.26)
	body.mesh = b_box
	body.material_override = mat.duplicate()
	root.add_child(body)

	var arrow := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.16
	cone.height = 0.28
	arrow.mesh = cone
	arrow.rotation_degrees.z = -90.0
	arrow.position = Vector3(0.04, 0.0, 0.18)
	var a_mat := StandardMaterial3D.new()
	a_mat.albedo_color = Color(0.98, 0.85, 0.22)
	a_mat.emission_enabled = true
	a_mat.emission = Color(0.95, 0.80, 0.15)
	a_mat.emission_energy_multiplier = 0.55
	arrow.material_override = a_mat
	root.add_child(arrow)

	var collar := MeshInstance3D.new()
	collar.name = "FlowIndicator"
	var c_cyl := CylinderMesh.new()
	c_cyl.top_radius = 0.23
	c_cyl.bottom_radius = 0.23
	c_cyl.height = 0.14
	collar.mesh = c_cyl
	collar.rotation_degrees.z = 90.0
	collar.position = Vector3(-0.22, 0.0, 0.0)
	var c_mat := StandardMaterial3D.new()
	c_mat.albedo_color = Color(0.45, 0.50, 0.56)
	c_mat.roughness = 0.4
	collar.material_override = c_mat
	root.add_child(collar)

	root.rotation_degrees.z = -90.0 * float(posmod(rot_val, 4))


static func create_pipe_run_node(run: BoardState.PipeRun) -> Node3D:
	var root := Node3D.new()
	if run.cells.size() < 2:
		return root
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.58, 0.65, 0.74)
	mat.roughness = 0.35
	mat.metallic = 0.35

	var tube := CylinderMesh.new()
	tube.top_radius = 0.085
	tube.bottom_radius = 0.085
	tube.height = 1.0

	var joint_mesh := SphereMesh.new()
	joint_mesh.radius = 0.095
	joint_mesh.height = 0.19

	for i in range(run.cells.size() - 1):
		var a := BoardState.grid_to_world(run.cells[i])
		var b := BoardState.grid_to_world(run.cells[i + 1])
		var seg := MeshInstance3D.new()
		seg.mesh = tube
		seg.material_override = mat
		seg.position = (a + b) * 0.5
		if absf(b.x - a.x) > 0.5:
			seg.rotation_degrees.z = 90.0
		root.add_child(seg)

		if i > 0:
			var joint := MeshInstance3D.new()
			joint.mesh = joint_mesh
			joint.material_override = mat
			joint.position = a
			root.add_child(joint)

	# Suction intake collar at cells[0]
	var collar := MeshInstance3D.new()
	var c_cyl := CylinderMesh.new()
	c_cyl.top_radius = 0.16
	c_cyl.bottom_radius = 0.16
	c_cyl.height = 0.14
	collar.mesh = c_cyl
	collar.rotation_degrees.x = 90.0
	collar.position = BoardState.grid_to_world(run.cells[0])
	var c_mat := StandardMaterial3D.new()
	c_mat.albedo_color = Color(0.20, 0.82, 0.78)
	collar.material_override = c_mat
	root.add_child(collar)

	# Nozzle tip at cells[-1]
	var nozzle := MeshInstance3D.new()
	var n_cone := CylinderMesh.new()
	n_cone.top_radius = 0.07
	n_cone.bottom_radius = 0.14
	n_cone.height = 0.18
	nozzle.mesh = n_cone
	nozzle.position = BoardState.grid_to_world(run.cells[-1])
	var d: Vector2i = run.cells[-1] - run.cells[-2]
	if d == Vector2i(1, 0): nozzle.rotation_degrees.z = -90.0
	elif d == Vector2i(-1, 0): nozzle.rotation_degrees.z = 90.0
	elif d == Vector2i(0, 1): nozzle.rotation_degrees.z = 180.0
	var n_mat := StandardMaterial3D.new()
	n_mat.albedo_color = Color(0.95, 0.65, 0.18)
	nozzle.material_override = n_mat
	root.add_child(nozzle)
	return root


static func create_flow_arrow(dir: Vector2i) -> MeshInstance3D:
	var arrow := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.13
	cone.height = 0.24
	arrow.mesh = cone
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.95, 1.0, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.88, 1.0)
	mat.emission_energy_multiplier = 0.95
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow.material_override = mat
	if dir == Vector2i(1, 0):
		arrow.rotation_degrees.z = -90.0
	elif dir == Vector2i(-1, 0):
		arrow.rotation_degrees.z = 90.0
	elif dir == Vector2i(0, 1):
		arrow.rotation_degrees.z = 180.0
	return arrow
