extends Node
## Thin orchestrator wiring ProfileStore, ThermoSim, BoardView3D, CameraRig, and UI overlays.
const BASE_TICK_INTERVAL: float = 0.35
const SPEED_OPTIONS: Array[float] = [1.0, 2.0, 0.5, 0.25]
enum ToolMode { PLACE, ROTATE, ERASE }
enum GameMode { CONTRACT, HOME_WORKSHOP, SANDBOX }
enum EditLayer { MACHINES, PIPES }
@onready var world_viewport_container: SubViewportContainer = $WorldViewportContainer
@onready var world_viewport: SubViewport = $WorldViewportContainer/WorldViewport
@onready var camera: Camera3D = $WorldViewportContainer/WorldViewport/World3D/Camera3D
@onready var pixel_outline_quad: MeshInstance3D = $WorldViewportContainer/WorldViewport/World3D/Camera3D/PixelOutlineQuad
@onready var dir_light: DirectionalLight3D = $WorldViewportContainer/WorldViewport/World3D/DirectionalLight3D
@onready var board_3d: BoardView3D = $WorldViewportContainer/WorldViewport/World3D/Board3D
@onready var ui_layer: CanvasLayer = $UI
var profile: ProfileStore = ProfileStore.new()
var run_state: BoardState.RunState = BoardState.RunState.new()
var sim: ThermoSim = ThermoSim.new()
var _board_stack: BoardLayerStack = BoardLayerStack.new()
var _camera_rig: CameraRig
var _hud: HudController
var _debug_overlay: DebugOverlay
var _hub: HubOverlay
var _draft_shop: DraftShopOverlay
var _tick_timer: Timer

var _game_mode: GameMode = GameMode.CONTRACT
var _edit_layer: EditLayer = EditLayer.MACHINES
var _tool_mode: ToolMode = ToolMode.PLACE
var _selected_part_id: String = "water_tank"
var _is_running: bool = false
var _modal_open: bool = false
var _round_won_pending: bool = false
var _pending_bonus_rerolls: int = 0
var _speed_idx: int = 0
var _is_muted: bool = false
var _pipe_anchor: Vector2i = Vector2i(-1, -1)
var _hovered_cell: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	_tick_timer = Timer.new()
	_tick_timer.wait_time = _get_tick_duration()
	_tick_timer.timeout.connect(func(): if sim.is_finished(): _tick_timer.stop() else: sim.step_tick())
	add_child(_tick_timer)
	profile.load_profile()
	_board_stack.ensure_layers(sim.max_layers, board_3d)
	_apply_active_theme()
	_camera_rig = CameraRig.new()
	add_child(_camera_rig)
	_camera_rig.setup(world_viewport_container, world_viewport, camera, pixel_outline_quad, _active_view(), sim.board)
	_camera_rig.reset_camera()
	_hud = HudController.new()
	add_child(_hud)
	_hud.bind_ui(ui_layer)
	_camera_rig.set_pixel_filter_enabled(_hud.is_pixel_pressed())
	_debug_overlay = DebugOverlay.new()
	ui_layer.add_child(_debug_overlay)
	ui_layer.move_child(_debug_overlay, 1)
	_debug_overlay.setup(sim, _active_view(), _camera_rig)
	_hub = HubOverlay.new()
	add_child(_hub)
	_hub.bind_overlay(ui_layer.get_node("HubOverlay"), profile)
	_draft_shop = DraftShopOverlay.new()
	add_child(_draft_shop)
	_draft_shop.bind_overlays(ui_layer.get_node("DraftOverlay"), ui_layer.get_node("GuildRewardOverlay"), ui_layer.get_node("ShopOverlay"), profile)

	_connect_signals()
	_select_part("water_tank")
	_open_hub_overlay()


func _active_view() -> BoardView3D:
	return _board_stack.get_active_view(sim)


func _sync_stack_and_camera() -> void:
	_board_stack.ensure_layers(sim.max_layers, board_3d)
	_board_stack.sync_all_boards(sim)
	_camera_rig.setup(world_viewport_container, world_viewport, camera, pixel_outline_quad, _active_view(), sim.board)
	_camera_rig.set_plane_z_offset(1.0 if sim.viewing_intermediate else 0.0)
	_debug_overlay.set_board_view(_active_view())


