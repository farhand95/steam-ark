class_name HudController
extends Node

## Thin HUD controller managing TopBar, LeftPanel, BottomPartBar, RightActionRail,
## floating score popups, FailOverlay, and procedural combo chime SFX.

signal hub_requested
signal part_selected(part_id: String)
signal rotate_requested
signal erase_requested
signal layer_toggled(is_pipes: bool)
signal speed_cycled
signal pause_toggled(paused: bool)
signal mute_toggled
signal run_reset_requested
signal drop_requested
signal load_loop_requested
signal sandbox_requested
signal pixel_toggled(enabled: bool)
signal debug_toggled(enabled: bool)
signal board_layer_cycled
signal continue_requested
signal retry_requested

var _hub_btn: Button
var _round_lbl: Label
var _power_lbl: Label
var _tick_lbl: Label
var _quota_lbl: Label
var _pixel_btn: Button
var _debug_btn: Button
var _board_layer_btn: Button
var _continue_banner: Button

var _left_panel_body: PanelContainer
var _left_toggle_btn: Button
var _tooltip_lbl: Label
var _upgrades_lbl: Label
var _popup_layer: Control

var _part_buttons_container: HBoxContainer
var _speed_btn: Button
var _pause_btn: Button
var _mute_btn: Button
var _layer_btn: Button
var _rotate_btn: Button
var _erase_btn: Button
var _run_reset_btn: Button
var _drop_btn: Button
var _load_loop_btn: Button
var _sandbox_btn: Button

var _fail_overlay: ColorRect
var _fail_info_lbl: Label
var _fail_retry_btn: Button
var _fail_hub_btn: Button
var _warning_banner: Label

var _part_buttons: Dictionary = {} # part_id -> Button
var _left_collapsed: bool = false
var _combo_count: int = 0
var _is_muted: bool = false
var _chime_player: AudioStreamPlayer


func bind_ui(ui_root: CanvasLayer) -> void:
	_popup_layer = ui_root.get_node("PopupLayer")
	_hub_btn = ui_root.get_node("TopBar/HubButton")
	_round_lbl = ui_root.get_node("TopBar/RoundLabel")
	_power_lbl = ui_root.get_node("TopBar/PowerLabel")
	_tick_lbl = ui_root.get_node("TopBar/TickLabel")
	_quota_lbl = ui_root.get_node("TopBar/QuotaLabel")
	_pixel_btn = ui_root.get_node("TopBar/PixelButton")
	_debug_btn = ui_root.get_node("TopBar/DebugButton")
	_board_layer_btn = ui_root.get_node("TopBar/BoardLayerButton")
	_continue_banner = ui_root.get_node("ContinueBanner")

	_left_panel_body = ui_root.get_node("LeftPanelContainer/LeftPanel")
	_left_toggle_btn = ui_root.get_node("LeftPanelContainer/LeftToggleButton")
	_tooltip_lbl = ui_root.get_node("LeftPanelContainer/LeftPanel/VBox/TooltipLabel")
	_upgrades_lbl = ui_root.get_node("LeftPanelContainer/LeftPanel/VBox/UpgradesLabel")

	_part_buttons_container = ui_root.get_node("BottomPartBar/PartButtons")
	_speed_btn = ui_root.get_node("RightActionRail/SpeedAudioRow/SpeedButton")
	_mute_btn = ui_root.get_node("RightActionRail/SpeedAudioRow/MuteButton")
	_layer_btn = ui_root.get_node("RightActionRail/LayerButton")
	_rotate_btn = ui_root.get_node("RightActionRail/RotateButton")
	_erase_btn = ui_root.get_node("RightActionRail/EraseButton")
	_run_reset_btn = ui_root.get_node("RightActionRail/RunResetButton")
	_pause_btn = ui_root.get_node("RightActionRail/PauseButton")
	_drop_btn = ui_root.get_node("RightActionRail/DropButton")
	_load_loop_btn = ui_root.get_node("RightActionRail/UtilityRow/LoadLoopButton")
	_sandbox_btn = ui_root.get_node("RightActionRail/UtilityRow/SandboxButton")

	_fail_overlay = ui_root.get_node("FailOverlay")
	_fail_info_lbl = ui_root.get_node("FailOverlay/Panel/VBox/InfoLabel")
	_fail_retry_btn = ui_root.get_node("FailOverlay/Panel/VBox/Buttons/RetryButton")
	_fail_hub_btn = ui_root.get_node("FailOverlay/Panel/VBox/Buttons/HubReturnButton")

	_setup_chime_audio()
	_build_part_buttons()
	_build_warning_banner(ui_root)

	_hub_btn.pressed.connect(func(): hub_requested.emit())
	_left_toggle_btn.pressed.connect(_on_left_toggle_pressed)
	_pixel_btn.toggled.connect(_on_pixel_toggled)
	_debug_btn.toggled.connect(_on_debug_toggled)
	_board_layer_btn.pressed.connect(func(): board_layer_cycled.emit())
	_speed_btn.pressed.connect(func(): speed_cycled.emit())
	_pause_btn.toggled.connect(func(on: bool): _pause_btn.text = "Paused" if on else "Pause"; pause_toggled.emit(on))
	_mute_btn.pressed.connect(func(): mute_toggled.emit())
	_layer_btn.toggled.connect(func(on: bool): layer_toggled.emit(on))
	_rotate_btn.pressed.connect(func(): rotate_requested.emit())
	_erase_btn.pressed.connect(func(): erase_requested.emit())
	_run_reset_btn.pressed.connect(func(): run_reset_requested.emit())
	_drop_btn.pressed.connect(func(): drop_requested.emit())
	_load_loop_btn.pressed.connect(func(): load_loop_requested.emit())
	_sandbox_btn.pressed.connect(func(): sandbox_requested.emit())
	_continue_banner.pressed.connect(func(): continue_requested.emit())
	_fail_retry_btn.pressed.connect(func(): retry_requested.emit())
	_fail_hub_btn.pressed.connect(func(): hub_requested.emit())


