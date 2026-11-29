class_name MachineAnim
extends RefCounted

## Procedural Tween animations for machine triggers (pump, boiler, turbine, condenser, valve, no_pipe).


static func get_primary_mesh(node: Node3D) -> MeshInstance3D:
	for child in node.get_children():
		if child is MeshInstance3D:
			return child
	return null


static func punch_turbine(host: Node, node: Node3D, tick_duration: float) -> void:
	if not is_instance_valid(node):
		return
	var rotor := node.get_node_or_null("Rotor") as Node3D
	var target: Node3D = rotor if rotor != null else node
	var d := clampf(tick_duration, 0.12, 0.7)
	var tw := host.create_tween().set_parallel(true)
	tw.tween_property(target, "scale", Vector3(1.22, 1.22, 1.22), d * 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(target, "rotation_degrees:z", target.rotation_degrees.z + 180.0, d * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(target, "scale", Vector3.ONE, d * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


static func play_trigger(
	host: Node,
	node: Node3D,
	grid_pos: Vector2i,
	part_id: String,
	action: String,
	tick_duration: float,
	valve_charges: Dictionary
) -> void:
	if not is_instance_valid(node):
		return
	var d := clampf(tick_duration, 0.12, 0.7)
	var mi := get_primary_mesh(node)
	var mat := mi.material_override as StandardMaterial3D if mi else null

	if action == "no_pipe":
		var tw := host.create_tween().set_parallel(true)
		tw.tween_property(node, "scale", Vector3(0.92, 0.92, 0.92), d * 0.2)
		if mat:
			var orig_em := mat.emission
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.55, 0.1)
			mat.emission_energy_multiplier = 1.4
			tw.tween_property(mat, "emission_energy_multiplier", 0.2, d * 0.6)
			tw.chain().tween_callback(func(): if is_instance_valid(mi): mat.emission = orig_em)
		tw.chain().tween_property(node, "scale", Vector3.ONE, d * 0.35)
		return

	match part_id:
		"water_tank":
			var tw := host.create_tween()
			tw.tween_property(node, "scale", Vector3(1.12, 0.85, 1.12), d * 0.25).set_ease(Tween.EASE_OUT)
			tw.tween_property(node, "scale", Vector3.ONE, d * 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		"pump":
			var tw := host.create_tween().set_parallel(true)
			tw.tween_property(node, "scale", Vector3(1.20, 0.82, 1.20), d * 0.22).set_ease(Tween.EASE_OUT)
			if mat:
				mat.emission_enabled = true
				mat.emission = Color(0.15, 0.95, 0.88)
				mat.emission_energy_multiplier = 1.8
				tw.tween_property(mat, "emission_energy_multiplier", 0.25, d * 0.6)
			tw.chain().tween_property(node, "scale", Vector3.ONE, d * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		"boiler", "overclock_boiler":
			var base_energy := 0.8 if part_id == "overclock_boiler" else 0.6
			var tw := host.create_tween().set_parallel(true)
			tw.tween_property(node, "scale", Vector3(1.15, 0.90, 1.15), d * 0.24).set_ease(Tween.EASE_OUT)
			if mat:
				mat.emission_enabled = true
				mat.emission_energy_multiplier = 2.2
				tw.tween_property(mat, "emission_energy_multiplier", base_energy, d * 0.65)
			tw.chain().tween_property(node, "scale", Vector3.ONE, d * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		"condenser":
			if action == "absorb":
				if mat:
					mat.emission_enabled = true
					mat.emission = Color(0.25, 0.85, 1.0)
					mat.emission_energy_multiplier = 1.4
					var tw := host.create_tween()
					tw.tween_property(mat, "emission_energy_multiplier", 0.0, d * 0.7)
			else:
				var tw := host.create_tween().set_parallel(true)
				tw.tween_property(node, "scale", Vector3(0.90, 1.15, 0.90), d * 0.25).set_ease(Tween.EASE_OUT)
				if mat:
					mat.emission_enabled = true
					mat.emission = Color(0.35, 0.95, 1.0)
					mat.emission_energy_multiplier = 2.0
					tw.tween_property(mat, "emission_energy_multiplier", 0.0, d * 0.7)
				tw.chain().tween_property(node, "scale", Vector3.ONE, d * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		"pressure_valve":
			if action == "charge":
				var c := mini(3, int(valve_charges.get(grid_pos, 0)) + 1)
				valve_charges[grid_pos] = c
				var s := 1.0 + 0.08 * float(c)
				var tw := host.create_tween().set_parallel(true)
				tw.tween_property(node, "scale", Vector3(s, s, s), d * 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				if mat:
					mat.emission_enabled = true
					mat.emission_energy_multiplier = 0.6 + 0.45 * float(c)
			else:
				valve_charges[grid_pos] = 0
				var tw := host.create_tween().set_parallel(true)
				tw.tween_property(node, "scale", Vector3.ONE, d * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				if mat:
					mat.emission_energy_multiplier = 2.0
					tw.tween_property(mat, "emission_energy_multiplier", 0.35, d * 0.6)
		"turbine":
			if action == "clog":
				var tw := host.create_tween().set_parallel(true)
				tw.tween_property(node, "scale", Vector3(1.12, 0.86, 1.12), d * 0.22).set_ease(Tween.EASE_OUT)
				if mat:
					var orig_col := mat.albedo_color
					mat.albedo_color = Color(1.0, 0.22, 0.22)
					mat.emission_enabled = true
					mat.emission = Color(1.0, 0.15, 0.15)
					mat.emission_energy_multiplier = 1.6
					tw.tween_property(mat, "albedo_color", orig_col, d * 0.7)
					tw.tween_property(mat, "emission_energy_multiplier", 0.0, d * 0.7)
				tw.chain().tween_property(node, "scale", Vector3.ONE, d * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			elif action == "cold":
				var tw := host.create_tween()
				tw.tween_property(node, "scale", Vector3(0.95, 0.95, 0.95), d * 0.25)
				tw.tween_property(node, "scale", Vector3.ONE, d * 0.35)
			else:
				punch_turbine(host, node, tick_duration)
