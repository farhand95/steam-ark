extends Node

## Main controller for the 3-Stage Roguelike, Ark Hub, Ark Credits Idle Income,
## Ark Upgrade Shop, Home Workshop, and Live-Edit Sandbox.

const BASE_TICK_INTERVAL: float = 0.35
const SPEED_OPTIONS: Array[float] = [1.0, 2.0, 0.5]
const ZOOM_MIN: float = 4.5
const ZOOM_MAX: float = 13.5
const ZOOM_STEP: float = 0.75
const PAN_X_MIN: float = 1.0
const PAN_X_MAX: float = 8.0
const PAN_Y_MIN: float = -8.0
const PAN_Y_MAX: float = -1.0
const DRAG_THRESHOLD_PX: float = 12.0

const SHOP_THEMES: Array[Dictionary] = [
	{"id": "default", "name": "Standard Ark", "cost": 0},
	{"id": "copper", "name": "Copper Foundry", "cost": 100},
	{"id": "cryo", "name": "Cryo Deck", "cost": 100},
	{"id": "neon", "name": "Neon Ark", "cost": 200},
]

enum ToolMode {
	PLACE,
	ROTATE,
	ERASE,
}

enum GameMode {
	CONTRACT,
	HOME_WORKSHOP,
	SANDBOX,
}

@onready var camera: Camera3D = $World3D/Camera3D
@onready var dir_light: DirectionalLight3D = $World3D/DirectionalLight3D
@onready var board_3d: ThermoBoard3D = $World3D/Board3D
@onready var hub_button: Button = $UI/TopBar/HubButton
@onready var round_label: Label = $UI/TopBar/RoundLabel
@onready var power_label: Label = $UI/TopBar/PowerLabel
@onready var tick_label: Label = $UI/TopBar/TickLabel
@onready var quota_label: Label = $UI/TopBar/QuotaLabel
@onready var continue_banner: Button = $UI/ContinueBanner

@onready var left_panel_body: PanelContainer = $UI/LeftPanelContainer/LeftPanel
@onready var left_toggle_btn: Button = $UI/LeftPanelContainer/LeftToggleButton
@onready var tooltip_label: Label = $UI/LeftPanelContainer/LeftPanel/VBox/TooltipLabel
@onready var upgrades_label: Label = $UI/LeftPanelContainer/LeftPanel/VBox/UpgradesLabel
@onready var popup_layer: Control = $UI/PopupLayer

@onready var part_buttons_container: HBoxContainer = $UI/BottomPartBar/PartButtons
@onready var speed_button: Button = $UI/RightActionRail/SpeedAudioRow/SpeedButton
@onready var mute_button: Button = $UI/RightActionRail/SpeedAudioRow/MuteButton
@onready var rotate_button: Button = $UI/RightActionRail/RotateButton
@onready var erase_button: Button = $UI/RightActionRail/EraseButton
@onready var run_reset_button: Button = $UI/RightActionRail/RunResetButton
@onready var drop_button: Button = $UI/RightActionRail/DropButton
@onready var load_loop_button: Button = $UI/RightActionRail/UtilityRow/LoadLoopButton
@onready var sandbox_button: Button = $UI/RightActionRail/UtilityRow/SandboxButton

@onready var draft_overlay: ColorRect = $UI/DraftOverlay
@onready var draft_cards_container: HBoxContainer = $UI/DraftOverlay/Panel/VBox/Cards
@onready var reroll_button: Button = $UI/DraftOverlay/Panel/VBox/RerollButton

@onready var guild_reward_overlay: ColorRect = $UI/GuildRewardOverlay
@onready var guild_reward_title: Label = $UI/GuildRewardOverlay/Panel/VBox/Title
@onready var guild_reward_cards: HBoxContainer = $UI/GuildRewardOverlay/Panel/VBox/Cards

@onready var fail_overlay: ColorRect = $UI/FailOverlay
@onready var fail_info_label: Label = $UI/FailOverlay/Panel/VBox/InfoLabel
@onready var fail_retry_btn: Button = $UI/FailOverlay/Panel/VBox/Buttons/RetryButton
@onready var fail_hub_btn: Button = $UI/FailOverlay/Panel/VBox/Buttons/HubReturnButton

@onready var hub_overlay: ColorRect = $UI/HubOverlay
@onready var hub_rep_label: Label = $UI/HubOverlay/Panel/VBox/RepLabel
@onready var hub_idle_rate_label: Label = $UI/HubOverlay/Panel/VBox/IdleRow/IdleRateLabel
@onready var hub_collect_btn: Button = $UI/HubOverlay/Panel/VBox/IdleRow/CollectButton
@onready var hub_stages_row: HBoxContainer = $UI/HubOverlay/Panel/VBox/StagesRow
@onready var hub_toolbox_slots: HBoxContainer = $UI/HubOverlay/Panel/VBox/ToolboxRow/SlotsBox
@onready var hub_perm_grid: HBoxContainer = $UI/HubOverlay/Panel/VBox/PermPartsRow
@onready var hub_start_btn: Button = $UI/HubOverlay/Panel/VBox/FooterRow/StartContractButton
@onready var hub_home_btn: Button = $UI/HubOverlay/Panel/VBox/FooterRow/HomeWorkshopButton
@onready var hub_shop_btn: Button = $UI/HubOverlay/Panel/VBox/FooterRow/ArkShopButton
@onready var hub_idle_hr_btn: Button = $UI/HubOverlay/Panel/VBox/FooterRow/AddIdleHourButton
@onready var hub_reset_save_btn: Button = $UI/HubOverlay/Panel/VBox/FooterRow/ResetSaveButton