func is_pixel_pressed() -> bool:
	return _pixel_btn.button_pressed


func set_pixel_label(enabled: bool) -> void:
	_pixel_btn.text = "Pixel: ON" if enabled else "Pixel: OFF"


func set_layer_state(is_pipes: bool) -> void:
	_layer_btn.set_pressed_no_signal(is_pipes)
	_layer_btn.text = "Layer: Pipes" if is_pipes else "Layer: Machines"


func show_continue_banner(text: String) -> void:
	_continue_banner.text = text
	_continue_banner.show()


func hide_continue_banner() -> void:
	_continue_banner.hide()


func show_warning_banner(msg: String) -> void:
	if _warning_banner:
		_warning_banner.text = "⚠ " + msg
		_warning_banner.show()


func hide_warning_banner() -> void:
	if _warning_banner:
		_warning_banner.hide()


func show_fail_overlay(final_power: int, quota: int) -> void:
	_fail_info_lbl.text = "Scored %d / Quota %d" % [final_power, quota]
	_fail_overlay.show()


func hide_fail_overlay() -> void:
	_fail_overlay.hide()


func reset_combo() -> void:
	_combo_count = 0


func play_combo_chime() -> void:
	if _is_muted or not _chime_player:
		return
	var semitones := mini(_combo_count, 12)
	var freq := 440.0 * pow(2.0, float(semitones) / 12.0)
	_combo_count += 1

	_chime_player.play()
	var playback := _chime_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if not playback:
		return
	var mix_rate := 22050.0
	var sample_count := int(mix_rate * 0.14)
	var frames_avail := mini(playback.get_frames_available(), sample_count)
	for i in range(frames_avail):
		var t := float(i) / mix_rate
		var sample := sin(TAU * freq * t) * exp(-t * 22.0) * 0.45
		playback.push_frame(Vector2(sample, sample))


func spawn_score_popup(screen_pos: Vector2, points: int) -> void:
	spawn_status_popup(screen_pos, "+%d" % points, Color(1.0, 0.92, 0.25), 28)


