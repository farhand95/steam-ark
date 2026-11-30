class_name DebugOverlay
extends Control

## Screen-space debug overlay displaying live water molecule telemetry
## (state, temperature, mass, volume) over active packets when debug mode is ON.

var _sim: ThermoSim
var _board_view: BoardView3D
var _camera_rig: CameraRig
var _enabled: bool = false

var _badges: Dictionary = {} # packet_id -> PanelContainer
var _badge_labels: Dictionary = {} # packet_id -> Label
var _badge_styles: Dictionary = {} # PartRegistry.State -> StyleBoxFlat


func setup(p_sim: ThermoSim, p_board_view: BoardView3D, p_camera_rig: CameraRig) -> void:
	_sim = p_sim
	_board_view = p_board_view
	_camera_rig = p_camera_rig
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_init_styles()
	visible = false
	set_process(false)


func set_board_view(p_board_view: BoardView3D) -> void:
	_board_view = p_board_view


func set_debug_enabled(enabled: bool) -> void:
	_enabled = enabled
	visible = enabled
	set_process(enabled)
	if not enabled:
		_clear_badges()


func is_debug_enabled() -> bool:
	return _enabled


func _process(_delta: float) -> void:
	if not _enabled or _sim == null or _board_view == null or _camera_rig == null:
		return

	var active_ids: Dictionary = {}
	var cell_counts: Dictionary = {}

	for pkt in _sim.packets:
		var key := "pkt:%d" % pkt.id
		active_ids[key] = true
		var badge: PanelContainer = _get_or_create_badge(key)
		var lbl: Label = _badge_labels[key]

		var state_name := _format_state(pkt.state)
		var mass_txt := BoardState.WaterPacket.format_mass_si(pkt.mass_g)
		var p_kpa := BlockThermalSolver.get_packet_pressure_kpa(pkt)
		lbl.text = "%s | %.1f°C | %.0f kPa\nM: %s | V: %d cm³" % [state_name, pkt.temp_c, p_kpa, mass_txt, pkt.get_volume_ml()]

		var style: StyleBoxFlat = _badge_styles.get(pkt.state, _badge_styles[PartRegistry.State.WATER])
		badge.add_theme_stylebox_override("panel", style)

		var world_pos := _board_view.position + _board_view.get_packet_world_pos(pkt.id, pkt.pos) + Vector3(0.0, 0.25, 0.15)
		var screen_pos := _camera_rig.world_to_screen(world_pos)
		var stack_idx := int(cell_counts.get(pkt.pos, 0))
		cell_counts[pkt.pos] = stack_idx + 1

		var badge_size := badge.size
		badge.position = screen_pos - Vector2(badge_size.x * 0.5, badge_size.y + 8.0 + float(stack_idx) * (badge_size.y + 8.0))

	for pos in _sim.common_water.keys():
		var cw: Dictionary = _sim.common_water[pos]
		var key := "cw:%d,%d" % [pos.x, pos.y]
		active_ids[key] = true
		var badge: PanelContainer = _get_or_create_badge(key)
		var lbl: Label = _badge_labels[key]
		lbl.text = "Common Water | %.1f°C\nV: %.0f / 1000000 cm³" % [float(cw["temp_c"]), float(cw["volume"])]
		badge.add_theme_stylebox_override("panel", _badge_styles[PartRegistry.State.WATER])
		var screen_pos := _camera_rig.world_to_screen(_board_view.position + BoardState.grid_to_world(pos) + Vector3(0.0, 0.2, 0.15))
		var stack_idx := int(cell_counts.get(pos, 0))
		cell_counts[pos] = stack_idx + 1
		var badge_size := badge.size
		badge.position = screen_pos - Vector2(badge_size.x * 0.5, badge_size.y + 8.0 + float(stack_idx) * (badge_size.y + 8.0))

	for pos in _sim.tile_temps.keys():
		var key := "blk:%d,%d" % [pos.x, pos.y]
		active_ids[key] = true
		var badge: PanelContainer = _get_or_create_badge(key)
		var lbl: Label = _badge_labels[key]
		lbl.text = "Metal | %.1f°C" % float(_sim.tile_temps[pos])
		badge.add_theme_stylebox_override("panel", _badge_styles[PartRegistry.State.STEAM])
		var screen_pos := _camera_rig.world_to_screen(_board_view.position + BoardState.grid_to_world(pos) + Vector3(0.0, 0.2, 0.15))
		var badge_size := badge.size
		badge.position = screen_pos - Vector2(badge_size.x * 0.5, badge_size.y * 0.5)

	for id in _badges.keys():
		if not active_ids.has(id):
			var dead: PanelContainer = _badges[id]
			_badges.erase(id)
			_badge_labels.erase(id)
			if is_instance_valid(dead):
				dead.queue_free()


func _get_or_create_badge(pkt_id: String) -> PanelContainer:
	if _badges.has(pkt_id):
		return _badges[pkt_id]

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 32)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(lbl)

	add_child(panel)
	_badges[pkt_id] = panel
	_badge_labels[pkt_id] = lbl
	return panel


func _clear_badges() -> void:
	for id in _badges.keys():
		var badge: PanelContainer = _badges[id]
		if is_instance_valid(badge):
			badge.queue_free()
	_badges.clear()
	_badge_labels.clear()


func _format_state(state: PartRegistry.State) -> String:
	match state:
		PartRegistry.State.ICE:
			return "Ice"
		PartRegistry.State.STEAM:
			return "Steam"
		_:
			return "Water"


func _init_styles() -> void:
	_badge_styles[PartRegistry.State.WATER] = _make_style(Color(0.2, 0.72, 1.0, 0.9))
	_badge_styles[PartRegistry.State.STEAM] = _make_style(Color(1.0, 0.82, 0.35, 0.9))
	_badge_styles[PartRegistry.State.ICE] = _make_style(Color(0.65, 0.9, 1.0, 0.9))


func _make_style(border_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.84)
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb
