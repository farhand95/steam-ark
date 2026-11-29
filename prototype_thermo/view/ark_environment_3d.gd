class_name ArkEnvironment3D
extends Node3D

## Builds and themes the Flooded-Earth Ark compartment: deck floor, side/ceiling bulkheads,
## submerged ocean portholes, 10x10 grid backdrop, and bolted locked hull plates.

var _ark_root: Node3D
var _grid_root: Node3D

var _floor_cells: Dictionary = {} # Vector2i -> MeshInstance3D
var _locked_rivets: Dictionary = {} # Vector2i -> Node3D

var _mat_even: StandardMaterial3D
var _mat_odd: StandardMaterial3D
var _mat_locked: StandardMaterial3D
var _mat_bulkhead_trim: StandardMaterial3D
var _mat_porthole_glow: StandardMaterial3D
var _last_unlocked_rect: Rect2i = Rect2i(2, 2, 6, 6)


func _ready() -> void:
	_ark_root = Node3D.new()
	_ark_root.name = "ArkCompartment"
	add_child(_ark_root)

	_grid_root = Node3D.new()
	_grid_root.name = "GridBackdrop"
	add_child(_grid_root)

	_init_materials()
	_build_ark_compartment()
	_build_grid_backdrop()


func _process(_delta: float) -> void:
	if _mat_porthole_glow:
		_mat_porthole_glow.emission_energy_multiplier = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.0018)


func _init_materials() -> void:
	_mat_even = StandardMaterial3D.new()
	_mat_even.albedo_color = Color(0.15, 0.17, 0.23)
	_mat_even.roughness = 0.85

	_mat_odd = StandardMaterial3D.new()
	_mat_odd.albedo_color = Color(0.18, 0.21, 0.28)
	_mat_odd.roughness = 0.85

	_mat_locked = StandardMaterial3D.new()
	_mat_locked.albedo_color = Color(0.055, 0.06, 0.08)
	_mat_locked.roughness = 0.95

	_mat_bulkhead_trim = StandardMaterial3D.new()
	_mat_bulkhead_trim.albedo_color = Color(0.88, 0.68, 0.12)
	_mat_bulkhead_trim.roughness = 0.6

	_mat_porthole_glow = StandardMaterial3D.new()
	_mat_porthole_glow.albedo_color = Color(0.08, 0.42, 0.62)
	_mat_porthole_glow.roughness = 0.2
	_mat_porthole_glow.emission_enabled = true
	_mat_porthole_glow.emission = Color(0.08, 0.58, 0.82)
	_mat_porthole_glow.emission_energy_multiplier = 0.85