func _connect_signals() -> void:
	sim.tick_completed.connect(func(_t: int, _p: int, _pkts: Array): _board_stack.sync_all_packets(sim, _get_tick_duration()); _refresh_ui())
	sim.turbine_scored.connect(_on_sim_turbine_scored)
	sim.condenser_updated.connect(func(p: Vector2i, cur: int, mx: int): _active_view().update_condenser_fill(p, cur, mx))
	sim.machine_triggered.connect(_on_sim_machine_triggered)
	sim.simulation_reset.connect(func(): _board_stack.clear_all_packets(); _refresh_ui())
	sim.simulation_finished.connect(_on_sim_finished)

	_camera_rig.grid_tapped.connect(_on_grid_tapped)
	_camera_rig.grid_hovered.connect(_on_grid_hovered)
	_camera_rig.grid_drag_ended.connect(_apply_pipe_trace)
	_camera_rig.layer_toggle_requested.connect(func(): _set_edit_layer(EditLayer.PIPES if _edit_layer == EditLayer.MACHINES else EditLayer.MACHINES))

	_hud.hub_requested.connect(_on_hub_requested)
	_hud.part_selected.connect(_select_part)
	_hud.rotate_requested.connect(func(): _tool_mode = ToolMode.ROTATE; _refresh_ui())
	_hud.erase_requested.connect(func(): _tool_mode = ToolMode.ERASE; _refresh_ui())
	_hud.layer_toggled.connect(func(is_pipes: bool): _set_edit_layer(EditLayer.PIPES if is_pipes else EditLayer.MACHINES))
	_hud.speed_cycled.connect(func(): _speed_idx = (_speed_idx + 1) % SPEED_OPTIONS.size(); _tick_timer.wait_time = _get_tick_duration(); _refresh_ui())
	_hud.pause_toggled.connect(func(on: bool): _tick_timer.paused = on; _refresh_ui())
	_hud.mute_toggled.connect(func(): _is_muted = not _is_muted; _refresh_ui())
	_hud.run_reset_requested.connect(_on_run_reset_pressed)
	_hud.drop_requested.connect(func(): if _is_endless_like() and _is_running: sim.trigger_all_tanks())
	_hud.load_loop_requested.connect(_on_load_loop_pressed)
	_hud.sandbox_requested.connect(_on_sandbox_pressed)
	_hud.pixel_toggled.connect(func(on: bool): _camera_rig.set_pixel_filter_enabled(on))
	_hud.debug_toggled.connect(func(on: bool): _debug_overlay.set_debug_enabled(on); _camera_rig.set_debug_mode(on))
	_hud.board_layer_cycled.connect(_on_board_layer_cycled)
	_hud.continue_requested.connect(_on_continue_banner_pressed)
	_hud.retry_requested.connect(_on_retry_round_pressed)
	_hub.start_contract_requested.connect(_start_contract)
	_hub.home_workshop_requested.connect(_enter_home_workshop)
	_hub.shop_requested.connect(func(): _draft_shop.open_shop())
	_hub.profile_reset_requested.connect(_apply_active_theme)
	_draft_shop.draft_option_picked.connect(_on_draft_option_picked)
	_draft_shop.guild_reward_picked.connect(_on_guild_reward_picked)
	_draft_shop.shop_closed.connect(_open_hub_overlay)
	_draft_shop.theme_changed.connect(_apply_active_theme)
func _on_board_layer_cycled() -> void:
	if not sim.viewing_intermediate and sim.active_layer_idx < sim.max_layers - 1:
		sim.viewing_intermediate = true
	else:
		sim.viewing_intermediate = false
		sim.set_active_layer((sim.active_layer_idx + 1) % sim.max_layers)
	_pipe_anchor = Vector2i(-1, -1)
	_active_view().set_pipe_preview([], true)
	if sim.viewing_intermediate and not PartRegistry.is_intermediate_part(_selected_part_id):
		_select_part("layer_pump_fwd")
	elif not sim.viewing_intermediate and PartRegistry.is_intermediate_part(_selected_part_id):
		_select_part("water_tank")
	_sync_stack_and_camera()
	_board_stack.sync_all_packets(sim, _get_tick_duration())
	_validate_board_flow()
	_refresh_ui()
