class_name BoardLayerStack
extends RefCounted

## Manages one BoardView3D per unlocked tile layer (z = i * 2.0) and handles
## active/inactive layer dimming and cross-layer world-state syncing.

var views: Array[BoardView3D] = []


func ensure_layers(max_layers: int, base_view: BoardView3D) -> void:
	if views.is_empty():
		base_view.position.z = 0.0
		views.append(base_view)
	var parent := base_view.get_parent()
	while views.size() < max_layers:
		var idx := views.size()
		var bv := BoardView3D.new()
		bv.name = "Board3D_%d" % idx
		bv.spawn_environment = false
		bv.position = Vector3(0.0, 0.0, float(idx) * 2.0)
		parent.add_child(bv)
		views.append(bv)
	for i in range(views.size()):
		views[i].visible = i < max_layers


func get_active_view(sim: ThermoSim) -> BoardView3D:
	if views.is_empty():
		return null
	return views[clampi(sim.active_layer_idx, 0, views.size() - 1)]


func apply_dimming(sim: ThermoSim) -> void:
	for i in range(mini(sim.max_layers, views.size())):
		var tile_dimmed := sim.viewing_intermediate or (i != sim.active_layer_idx)
		var interm_dimmed := (not sim.viewing_intermediate) or (i != sim.active_layer_idx)
		views[i].set_layer_dimming(tile_dimmed, interm_dimmed)


func sync_all_boards(sim: ThermoSim) -> void:
	for i in range(mini(sim.max_layers, views.size())):
		var st := sim.get_layer_state(i)
		views[i].sync_board(st.board)
		views[i].sync_world_state(st.common_water, st.tile_temps, st.intermediate_pumps)
	apply_dimming(sim)


func sync_all_packets(sim: ThermoSim, dur: float) -> void:
	for i in range(mini(sim.max_layers, views.size())):
		var st := sim.get_layer_state(i)
		views[i].sync_packets(st.packets, dur)
		views[i].sync_world_state(st.common_water, st.tile_temps, st.intermediate_pumps)


func sync_all_world_states(sim: ThermoSim) -> void:
	for i in range(mini(sim.max_layers, views.size())):
		var st := sim.get_layer_state(i)
		views[i].sync_world_state(st.common_water, st.tile_temps, st.intermediate_pumps)


func clear_all_packets() -> void:
	for bv in views:
		bv.clear_packets()


func set_pipe_xray(enabled: bool) -> void:
	for bv in views:
		bv.set_pipe_xray(enabled)


func apply_theme(theme_id: String, dir_light: DirectionalLight3D = null) -> void:
	if not views.is_empty():
		views[0].apply_theme(theme_id, dir_light)