func _build_ark_compartment() -> void:
	var steel_dark := StandardMaterial3D.new()
	steel_dark.albedo_color = Color(0.11, 0.13, 0.16)
	steel_dark.roughness = 0.78

	var steel_mid := StandardMaterial3D.new()
	steel_mid.albedo_color = Color(0.19, 0.22, 0.27)
	steel_mid.roughness = 0.65

	var hull_wall_mat := StandardMaterial3D.new()
	hull_wall_mat.albedo_color = Color(0.06, 0.08, 0.11)
	hull_wall_mat.roughness = 0.9

	var black_mat := StandardMaterial3D.new()
	black_mat.albedo_color = Color(0.05, 0.05, 0.06)
	black_mat.roughness = 0.8

	var wall := MeshInstance3D.new()
	var wall_box := BoxMesh.new()
	wall_box.size = Vector3(32.0, 22.0, 0.3)
	wall.mesh = wall_box
	wall.material_override = hull_wall_mat
	wall.position = Vector3(4.5, -4.5, -1.8)
	_ark_root.add_child(wall)

	var rib_box := BoxMesh.new()
	rib_box.size = Vector3(0.32, 22.0, 0.28)
	for rx in [-3.5, -1.0, 1.5, 4.5, 7.5, 10.0, 12.5]:
		var rib := MeshInstance3D.new()
		rib.mesh = rib_box
		rib.material_override = steel_dark
		rib.position = Vector3(rx, -4.5, -1.55)
		_ark_root.add_child(rib)

	var porthole_ring := TorusMesh.new()
	porthole_ring.inner_radius = 0.62
	porthole_ring.outer_radius = 0.82
	var porthole_glass := CylinderMesh.new()
	porthole_glass.top_radius = 0.64
	porthole_glass.bottom_radius = 0.64
	porthole_glass.height = 0.12

	for px in [-1.9, 10.9]:
		var ph := Node3D.new()
		ph.position = Vector3(px, -1.6, -1.48)
		var glass := MeshInstance3D.new()
		glass.mesh = porthole_glass
		glass.rotation_degrees.x = 90.0
		glass.material_override = _mat_porthole_glow
		ph.add_child(glass)
		var frame := MeshInstance3D.new()
		frame.mesh = porthole_ring
		frame.rotation_degrees.x = 90.0
		frame.material_override = steel_mid
		ph.add_child(frame)
		_ark_root.add_child(ph)

	var deck_slab := MeshInstance3D.new()
	var deck_box := BoxMesh.new()
	deck_box.size = Vector3(26.0, 0.7, 12.5)
	deck_slab.mesh = deck_box
	deck_slab.material_override = steel_dark
	deck_slab.position = Vector3(5.0, -10.35, 3.75)
	_ark_root.add_child(deck_slab)

	var seam_box := BoxMesh.new()
	seam_box.size = Vector3(0.08, 0.04, 12.0)
	for sx in range(-6, 16):
		var seam := MeshInstance3D.new()
		seam.mesh = seam_box
		seam.material_override = steel_mid
		seam.position = Vector3(float(sx) + 0.5, -9.99, 3.75)
		_ark_root.add_child(seam)

	var side_wall_box := BoxMesh.new()
	side_wall_box.size = Vector3(0.45, 12.5, 3.8)
	var left_wall := MeshInstance3D.new()
	left_wall.mesh = side_wall_box
	left_wall.material_override = hull_wall_mat
	left_wall.position = Vector3(-2.0, -3.75, -0.1)
	_ark_root.add_child(left_wall)

	var right_wall_box := BoxMesh.new()
	right_wall_box.size = Vector3(0.45, 12.5, 6.0)
	var right_wall := MeshInstance3D.new()
	right_wall.mesh = right_wall_box
	right_wall.material_override = hull_wall_mat
	right_wall.position = Vector3(10.8, -3.75, 1.0)
	_ark_root.add_child(right_wall)

	var side_rib_box := BoxMesh.new()
	side_rib_box.size = Vector3(0.18, 12.5, 0.28)
	for rz in [-1.2, 0.4]:
		var l_rib := MeshInstance3D.new()
		l_rib.mesh = side_rib_box
		l_rib.material_override = steel_mid
		l_rib.position = Vector3(-1.72, -3.75, rz)
		_ark_root.add_child(l_rib)
	for rz in [-1.2, 0.4, 2.0]:
		var r_rib := MeshInstance3D.new()
		r_rib.mesh = side_rib_box
		r_rib.material_override = steel_mid
		r_rib.position = Vector3(10.52, -3.75, rz)
		_ark_root.add_child(r_rib)

	var ceiling := MeshInstance3D.new()
	var ceiling_box := BoxMesh.new()
	ceiling_box.size = Vector3(13.2, 0.65, 4.2)
	ceiling.mesh = ceiling_box
	ceiling.material_override = steel_dark
	ceiling.position = Vector3(4.4, 1.85, 0.1)
	_ark_root.add_child(ceiling)

	var h_beam := BoxMesh.new()
	h_beam.size = Vector3(11.0, 0.48, 0.6)
	var v_beam := BoxMesh.new()
	v_beam.size = Vector3(0.48, 10.6, 0.6)
	for by in [0.74, -9.74]:
		var beam := MeshInstance3D.new()
		beam.mesh = h_beam
		beam.material_override = steel_dark
		beam.position = Vector3(4.5, by, -0.1)
		_ark_root.add_child(beam)
	for bx in [-0.74, 9.74]:
		var beam := MeshInstance3D.new()
		beam.mesh = v_beam
		beam.material_override = steel_dark
		beam.position = Vector3(bx, -4.5, -0.1)
		_ark_root.add_child(beam)

	var gusset_box := BoxMesh.new()
	gusset_box.size = Vector3(0.76, 0.76, 0.72)
	for gy in [0.74, -9.74]:
		for gx in [-0.74, 9.74]:
			var gusset := MeshInstance3D.new()
			gusset.mesh = gusset_box
			gusset.material_override = steel_mid
			gusset.position = Vector3(gx, gy, -0.05)
			_ark_root.add_child(gusset)

	var strip_box := BoxMesh.new()
	strip_box.size = Vector3(0.88, 0.14, 0.16)
	for i in range(10):
		var strip := MeshInstance3D.new()
		strip.mesh = strip_box
		strip.material_override = _mat_bulkhead_trim if i % 2 == 0 else black_mat
		strip.position = Vector3(float(i), -9.62, 0.22)
		_ark_root.add_child(strip)