func _on_sandbox_pressed() -> void:
	if _modal_open:
		return
	if _game_mode == GameMode.SANDBOX:
		_open_hub_overlay()
	else:
		_enter_sandbox_mode()
func _get_tick_duration() -> float:
	return BASE_TICK_INTERVAL / SPEED_OPTIONS[_speed_idx]
func _set_paused(paused: bool) -> void:
	_tick_timer.paused = paused; _hud.set_pause_state(paused)
func _apply_active_theme() -> void:
	_board_stack.apply_theme(profile.active_theme, dir_light)
func _is_endless_like() -> bool:
	return _game_mode == GameMode.HOME_WORKSHOP or _game_mode == GameMode.SANDBOX
func _can_edit_grid() -> bool:
	return not _modal_open and (not _is_running or _is_endless_like())
func _set_edit_layer(layer: EditLayer) -> void:
	_edit_layer = layer
	var is_pipes := (layer == EditLayer.PIPES)
	_hud.set_layer_state(is_pipes)
	_board_stack.set_pipe_xray(is_pipes)
func _select_part(part_id: String) -> void:
	if PartRegistry.is_intermediate_part(part_id) != sim.viewing_intermediate:
		return
	_selected_part_id = part_id
	_tool_mode = ToolMode.PLACE
	_pipe_anchor = Vector2i(-1, -1)
	_active_view().set_pipe_preview([], true)
	_set_edit_layer(EditLayer.PIPES if PartRegistry.is_pipe_part(part_id) else EditLayer.MACHINES)
	_refresh_ui()
func _open_hub_overlay() -> void:
	_prepare_mode(GameMode.CONTRACT, false)
	_modal_open = true
	sim.reset()
	_hub.open()
	_refresh_ui()
func _start_contract(stage_id: int) -> void:
	_prepare_mode(GameMode.CONTRACT, false)
	run_state.start_stage(stage_id, profile.selected_toolbox)
	sim.board.clear()
	sim.configure_from_run(run_state)
	sim.reset()
	_sync_stack_and_camera()
	_validate_board_flow()
	_camera_rig.reset_camera()
	_select_part("water_tank")

func _enter_home_workshop() -> void:
	_prepare_mode(GameMode.HOME_WORKSHOP, true)
	sim.board.clear()
	if not profile.home_board_json.is_empty():
		sim.board.from_json(profile.home_board_json)
	sim.board.unlocked_rect = Rect2i(0, 0, PartRegistry.GRID_WIDTH, PartRegistry.GRID_HEIGHT)
	sim.steam_bonus = 0
	sim.water_bonus = 0
	sim.reset()
	_sync_stack_and_camera()
	_validate_board_flow()
	_save_and_benchmark_home()
	_camera_rig.reset_camera()
	_refresh_ui()
func _enter_sandbox_mode() -> void:
	_prepare_mode(GameMode.SANDBOX, true)
	sim.board.unlocked_rect = Rect2i(0, 0, PartRegistry.GRID_WIDTH, PartRegistry.GRID_HEIGHT)
	sim.reset()
	_sync_stack_and_camera()
	_validate_board_flow()
	_refresh_ui()
func _prepare_mode(mode: GameMode, endless: bool) -> void:
	_tick_timer.stop()
	_set_paused(false)
	_is_running = false
	_modal_open = false
	_round_won_pending = false
	_pending_bonus_rerolls = 0
	_game_mode = mode
	sim.infinite_mode = endless
	_hud.reset_combo()
	_hud.hide_continue_banner()
	_hud.hide_warning_banner()
	_hud.hide_fail_overlay()
	_hub.hide_overlay()
	_draft_shop.hide_all()
	_active_view().set_error_tiles([])
func _save_and_benchmark_home() -> void:
	if _game_mode == GameMode.HOME_WORKSHOP:
		RunFlowHelper.save_and_benchmark_home(sim, profile)
func _get_available_stock(part_id: String) -> int:
	return RunFlowHelper.get_available_stock(part_id, int(_game_mode), sim, run_state, profile)