@onready var shop_overlay: ColorRect = $UI/ShopOverlay
@onready var shop_credits_label: Label = $UI/ShopOverlay/Panel/VBox/CreditsLabel
@onready var shop_upgrades_row: HBoxContainer = $UI/ShopOverlay/Panel/VBox/UpgradesRow
@onready var shop_themes_row: HBoxContainer = $UI/ShopOverlay/Panel/VBox/ThemesRow
@onready var shop_back_btn: Button = $UI/ShopOverlay/Panel/VBox/BackToHubButton

var profile: ThermoProfile = ThermoProfile.new()
var run_state: ThermoData.RunState = ThermoData.RunState.new()
var sim: ThermoSim = ThermoSim.new()

var _tick_timer: Timer
var _idle_refresh_timer: Timer
var _chime_player: AudioStreamPlayer
var _game_mode: GameMode = GameMode.CONTRACT
var _selected_stage_id: int = 1
var _is_running: bool = false
var _modal_open: bool = false
var _round_won_pending: bool = false
var _tool_mode: ToolMode = ToolMode.PLACE
var _selected_part_id: String = "water_tank"
var _part_buttons: Dictionary = {} # part_id -> Button
var _combo_count: int = 0
var _current_draft_options: Array[Dictionary] = []
var _current_guild_rewards: Array[Dictionary] = []
var _rerolls_left: int = 1
var _left_collapsed: bool = false

var _speed_idx: int = 0
var _is_muted: bool = false

var _is_left_down: bool = false
var _is_pan_button_down: bool = false
var _left_press_pos: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO
var _did_drag_pan: bool = false


func _ready() -> void:
	_tick_timer = Timer.new()
	_tick_timer.wait_time = _get_tick_duration()
	_tick_timer.timeout.connect(_on_tick_timer_timeout)
	add_child(_tick_timer)

	_idle_refresh_timer = Timer.new()
	_idle_refresh_timer.wait_time = 1.0
	_idle_refresh_timer.timeout.connect(_on_idle_refresh_timeout)
	add_child(_idle_refresh_timer)

	_setup_chime_audio()
	profile.load_profile()
	_apply_active_theme()

	sim.tick_completed.connect(_on_sim_tick_completed)
	sim.turbine_scored.connect(_on_sim_turbine_scored)
	sim.simulation_reset.connect(_on_sim_reset)
	sim.simulation_finished.connect(_on_sim_finished)

	_build_part_buttons()
	hub_button.pressed.connect(_on_hub_button_pressed)
	left_toggle_btn.pressed.connect(_on_left_toggle_pressed)
	speed_button.pressed.connect(_on_speed_pressed)
	mute_button.pressed.connect(_on_mute_pressed)
	rotate_button.pressed.connect(_on_rotate_pressed)
	erase_button.pressed.connect(_on_erase_pressed)
	run_reset_button.pressed.connect(_on_run_reset_pressed)
	drop_button.pressed.connect(_on_drop_pressed)
	load_loop_button.pressed.connect(_on_load_loop_pressed)
	sandbox_button.pressed.connect(_on_sandbox_pressed)
	continue_banner.pressed.connect(_on_continue_banner_pressed)
	reroll_button.pressed.connect(_on_reroll_pressed)

	fail_retry_btn.pressed.connect(_on_retry_round_pressed)
	fail_hub_btn.pressed.connect(_open_hub_overlay)

	hub_collect_btn.pressed.connect(_on_hub_collect_pressed)
	hub_start_btn.pressed.connect(_on_hub_start_contract_pressed)
	hub_home_btn.pressed.connect(_on_hub_home_workshop_pressed)
	hub_shop_btn.pressed.connect(_open_shop_overlay)
	hub_idle_hr_btn.pressed.connect(_on_hub_add_idle_hour_pressed)
	hub_reset_save_btn.pressed.connect(_on_hub_reset_save_pressed)
	shop_back_btn.pressed.connect(_on_shop_back_pressed)

	_reset_camera()
	_select_part("water_tank")
	_open_hub_overlay()


func _apply_active_theme() -> void:
	board_3d.apply_theme(profile.active_theme, dir_light)


func _get_speed_mult() -> float:
	return SPEED_OPTIONS[_speed_idx]


func _get_tick_duration() -> float:
	return BASE_TICK_INTERVAL / _get_speed_mult()


func _reset_camera() -> void:
	camera.position = Vector3(4.5, -4.5, 10.0)
	camera.size = 8.0