func spawn_status_popup(screen_pos: Vector2, text: String, color: Color, font_size: int = 22) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.position = screen_pos - Vector2(24, 14)
	_popup_layer.add_child(lbl)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 48.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func update_top_bar(
	mode: int,
	run_state: BoardState.RunState,
	sim: ThermoSim,
	home_credits_per_min: float,
	round_won_pending: bool
) -> void:
	_power_lbl.text = "Power: %d" % sim.power_score
	_board_layer_btn.text = "Interm: %d↔%d" % [sim.active_layer_idx + 1, sim.active_layer_idx + 2] if sim.viewing_intermediate else "Layer: %d/%d" % [sim.active_layer_idx + 1, sim.max_layers]
	if mode == 1: # HOME_WORKSHOP
		_round_lbl.text = "HOME WORKSHOP"
		_tick_lbl.text = "Tick: %d" % sim.current_tick
		_quota_lbl.text = "Idle: %.1f Cr/m" % home_credits_per_min
		_power_lbl.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
	elif mode == 2: # SANDBOX
		_round_lbl.text = "SANDBOX"
		_tick_lbl.text = "Tick: %d" % sim.current_tick
		_quota_lbl.text = "Quota: ∞"
		_power_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	else:
		_round_lbl.text = "S%d · R%d/%d" % [run_state.stage_id, run_state.round_index, run_state.max_rounds]
		_tick_lbl.text = "Tick: %d/%d" % [sim.current_tick, run_state.get_max_ticks()]
		_quota_lbl.text = "Quota: %d" % run_state.get_current_quota()
		if sim.power_score >= run_state.get_current_quota() or round_won_pending:
			_power_lbl.add_theme_color_override("font_color", Color(0.35, 0.95, 0.45))
		else:
			_power_lbl.remove_theme_color_override("font_color")


func update_toolbar_states(
	mode: int,
	can_edit: bool,
	is_running: bool,
	modal_open: bool,
	tool_mode: int,
	selected_part_id: String,
	speed_mult: float,
	is_muted: bool,
	stock_fn: Callable,
	viewing_intermediate: bool = false
) -> void:
	_is_muted = is_muted
	var edit_locked := not can_edit
	for id in _part_buttons.keys():
		var btn: Button = _part_buttons[id]
		var def: PartRegistry.PartDef = PartRegistry.PART_DEFS[id]
		var layer_allowed := (PartRegistry.is_intermediate_part(id) == viewing_intermediate)
		if mode == 2: # SANDBOX
			btn.text = "%s (∞)" % def.short_label
			btn.disabled = edit_locked or not layer_allowed
			btn.modulate = Color(1, 1, 1, 0.45) if not layer_allowed else Color.WHITE
		else:
			var stock: int = int(stock_fn.call(id))
			btn.text = "%s (%d)" % [def.short_label, stock]
			btn.disabled = edit_locked or not layer_allowed or stock <= 0
			btn.modulate = Color(1, 1, 1, 0.45) if (not layer_allowed or stock <= 0) else Color.WHITE
		btn.button_pressed = (tool_mode == 0 and selected_part_id == id)

	_speed_btn.text = "0.25x" if is_equal_approx(speed_mult, 0.25) else ("0.5x" if is_equal_approx(speed_mult, 0.5) else ("%dx" % roundi(speed_mult)))
	_mute_btn.button_pressed = is_muted
	_mute_btn.text = "Muted" if is_muted else "SFX On"

	_layer_btn.disabled = viewing_intermediate
	_rotate_btn.button_pressed = (tool_mode == 1)
	_rotate_btn.disabled = edit_locked or viewing_intermediate
	_erase_btn.button_pressed = (tool_mode == 2)
	_erase_btn.disabled = edit_locked
	_load_loop_btn.disabled = is_running or modal_open
	_sandbox_btn.button_pressed = (mode == 2)
	_sandbox_btn.disabled = modal_open
	_sandbox_btn.text = "Exit Sand" if mode == 2 else "Sandbox"
	_run_reset_btn.disabled = modal_open
	_run_reset_btn.text = "RESET" if is_running else "RUN"
	_pause_btn.disabled = modal_open or not is_running
	_drop_btn.visible = (mode == 1 or mode == 2) and is_running


func set_pause_state(paused: bool) -> void:
	_pause_btn.set_pressed_no_signal(paused)
	_pause_btn.text = "Paused" if paused else "Pause"