func _refresh_ui() -> void:
	var p_rot := 1 if _selected_part_id == "water_tank" else 0
	_camera_rig.set_interaction_state(not _modal_open, _can_edit_grid(), _selected_part_id, p_rot, _tool_mode == ToolMode.PLACE)
	_hud.update_top_bar(int(_game_mode), run_state, sim, profile.home_credits_per_min, _round_won_pending)
	_hud.update_toolbar_states(int(_game_mode), _can_edit_grid(), _is_running, _modal_open, int(_tool_mode), _selected_part_id, SPEED_OPTIONS[_speed_idx], _is_muted, _get_available_stock, sim.viewing_intermediate)
	_hud.update_left_panel(int(_game_mode), _selected_part_id, run_state, sim.board, profile, _hovered_cell, sim.packets)
func _on_grid_hovered(cell: Vector2i) -> void:
	_hovered_cell = cell
	_hud.update_left_panel(int(_game_mode), _selected_part_id, run_state, sim.board, profile, _hovered_cell, sim.packets)
	if not sim.viewing_intermediate and _tool_mode == ToolMode.PLACE and _selected_part_id == "pipe" and _pipe_anchor != Vector2i(-1, -1) and sim.board.is_in_bounds(cell):
		var path := PipeRouter.route_path(sim.board, _pipe_anchor, cell)
		_active_view().set_pipe_preview(path, not path.is_empty() and _get_available_stock("pipe") >= 1)
	else:
		_active_view().set_pipe_preview([], true)
func _apply_pipe_trace(start_cell: Vector2i, end_cell: Vector2i) -> void:
	_pipe_anchor = Vector2i(-1, -1)
	GridEditor.apply_trace(start_cell, end_cell, sim, run_state, _active_view(), _game_mode == GameMode.CONTRACT, _get_available_stock)
	_post_grid_edit()
func _post_grid_edit() -> void:
	_board_stack.sync_all_boards(sim)
	_validate_board_flow()
	if _is_running:
		_board_stack.sync_all_packets(sim, _get_tick_duration())
	if _game_mode == GameMode.HOME_WORKSHOP:
		_save_and_benchmark_home()
	_refresh_ui()
func _on_grid_tapped(cell: Vector2i) -> void:
	var res := GridEditor.handle_tap(cell, sim, run_state, _active_view(), int(_tool_mode), int(_edit_layer), _selected_part_id, _game_mode == GameMode.CONTRACT, _is_running, _get_available_stock, _pipe_anchor)
	_pipe_anchor = res["anchor"]
	if bool(res["edited"]):
		_post_grid_edit()
func _validate_board_flow() -> bool:
	_board_stack.sync_all_world_states(sim)
	var bv := _active_view()
	var vres := PipeValidator.validate(sim.board)
	if not vres.ok:
		sim.flow_map = {}
		sim.t_split_dirs = {}
		bv.set_flow_arrows({})
		bv.set_error_tiles(vres.error_tiles)
		_hud.show_warning_banner(vres.reason)
		return false
	sim.flow_map = vres.flow_map
	sim.t_split_dirs = vres.t_split_dirs
	bv.set_flow_arrows(vres.flow_map)
	bv.set_error_tiles([])
	_hud.hide_warning_banner()
	return true
func _on_run_reset_pressed() -> void:
	if _modal_open:
		return
	if _is_running:
		_tick_timer.stop()
		_set_paused(false)
		_is_running = false
		_round_won_pending = false
		_hud.reset_combo()
		_hud.hide_continue_banner()
		sim.infinite_mode = _is_endless_like()
		sim.reset()
		_refresh_ui()
		return
	if not _validate_board_flow():
		return
	_is_running = true
	_round_won_pending = false
	_hud.reset_combo()
	_hud.hide_continue_banner()
	if _is_endless_like():
		sim.infinite_mode = true
		sim.steam_bonus = 0
		sim.water_bonus = 0
	else:
		sim.infinite_mode = false
		sim.configure_from_run(run_state)
	sim.reset()
	_tick_timer.wait_time = _get_tick_duration()
	_set_paused(false)
	_refresh_ui()
	_tick_timer.start()
	sim.step_tick()

func _on_sim_turbine_scored(grid_pos: Vector2i, points: int) -> void:
	var screen_pos := _camera_rig.world_to_screen(_active_view().position + BoardState.grid_to_world(grid_pos) + Vector3(0.0, 0.35, 0.4))
	_hud.spawn_score_popup(screen_pos, points)
	_hud.play_combo_chime()