func _clamp_camera() -> void:
	camera.size = clampf(camera.size, ZOOM_MIN, ZOOM_MAX)
	camera.position.x = clampf(camera.position.x, PAN_X_MIN, PAN_X_MAX)
	camera.position.y = clampf(camera.position.y, PAN_Y_MIN, PAN_Y_MAX)


func _pan_camera_by_screen_delta(delta: Vector2) -> void:
	var vp_height := maxf(1.0, get_viewport().get_visible_rect().size.y)
	var world_per_px := camera.size / vp_height
	camera.position.x -= delta.x * world_per_px
	camera.position.y += delta.y * world_per_px
	_clamp_camera()


func _setup_chime_audio() -> void:
	_chime_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	_chime_player.stream = gen
	_chime_player.volume_db = -8.0
	add_child(_chime_player)


func _play_combo_chime() -> void:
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
		var env := exp(-t * 22.0)
		var sample := sin(TAU * freq * t) * env * 0.45
		playback.push_frame(Vector2(sample, sample))


func _build_part_buttons() -> void:
	for child in part_buttons_container.get_children():
		child.queue_free()
	_part_buttons.clear()

	for part_id in ThermoData.PART_ORDER:
		var btn := Button.new()
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(118, 56)
		btn.pressed.connect(func(): _select_part(part_id))
		part_buttons_container.add_child(btn)
		_part_buttons[part_id] = btn


# --- ARK HUB, IDLE COLLECTOR & TOOLBOX ---

func _open_hub_overlay() -> void:
	_tick_timer.stop()
	_is_running = false
	_round_won_pending = false
	_combo_count = 0
	_modal_open = true
	sim.infinite_mode = false
	sim.reset()

	continue_banner.hide()
	draft_overlay.hide()
	guild_reward_overlay.hide()
	fail_overlay.hide()
	shop_overlay.hide()

	_selected_stage_id = clampi(_selected_stage_id, 1, profile.highest_stage_unlocked)
	_refresh_hub_ui()
	hub_overlay.show()
	_idle_refresh_timer.start()
	_update_toolbar_states()


func _on_idle_refresh_timeout() -> void:
	if hub_overlay.visible:
		_refresh_idle_bar()


func _refresh_idle_bar() -> void:
	hub_idle_rate_label.text = "Home Rate: %.1f Credits/min (Cap: 4h)" % profile.home_credits_per_min
	var pending := profile.get_pending_credits()
	hub_collect_btn.text = "Collect (+%d Credits)" % pending
	hub_collect_btn.disabled = pending <= 0