func update_left_panel(
	mode: int,
	selected_part_id: String,
	run_state: BoardState.RunState,
	board: BoardState,
	profile: ProfileStore,
	hovered_cell: Vector2i = Vector2i(-1, -1),
	packets: Array = []
) -> void:
	var def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(selected_part_id, null)
	var tip := "[%s]\n%s" % [def.display_name, def.description] if def else ""
	if board.is_in_bounds(hovered_cell):
		var tile_lines: PackedStringArray = []
		for pkt in packets:
			if pkt.pos == hovered_cell:
				var st_name := "Steam" if pkt.state == PartRegistry.State.STEAM else ("Ice" if pkt.state == PartRegistry.State.ICE else "Water")
				tile_lines.append("%s %s (%s) @ %.0f°C" % [st_name, BoardState.WaterPacket.format_mass_si(pkt.mass_g), BoardState.WaterPacket.format_volume_si(pkt.get_volume_ml()), pkt.temp_c])
		if not tile_lines.is_empty():
			tip += "\n\nTile (%d, %d):\n%s" % [hovered_cell.x, hovered_cell.y, "\n".join(tile_lines)]
	_tooltip_lbl.text = tip

	if mode == 1:
		_upgrades_lbl.text = "Home Workshop (10x10)\nOutput: %.1f Credits/min\n(20-tick rate: %d Power)\n\nAuto-saved to Profile." % [
			profile.home_credits_per_min,
			profile.home_power_benchmark,
		]
		return
	elif mode == 2:
		_upgrades_lbl.text = "Sandbox (10x10)\nUnlimited Live-Edit Mode."
		return

	var rect := board.unlocked_rect
	var lines: PackedStringArray = [
		"Stage %d: %s" % [run_state.stage_id, run_state.stage_title],
		"Room: %dx%d" % [rect.size.x, rect.size.y],
	]
	if run_state.toolbox_parts.is_empty():
		lines.append("Toolbox: None")
	else:
		var tb_names: PackedStringArray = []
		for pid in run_state.toolbox_parts:
			var pdef: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(pid, null)
			tb_names.append(pdef.short_label if pdef else pid)
		lines.append("Toolbox: %s" % ", ".join(tb_names))

	lines.append("")
	if run_state.upgrades.is_empty():
		lines.append("Upgrades:\n- None yet")
	else:
		var counts: Dictionary = {}
		for u in run_state.upgrades:
			counts[u] = int(counts.get(u, 0)) + 1
		lines.append("Upgrades:")
		for u_id in counts.keys():
			var u_name: String = PartRegistry.UPGRADE_NAMES.get(u_id, u_id)
			lines.append("- %s x%d" % [u_name, counts[u_id]])
	_upgrades_lbl.text = "\n".join(lines)


func _setup_chime_audio() -> void:
	_chime_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	_chime_player.stream = gen
	_chime_player.volume_db = -8.0
	add_child(_chime_player)


func _build_warning_banner(ui_root: CanvasLayer) -> void:
	_warning_banner = Label.new()
	_warning_banner.visible = false
	_warning_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_warning_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_warning_banner.offset_left = 290.0
	_warning_banner.offset_top = 56.0
	_warning_banner.offset_right = -290.0
	_warning_banner.offset_bottom = 94.0
	_warning_banner.add_theme_font_size_override("font_size", 18)
	_warning_banner.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	ui_root.add_child(_warning_banner)


func _build_part_buttons() -> void:
	for child in _part_buttons_container.get_children():
		child.queue_free()
	_part_buttons.clear()
	for part_id in PartRegistry.PART_ORDER:
		var btn := Button.new()
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(118, 56)
		btn.pressed.connect(func(): part_selected.emit(part_id))
		_part_buttons_container.add_child(btn)
		_part_buttons[part_id] = btn


func _on_left_toggle_pressed() -> void:
	_left_collapsed = not _left_collapsed
	_left_panel_body.visible = not _left_collapsed
	_left_toggle_btn.text = "Info >>" if _left_collapsed else "Info <<"


func _on_pixel_toggled(toggled_on: bool) -> void:
	set_pixel_label(toggled_on)
	pixel_toggled.emit(toggled_on)


func _on_debug_toggled(toggled_on: bool) -> void:
	_debug_btn.text = "Debug: ON" if toggled_on else "Debug: OFF"
	debug_toggled.emit(toggled_on)