func _on_sim_machine_triggered(grid_pos: Vector2i, part_id: String, action: String) -> void:
	var bv := _active_view()
	bv.play_machine_trigger(grid_pos, part_id, action, _get_tick_duration())
	if action == "no_pipe":
		var pos := _camera_rig.world_to_screen(bv.position + BoardState.grid_to_world(grid_pos) + Vector3(0.0, 0.4, 0.4))
		_hud.spawn_status_popup(pos, "No Pipe", Color(1.0, 0.72, 0.25), 18)
	elif part_id == "turbine" and (action == "clog" or action == "cold"):
		var pos := _camera_rig.world_to_screen(bv.position + BoardState.grid_to_world(grid_pos) + Vector3(0.0, 0.4, 0.4))
		var txt := "CLOG!" if action == "clog" else "<150°C"
		var col := Color(1.0, 0.25, 0.25) if action == "clog" else Color(0.7, 0.76, 0.82)
		_hud.spawn_status_popup(pos, txt, col, 24 if action == "clog" else 20)
func _on_sim_finished(final_power: int, quota_met: bool) -> void:
	if _is_endless_like():
		return
	if quota_met:
		if not _round_won_pending:
			_round_won_pending = true
			var clear_info := RunFlowHelper.evaluate_round_clear(final_power, run_state, profile)
			_pending_bonus_rerolls += int(clear_info["bonus_rerolls"])
			_hud.show_continue_banner(str(clear_info["banner"]))
		sim.infinite_mode = true
		_refresh_ui()
		return
	_tick_timer.stop()
	_is_running = false
	_modal_open = true
	_refresh_ui()
	_hud.show_fail_overlay(final_power, run_state.get_current_quota())

func _on_continue_banner_pressed() -> void:
	if not _round_won_pending:
		return
	_round_won_pending = false
	_tick_timer.stop()
	_is_running = false
	sim.infinite_mode = false
	_hud.hide_continue_banner()
	sim.reset()
	_modal_open = true
	_refresh_ui()
	if run_state.round_index < run_state.max_rounds:
		_draft_shop.open_draft(_pending_bonus_rerolls, sim.board.is_max_expanded())
		_pending_bonus_rerolls = 0
	else:
		profile.highest_stage_unlocked = mini(3, maxi(profile.highest_stage_unlocked, run_state.stage_id + 1))
		profile.save_profile()
		_draft_shop.open_guild_reward(run_state.stage_id, run_state.total_run_score)

func _on_draft_option_picked(opt: Dictionary) -> void:
	run_state.apply_draft_option(opt, sim.board)
	run_state.round_index += 1
	if run_state.round_index in run_state.expand_rounds:
		sim.board.expand_grid()
	_modal_open = false
	_hud.reset_combo()
	_finalize_board_setup()
func _finalize_board_setup() -> void:
	sim.configure_from_run(run_state)
	sim.reset()
	_sync_stack_and_camera()
	_validate_board_flow()
	_refresh_ui()
func _on_guild_reward_picked(rew: Dictionary) -> void:
	profile.add_permanent_part(str(rew["part_id"]), 1)
	var g := str(rew["guild"])
	profile.guild_rep[g] = int(profile.guild_rep.get(g, 0)) + 1
	profile.save_profile()
	_open_hub_overlay()
func _on_retry_round_pressed() -> void:
	_modal_open = false; _hud.reset_combo(); _hud.hide_fail_overlay()
	sim.configure_from_run(run_state); sim.reset(); _refresh_ui()
func _on_hub_requested() -> void:
	_save_and_benchmark_home(); _open_hub_overlay()
func _on_load_loop_pressed() -> void:
	if _is_running or _modal_open:
		return
	sim.board.from_json(PartRegistry.get_test_loop_json())
	if _is_endless_like():
		sim.board.unlocked_rect = Rect2i(0, 0, PartRegistry.GRID_WIDTH, PartRegistry.GRID_HEIGHT)
	else:
		for pid in PartRegistry.PART_ORDER:
			run_state.inventory[pid] = 99
	_finalize_board_setup()