func _refresh_hub_ui() -> void:
	var rep := profile.guild_rep
	hub_rep_label.text = "Ark Credits: %d  |  Rep — Overclockers: %d  |  Growers: %d  |  Breachers: %d" % [
		profile.credits,
		int(rep.get("overclockers", 0)),
		int(rep.get("growers", 0)),
		int(rep.get("breachers", 0)),
	]
	_refresh_idle_bar()

	for child in hub_stages_row.get_children():
		child.queue_free()

	for stage_def in ThermoData.STAGES:
		var sid := int(stage_def["id"])
		var unlocked := sid <= profile.highest_stage_unlocked
		var card := Button.new()
		card.custom_minimum_size = Vector2(210, 105)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.toggle_mode = true
		card.button_pressed = (sid == _selected_stage_id)
		card.disabled = not unlocked
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var lock_txt := "LOCKED" if not unlocked else ("%d Rounds" % int(stage_def["rounds"]))
		card.text = "Stage %d: %s\n%s\nQuotas: %s" % [
			sid,
			stage_def["title"],
			lock_txt,
			str(stage_def["quotas"]),
		]
		card.pressed.connect(func():
			_selected_stage_id = sid
			_refresh_hub_ui()
		)
		hub_stages_row.add_child(card)

	for child in hub_toolbox_slots.get_children():
		child.queue_free()

	for slot_idx in range(profile.toolbox_slots):
		var slot_btn := Button.new()
		slot_btn.custom_minimum_size = Vector2(120, 46)
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if slot_idx < profile.selected_toolbox.size():
			var pid := profile.selected_toolbox[slot_idx]
			var def: ThermoData.PartDef = ThermoData.PART_DEFS.get(pid, null)
			slot_btn.text = "%s [x]" % (def.short_label if def else pid)
			slot_btn.pressed.connect(func():
				profile.remove_from_toolbox_at(slot_idx)
				_refresh_hub_ui()
			)
		else:
			slot_btn.text = "[Empty]"
			slot_btn.disabled = true
		hub_toolbox_slots.add_child(slot_btn)

	for child in hub_perm_grid.get_children():
		child.queue_free()

	for pid in ThermoData.PART_ORDER:
		var owned := profile.get_permanent_stock(pid)
		var used := profile.get_toolbox_count(pid)
		var avail := maxi(0, owned - used)
		var def: ThermoData.PartDef = ThermoData.PART_DEFS[pid]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(88, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s\n(%d/%d)" % [def.short_label, avail, owned]
		btn.disabled = avail <= 0 or profile.selected_toolbox.size() >= profile.toolbox_slots
		btn.pressed.connect(func():
			profile.add_to_toolbox(pid)
			_refresh_hub_ui()
		)
		hub_perm_grid.add_child(btn)


func _on_hub_collect_pressed() -> void:
	profile.claim_pending_credits()
	_refresh_hub_ui()


func _on_hub_add_idle_hour_pressed() -> void:
	profile.debug_add_idle_hour()
	_refresh_hub_ui()


func _on_hub_button_pressed() -> void:
	if _game_mode == GameMode.HOME_WORKSHOP:
		_save_and_benchmark_home()
	_open_hub_overlay()


func _on_hub_reset_save_pressed() -> void:
	profile.reset_profile()
	_selected_stage_id = 1
	_apply_active_theme()
	_refresh_hub_ui()


func _on_hub_start_contract_pressed() -> void:
	_idle_refresh_timer.stop()
	_start_contract(_selected_stage_id)


func _on_hub_home_workshop_pressed() -> void:
	_idle_refresh_timer.stop()
	_enter_home_workshop()


# --- ARK SHOP ---

func _open_shop_overlay() -> void:
	_idle_refresh_timer.stop()
	hub_overlay.hide()
	_refresh_shop_ui()
	shop_overlay.show()


func _on_shop_back_pressed() -> void:
	shop_overlay.hide()
	_open_hub_overlay()


func _refresh_shop_ui() -> void:
	shop_credits_label.text = "Ark Credits: %d" % profile.credits

	for child in shop_upgrades_row.get_children():
		child.queue_free()

	# 1. Toolbox Slot +1 (3 -> 4 -> 5)
	var tb_btn := Button.new()
	tb_btn.custom_minimum_size = Vector2(220, 100)
	tb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if profile.toolbox_slots >= 5:
		tb_btn.text = "Toolbox Slot +1\n(5/5 Slots)\nMAXED"
		tb_btn.disabled = true
	else:
		var cost := 150 if profile.toolbox_slots == 3 else 400
		tb_btn.text = "Toolbox Slot +1\n(%d -> %d Slots)\nBuy (%d Cr)" % [profile.toolbox_slots, profile.toolbox_slots + 1, cost]
		tb_btn.disabled = profile.credits < cost
		tb_btn.pressed.connect(func():
			if profile.credits >= cost and profile.toolbox_slots < 5:
				profile.credits -= cost
				profile.toolbox_slots += 1
				profile.save_profile()
				_refresh_shop_ui()
		)
	shop_upgrades_row.add_child(tb_btn)

	# 2. Draft Reroll Chip (0 -> 1 -> 2)
	var rr_btn := Button.new()
	rr_btn.custom_minimum_size = Vector2(220, 100)
	rr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if profile.bonus_rerolls >= 2:
		rr_btn.text = "Draft Reroll Chip\n(+2 Extra Rerolls)\nMAXED"
		rr_btn.disabled = true
	else:
		var cost := 120 if profile.bonus_rerolls == 0 else 300
		rr_btn.text = "Draft Reroll Chip\n(+1 Extra Draft Reroll)\nBuy (%d Cr)" % cost
		rr_btn.disabled = profile.credits < cost
		rr_btn.pressed.connect(func():
			if profile.credits >= cost and profile.bonus_rerolls < 2:
				profile.credits -= cost
				profile.bonus_rerolls += 1
				profile.save_profile()
				_refresh_shop_ui()
		)
	shop_upgrades_row.add_child(rr_btn)

	# 3. Basic Pipe Pack (Repeatable, 80 Cr)
	var pipe_btn := Button.new()
	pipe_btn.custom_minimum_size = Vector2(220, 100)
	pipe_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pipe_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pipe_btn.text = "Basic Pipe Pack\n+2 Pipe, +2 Angled Pipe\nBuy (80 Cr)"
	pipe_btn.disabled = profile.credits < 80
	pipe_btn.pressed.connect(func():
		if profile.credits >= 80:
			profile.credits -= 80
			profile.add_permanent_part("pipe", 2)
			profile.add_permanent_part("angled_pipe", 2)
			profile.save_profile()
			_refresh_shop_ui()
	)
	shop_upgrades_row.add_child(pipe_btn)

	# Workshop Themes
	for child in shop_themes_row.get_children():
		child.queue_free()

	for t in SHOP_THEMES:
		var tid := str(t["id"])
		var tname := str(t["name"])
		var tcost := int(t["cost"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 88)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

		if profile.active_theme == tid:
			btn.text = "%s\nEquipped" % tname
			btn.disabled = true
			btn.modulate = Color(0.55, 1.0, 0.7)
		elif profile.has_theme(tid):
			btn.text = "%s\nEquip" % tname
			btn.pressed.connect(func():
				profile.active_theme = tid
				profile.save_profile()
				_apply_active_theme()
				_refresh_shop_ui()
			)
		else:
			btn.text = "%s\nBuy (%d Cr)" % [tname, tcost]
			btn.disabled = profile.credits < tcost
			btn.pressed.connect(func():
				if profile.credits >= tcost and not profile.has_theme(tid):
					profile.credits -= tcost
					profile.unlock_theme(tid)
					profile.active_theme = tid
					profile.save_profile()
					_apply_active_theme()
					_refresh_shop_ui()
			)
		shop_themes_row.add_child(btn)


# --- MODE LAUNCHERS ---

func _start_contract(stage_id: int) -> void:
	_tick_timer.stop()
	_is_running = false
	_modal_open = false
	_round_won_pending = false
	_combo_count = 0
	_game_mode = GameMode.CONTRACT
	sim.infinite_mode = false

	hub_overlay.hide()
	continue_banner.hide()
	draft_overlay.hide()
	guild_reward_overlay.hide()
	fail_overlay.hide()

	run_state.start_stage(stage_id, profile.selected_toolbox)
	sim.board.clear()
	sim.configure_from_run(run_state)
	sim.reset()
	board_3d.sync_board(sim.board)
	_reset_camera()
	_select_part("water_tank")
	_refresh_ui()


func _enter_home_workshop() -> void:
	_tick_timer.stop()
	_is_running = false
	_modal_open = false
	_round_won_pending = false
	_combo_count = 0
	_game_mode = GameMode.HOME_WORKSHOP
	sim.infinite_mode = true

	hub_overlay.hide()
	continue_banner.hide()
	draft_overlay.hide()
	guild_reward_overlay.hide()
	fail_overlay.hide()

	sim.board.clear()
	if not profile.home_board_json.is_empty():
		sim.board.from_json(profile.home_board_json)
	sim.board.unlocked_rect = Rect2i(0, 0, ThermoData.GRID_WIDTH, ThermoData.GRID_HEIGHT)
	sim.steam_bonus = 0
	sim.water_bonus = 0
	sim.reset()
	board_3d.sync_board(sim.board)
	_save_and_benchmark_home()
	_reset_camera()
	_refresh_ui()


func _enter_sandbox_mode() -> void:
	_tick_timer.stop()
	_is_running = false
	_modal_open = false
	_round_won_pending = false
	_combo_count = 0
	_game_mode = GameMode.SANDBOX
	sim.infinite_mode = true

	hub_overlay.hide()
	continue_banner.hide()
	draft_overlay.hide()
	guild_reward_overlay.hide()
	fail_overlay.hide()

	sim.board.unlocked_rect = Rect2i(0, 0, ThermoData.GRID_WIDTH, ThermoData.GRID_HEIGHT)
	sim.reset()
	board_3d.sync_board(sim.board)
	_refresh_ui()


func _save_and_benchmark_home() -> void:
	if _game_mode != GameMode.HOME_WORKSHOP:
		return
	profile.home_board_json = sim.board.to_json()
	var bench := ThermoSim.benchmark_board_json(profile.home_board_json, 20)
	profile.home_power_benchmark = bench
	profile.home_credits_per_min = float(bench) * 0.5
	if profile.last_claim_unix <= 0:
		profile.last_claim_unix = int(Time.get_unix_time_from_system())
	profile.save_profile()


func _count_placed_on_board(part_id: String) -> int:
	var count := 0
	for part in sim.board.parts.values():
		if part.part_id == part_id:
			count += 1
	return count


func _get_available_stock(part_id: String) -> int:
	match _game_mode:
		GameMode.SANDBOX:
			return 999
		GameMode.HOME_WORKSHOP:
			return maxi(0, profile.get_permanent_stock(part_id) - _count_placed_on_board(part_id))
		GameMode.CONTRACT:
			return run_state.get_stock(part_id)
	return 0


func _on_sandbox_pressed() -> void:
	if _modal_open:
		return
	if _game_mode == GameMode.SANDBOX:
		_open_hub_overlay()
	else:
		_enter_sandbox_mode()


func _on_speed_pressed() -> void:
	_speed_idx = (_speed_idx + 1) % SPEED_OPTIONS.size()
	_tick_timer.wait_time = _get_tick_duration()
	_update_toolbar_states()


func _on_mute_pressed() -> void:
	_is_muted = not _is_muted
	_update_toolbar_states()


func _on_drop_pressed() -> void:
	if _is_endless_like() and _is_running:
		sim.trigger_all_tanks()


func _is_endless_like() -> bool:
	return _game_mode == GameMode.HOME_WORKSHOP or _game_mode == GameMode.SANDBOX


func _select_part(part_id: String) -> void:
	_selected_part_id = part_id
	_tool_mode = ToolMode.PLACE
	_update_toolbar_states()
	_update_left_panel()


func _on_left_toggle_pressed() -> void:
	_left_collapsed = not _left_collapsed
	left_panel_body.visible = not _left_collapsed
	left_toggle_btn.text = "Info >>" if _left_collapsed else "Info <<"


func _on_rotate_pressed() -> void:
	_tool_mode = ToolMode.ROTATE
	_update_toolbar_states()


func _on_erase_pressed() -> void:
	_tool_mode = ToolMode.ERASE
	_update_toolbar_states()


func _can_edit_grid() -> bool:
	if _modal_open:
		return false
	return not _is_running or _is_endless_like()


func _update_toolbar_states() -> void:
	var edit_locked := not _can_edit_grid()
	for id in _part_buttons.keys():
		var btn: Button = _part_buttons[id]
		var def: ThermoData.PartDef = ThermoData.PART_DEFS[id]
		if _game_mode == GameMode.SANDBOX:
			btn.text = "%s (∞)" % def.short_label
			btn.disabled = edit_locked
			btn.modulate = Color.WHITE
		else:
			var stock := _get_available_stock(id)
			btn.text = "%s (%d)" % [def.short_label, stock]
			btn.disabled = edit_locked or stock <= 0
			btn.modulate = Color(1, 1, 1, 0.45) if stock <= 0 else Color.WHITE
		btn.button_pressed = (_tool_mode == ToolMode.PLACE and _selected_part_id == id)

	var mult := _get_speed_mult()
	speed_button.text = "0.5x" if is_equal_approx(mult, 0.5) else ("%dx" % int(mult))
	mute_button.button_pressed = _is_muted
	mute_button.text = "Muted" if _is_muted else "SFX On"

	rotate_button.button_pressed = (_tool_mode == ToolMode.ROTATE)
	rotate_button.disabled = edit_locked
	erase_button.button_pressed = (_tool_mode == ToolMode.ERASE)
	erase_button.disabled = edit_locked
	load_loop_button.disabled = _is_running or _modal_open
	sandbox_button.button_pressed = (_game_mode == GameMode.SANDBOX)
	sandbox_button.disabled = _modal_open
	sandbox_button.text = "Exit Sand" if _game_mode == GameMode.SANDBOX else "Sandbox"
	run_reset_button.disabled = _modal_open
	run_reset_button.text = "RESET" if _is_running else "RUN"
	drop_button.visible = _is_endless_like() and _is_running


func _update_left_panel() -> void:
	var def: ThermoData.PartDef = ThermoData.PART_DEFS.get(_selected_part_id, null)
	if def:
		tooltip_label.text = "[%s]\n%s" % [def.display_name, def.description]

	if _game_mode == GameMode.HOME_WORKSHOP:
		upgrades_label.text = "Home Workshop (10x10)\nOutput: %.1f Credits/min\n(20-tick rate: %d Power)\n\nAuto-saved to Profile." % [
			profile.home_credits_per_min,
			profile.home_power_benchmark,
		]
		return
	elif _game_mode == GameMode.SANDBOX:
		upgrades_label.text = "Sandbox (10x10)\nUnlimited Live-Edit Mode."
		return

	var rect := sim.board.unlocked_rect
	var lines: PackedStringArray = [
		"Stage %d: %s" % [run_state.stage_id, run_state.stage_title],
		"Room: %dx%d" % [rect.size.x, rect.size.y],
	]
	if run_state.toolbox_parts.is_empty():
		lines.append("Toolbox: None")
	else:
		var tb_names: PackedStringArray = []
		for pid in run_state.toolbox_parts:
			var pdef: ThermoData.PartDef = ThermoData.PART_DEFS.get(pid, null)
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
			var u_name: String = ThermoData.UPGRADE_NAMES.get(u_id, u_id)
			lines.append("- %s x%d" % [u_name, counts[u_id]])
	upgrades_label.text = "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	if _modal_open:
		board_3d.set_hover_cell(Vector2i(-1, -1), false)
		return

	if event is InputEventMagnifyGesture:
		camera.size /= maxf(0.1, event.factor)
		_clamp_camera()
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			camera.size -= ZOOM_STEP
			_clamp_camera()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			camera.size += ZOOM_STEP
			_clamp_camera()
			return
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_is_pan_button_down = event.pressed
			_last_drag_pos = event.position
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_is_left_down = true
				_did_drag_pan = false
				_left_press_pos = event.position
				_last_drag_pos = event.position
			else:
				if _is_left_down and not _did_drag_pan and _can_edit_grid():
					_handle_grid_tap(event.position)
				_is_left_down = false
				_did_drag_pan = false
			return

	if event is InputEventMouseMotion:
		if _is_pan_button_down:
			_pan_camera_by_screen_delta(event.position - _last_drag_pos)
			_last_drag_pos = event.position
			return
		if _is_left_down:
			if not _did_drag_pan and event.position.distance_to(_left_press_pos) > DRAG_THRESHOLD_PX:
				_did_drag_pan = true
			if _did_drag_pan:
				_pan_camera_by_screen_delta(event.position - _last_drag_pos)
			_last_drag_pos = event.position
			return

		if _can_edit_grid():
			var cell := _screen_to_grid(event.position)
			board_3d.set_hover_cell(cell, sim.board.is_in_bounds(cell))
		else:
			board_3d.set_hover_cell(Vector2i(-1, -1), false)


func _screen_to_grid(screen_pos: Vector2) -> Vector2i:
	var origin := camera.project_ray_origin(screen_pos)
	var normal := camera.project_ray_normal(screen_pos)
	var grid_plane := Plane(Vector3.BACK, 0.0)
	var hit: Variant = grid_plane.intersects_ray(origin, normal)
	if hit is Vector3:
		var hit_vec: Vector3 = hit
		return Vector2i(roundi(hit_vec.x), roundi(-hit_vec.y))
	return Vector2i(-1, -1)


func _handle_grid_tap(screen_pos: Vector2) -> void:
	var cell := _screen_to_grid(screen_pos)
	if not sim.board.is_in_bounds(cell):
		return

	var existing := sim.board.get_part(cell)

	match _tool_mode:
		ToolMode.ERASE:
			if existing != null:
				if _game_mode == GameMode.CONTRACT:
					run_state.refund_part(existing.part_id)
				sim.board.remove_part(cell)
		ToolMode.ROTATE:
			if existing != null:
				existing.rotation = posmod(existing.rotation + 1, 2)
		ToolMode.PLACE:
			if existing != null and existing.part_id == _selected_part_id and _selected_part_id == "angled_pipe":
				existing.rotation = posmod(existing.rotation + 1, 2)
			elif _get_available_stock(_selected_part_id) > 0:
				if _game_mode == GameMode.CONTRACT:
					if existing != null:
						run_state.refund_part(existing.part_id)
					run_state.consume_part(_selected_part_id)
				sim.board.set_part(ThermoData.PartInstance.new(_selected_part_id, cell, 0))
				if _is_running:
					sim.notify_part_placed(cell, _selected_part_id)

	board_3d.sync_board(sim.board)
	if _is_running:
		board_3d.sync_packets(sim.packets, _get_tick_duration())
	if _game_mode == GameMode.HOME_WORKSHOP:
		_save_and_benchmark_home()
	_refresh_ui()


func _on_run_reset_pressed() -> void:
	if _modal_open:
		return
	if _is_running:
		_stop_run_phase()
	else:
		_start_run_phase()


func _start_run_phase() -> void:
	_is_running = true
	_round_won_pending = false
	_combo_count = 0
	continue_banner.hide()

	if _is_endless_like():
		sim.infinite_mode = true
		sim.steam_bonus = 0
		sim.water_bonus = 0
	else:
		sim.infinite_mode = false
		board_3d.set_hover_cell(Vector2i(-1, -1), false)
		sim.configure_from_run(run_state)

	sim.reset()
	_tick_timer.wait_time = _get_tick_duration()
	_update_toolbar_states()
	_refresh_ui()
	_tick_timer.start()
	_on_tick_timer_timeout()


func _stop_run_phase() -> void:
	_tick_timer.stop()
	_is_running = false
	_round_won_pending = false
	_combo_count = 0
	continue_banner.hide()
	sim.infinite_mode = _is_endless_like()
	sim.reset()
	_update_toolbar_states()
	_refresh_ui()


func _on_tick_timer_timeout() -> void:
	if sim.is_finished():
		_tick_timer.stop()
		return
	sim.step_tick()


func _on_sim_tick_completed(_tick: int, _power: int, packets: Array) -> void:
	board_3d.sync_packets(packets, _get_tick_duration())
	_refresh_ui()


func _on_sim_turbine_scored(grid_pos: Vector2i, points: int) -> void:
	board_3d.punch_turbine(grid_pos)
	_spawn_score_popup(grid_pos, points)
	_play_combo_chime()


func _spawn_score_popup(grid_pos: Vector2i, points: int) -> void:
	var world_pos := ThermoData.grid_to_world(grid_pos) + Vector3(0.0, 0.35, 0.4)
	var screen_pos := camera.unproject_position(world_pos)
	var lbl := Label.new()
	lbl.text = "+%d" % points
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25))
	lbl.position = screen_pos - Vector2(20, 14)
	popup_layer.add_child(lbl)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 48.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func _on_sim_reset() -> void:
	board_3d.clear_packets()
	_refresh_ui()