func _build_grid_backdrop() -> void:
	var cell_mesh := BoxMesh.new()
	cell_mesh.size = Vector3(0.92, 0.92, 0.12)
	var rivet_mesh := BoxMesh.new()
	rivet_mesh.size = Vector3(0.11, 0.11, 0.08)
	var rivet_mat := StandardMaterial3D.new()
	rivet_mat.albedo_color = Color(0.24, 0.27, 0.32)
	rivet_mat.roughness = 0.6

	for y in range(PartRegistry.GRID_HEIGHT):
		for x in range(PartRegistry.GRID_WIDTH):
			var pos := Vector2i(x, y)
			var world_pos := BoardState.grid_to_world(pos)
			var cell := MeshInstance3D.new()
			cell.mesh = cell_mesh
			cell.material_override = _mat_locked
			cell.position = world_pos + Vector3(0.0, 0.0, -0.48)
			_grid_root.add_child(cell)
			_floor_cells[pos] = cell

			var rivets := Node3D.new()
			rivets.position = world_pos + Vector3(0.0, 0.0, -0.42)
			for ry in [-0.30, 0.30]:
				for rx in [-0.30, 0.30]:
					var r := MeshInstance3D.new()
					r.mesh = rivet_mesh
					r.material_override = rivet_mat
					r.position = Vector3(rx, ry, 0.0)
					rivets.add_child(r)
			_grid_root.add_child(rivets)
			_locked_rivets[pos] = rivets


func apply_theme(theme_id: String, dir_light: DirectionalLight3D = null) -> void:
	if not _mat_even:
		_init_materials()

	_mat_even.emission_enabled = false
	_mat_odd.emission_enabled = false
	if _mat_bulkhead_trim:
		_mat_bulkhead_trim.emission_enabled = false

	match theme_id:
		"copper":
			_mat_even.albedo_color = Color(0.36, 0.20, 0.12)
			_mat_odd.albedo_color = Color(0.44, 0.25, 0.14)
			_mat_locked.albedo_color = Color(0.10, 0.07, 0.06)
			if _mat_bulkhead_trim:
				_mat_bulkhead_trim.albedo_color = Color(0.88, 0.45, 0.18)
			if dir_light:
				dir_light.light_color = Color(1.0, 0.85, 0.68)
		"cryo":
			_mat_even.albedo_color = Color(0.10, 0.25, 0.36)
			_mat_odd.albedo_color = Color(0.14, 0.32, 0.44)
			_mat_locked.albedo_color = Color(0.04, 0.08, 0.12)
			if _mat_bulkhead_trim:
				_mat_bulkhead_trim.albedo_color = Color(0.28, 0.78, 0.95)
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
			if _mat_bulkhead_trim:
				_mat_bulkhead_trim.albedo_color = Color(0.95, 0.22, 0.82)
				_mat_bulkhead_trim.emission_enabled = true
				_mat_bulkhead_trim.emission = Color(0.95, 0.22, 0.82)
				_mat_bulkhead_trim.emission_energy_multiplier = 0.4
			if dir_light:
				dir_light.light_color = Color(0.92, 0.95, 1.0)
		_:
			_mat_even.albedo_color = Color(0.15, 0.17, 0.23)
			_mat_odd.albedo_color = Color(0.18, 0.21, 0.28)
			_mat_locked.albedo_color = Color(0.055, 0.06, 0.08)
			if _mat_bulkhead_trim:
				_mat_bulkhead_trim.albedo_color = Color(0.88, 0.68, 0.12)
			if dir_light:
				dir_light.light_color = Color.WHITE

	refresh_floor_tiles(_last_unlocked_rect)


func refresh_floor_tiles(unlocked_rect: Rect2i) -> void:
	_last_unlocked_rect = unlocked_rect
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
		if _locked_rivets.has(pos):
			(_locked_rivets[pos] as Node3D).visible = not unlocked