func _on_sim_finished(final_power: int, quota_met: bool) -> void:
	if _is_endless_like():
		return

	if quota_met:
		if not _round_won_pending:
			run_state.total_run_score += final_power
			_round_won_pending = true
		sim.infinite_mode = true
		continue_banner.text = "Stage Cleared! Claim Guild Reward →" if run_state.round_index >= run_state.max_rounds else "Quota Met! Continue to Draft →"
		continue_banner.show()
		_refresh_ui()
	else:
		_tick_timer.stop()
		_is_running = false
		_refresh_ui()
		_open_fail_overlay(final_power, run_state.get_current_quota())


func _on_continue_banner_pressed() -> void:
	if not _round_won_pending:
		return
	_round_won_pending = false
	_tick_timer.stop()
	_is_running = false
	sim.infinite_mode = false
	continue_banner.hide()
	sim.reset()
	_refresh_ui()

	if run_state.round_index < run_state.max_rounds:
		_open_draft_overlay()
	else:
		_open_guild_reward_overlay()


func _open_draft_overlay() -> void:
	_modal_open = true
	_rerolls_left = 1 + clampi(profile.bonus_rerolls, 0, 2)
	_update_toolbar_states()
	_roll_and_populate_draft()
	draft_overlay.show()


func _roll_and_populate_draft() -> void:
	_current_draft_options = ThermoData.roll_draft_options(3, sim.board.is_max_expanded())

	for child in draft_cards_container.get_children():
		child.queue_free()

	for i in range(_current_draft_options.size()):
		var opt := _current_draft_options[i]
		var card := Button.new()
		card.custom_minimum_size = Vector2(220, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.text = "%s\n\n%s" % [opt["title"], opt["desc"]]
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.pressed.connect(func(): _on_draft_card_selected(i))
		draft_cards_container.add_child(card)

	reroll_button.text = "Reroll (%d Left)" % _rerolls_left
	reroll_button.disabled = _rerolls_left <= 0


func _on_reroll_pressed() -> void:
	if _rerolls_left <= 0:
		return
	_rerolls_left -= 1
	_roll_and_populate_draft()


func _on_draft_card_selected(idx: int) -> void:
	if idx < 0 or idx >= _current_draft_options.size():
		return
	run_state.apply_draft_option(_current_draft_options[idx], sim.board)
	run_state.round_index += 1
	if run_state.round_index in run_state.expand_rounds:
		sim.board.expand_grid()

	_modal_open = false
	_combo_count = 0
	draft_overlay.hide()
	sim.configure_from_run(run_state)
	sim.reset()
	board_3d.sync_board(sim.board)
	_refresh_ui()


func _open_guild_reward_overlay() -> void:
	_modal_open = true
	_update_toolbar_states()

	profile.highest_stage_unlocked = mini(3, maxi(profile.highest_stage_unlocked, run_state.stage_id + 1))
	profile.save_profile()

	guild_reward_title.text = "Stage %d Cleared! (Score: %d) — Pick 1 Guild Reward" % [run_state.stage_id, run_state.total_run_score]
	_current_guild_rewards = ThermoData.roll_guild_rewards()

	for child in guild_reward_cards.get_children():
		child.queue_free()

	for i in range(_current_guild_rewards.size()):
		var rew := _current_guild_rewards[i]
		var card := Button.new()
		card.custom_minimum_size = Vector2(230, 165)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.modulate = rew["color"]
		card.text = "%s\n+1 Rep\n\n%s\n(%s)" % [
			rew["guild_name"],
			rew["part_name"],
			rew["part_desc"],
		]
		card.pressed.connect(func(): _on_guild_reward_selected(i))
		guild_reward_cards.add_child(card)

	guild_reward_overlay.show()


func _on_guild_reward_selected(idx: int) -> void:
	if idx < 0 or idx >= _current_guild_rewards.size():
		return
	var rew := _current_guild_rewards[idx]
	var guild_key := str(rew["guild"])
	var part_id := str(rew["part_id"])

	profile.add_permanent_part(part_id, 1)
	profile.guild_rep[guild_key] = int(profile.guild_rep.get(guild_key, 0)) + 1
	profile.save_profile()

	guild_reward_overlay.hide()
	_open_hub_overlay()


func _open_fail_overlay(final_power: int, quota: int) -> void:
	_modal_open = true
	_update_toolbar_states()
	fail_info_label.text = "Scored %d / Quota %d" % [final_power, quota]
	fail_overlay.show()


func _on_retry_round_pressed() -> void:
	_modal_open = false
	_combo_count = 0
	fail_overlay.hide()
	sim.configure_from_run(run_state)
	sim.reset()
	_refresh_ui()


func _on_load_loop_pressed() -> void:
	if _is_running or _modal_open:
		return
	sim.board.from_json(ThermoData.get_test_loop_json())
	if _is_endless_like():
		sim.board.unlocked_rect = Rect2i(0, 0, ThermoData.GRID_WIDTH, ThermoData.GRID_HEIGHT)
	else:
		for pid in ThermoData.PART_ORDER:
			run_state.inventory[pid] = 99
	sim.configure_from_run(run_state)
	sim.reset()
	board_3d.sync_board(sim.board)
	_refresh_ui()


func _refresh_ui() -> void:
	match _game_mode:
		GameMode.HOME_WORKSHOP:
			round_label.text = "Home (%.1f Cr/m)" % profile.home_credits_per_min
			quota_label.text = "Quota: ∞"
			power_label.remove_theme_color_override("font_color")
		GameMode.SANDBOX:
			round_label.text = "Sandbox"
			quota_label.text = "Quota: ∞"
			power_label.remove_theme_color_override("font_color")
		GameMode.CONTRACT:
			round_label.text = "S%d · R%d/%d" % [run_state.stage_id, run_state.round_index, run_state.max_rounds]
			quota_label.text = "Quota: %d" % sim.target_quota
			if sim.power_score >= sim.target_quota:
				power_label.add_theme_color_override("font_color", Color(0.35, 0.95, 0.45))
			else:
				power_label.remove_theme_color_override("font_color")

	power_label.text = "Power: %d" % sim.power_score
	if sim.infinite_mode:
		tick_label.text = "Tick: %d (∞)" % sim.current_tick
	else:
		tick_label.text = "Tick: %d/%d" % [sim.current_tick, sim.max_ticks]

	_update_toolbar_states()
	_update_left_panel()
