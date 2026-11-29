class_name HubOverlay
extends Node

## Manages the Ark Hub modal: Stage selector, Mechanic's Toolbox, and Idle Credits collector.

signal start_contract_requested(stage_id: int)
signal home_workshop_requested
signal shop_requested
signal profile_reset_requested

var _overlay: ColorRect
var _rep_lbl: Label
var _idle_rate_lbl: Label
var _collect_btn: Button
var _stages_row: HBoxContainer
var _toolbox_slots: HBoxContainer
var _perm_grid: HBoxContainer
var _start_btn: Button
var _home_btn: Button
var _shop_btn: Button
var _idle_hr_btn: Button
var _reset_save_btn: Button

var _profile: ProfileStore
var _idle_refresh_timer: Timer
var _selected_stage_id: int = 1


func bind_overlay(p_overlay: ColorRect, p_profile: ProfileStore) -> void:
	_overlay = p_overlay
	_profile = p_profile

	_rep_lbl = _overlay.get_node("Panel/VBox/RepLabel")
	_idle_rate_lbl = _overlay.get_node("Panel/VBox/IdleRow/IdleRateLabel")
	_collect_btn = _overlay.get_node("Panel/VBox/IdleRow/CollectButton")
	_stages_row = _overlay.get_node("Panel/VBox/StagesRow")
	_toolbox_slots = _overlay.get_node("Panel/VBox/ToolboxRow/SlotsBox")
	_perm_grid = _overlay.get_node("Panel/VBox/PermPartsRow")
	_start_btn = _overlay.get_node("Panel/VBox/FooterRow/StartContractButton")
	_home_btn = _overlay.get_node("Panel/VBox/FooterRow/HomeWorkshopButton")
	_shop_btn = _overlay.get_node("Panel/VBox/FooterRow/ArkShopButton")
	_idle_hr_btn = _overlay.get_node("Panel/VBox/FooterRow/AddIdleHourButton")
	_reset_save_btn = _overlay.get_node("Panel/VBox/FooterRow/ResetSaveButton")

	_idle_refresh_timer = Timer.new()
	_idle_refresh_timer.wait_time = 1.0
	_idle_refresh_timer.timeout.connect(_on_idle_refresh_timeout)
	add_child(_idle_refresh_timer)

	_collect_btn.pressed.connect(func():
		_profile.claim_pending_credits()
		refresh_ui()
	)
	_idle_hr_btn.pressed.connect(func():
		_profile.debug_add_idle_hour()
		refresh_ui()
	)
	_reset_save_btn.pressed.connect(func():
		_profile.reset_profile()
		_selected_stage_id = 1
		profile_reset_requested.emit()
		refresh_ui()
	)
	_start_btn.pressed.connect(func():
		_idle_refresh_timer.stop()
		start_contract_requested.emit(_selected_stage_id)
	)
	_home_btn.pressed.connect(func():
		_idle_refresh_timer.stop()
		home_workshop_requested.emit()
	)
	_shop_btn.pressed.connect(func():
		_idle_refresh_timer.stop()
		shop_requested.emit()
	)


func open() -> void:
	_selected_stage_id = clampi(_selected_stage_id, 1, _profile.highest_stage_unlocked)
	refresh_ui()
	_overlay.show()
	_idle_refresh_timer.start()


func hide_overlay() -> void:
	_idle_refresh_timer.stop()
	_overlay.hide()


func _on_idle_refresh_timeout() -> void:
	if _overlay.visible:
		_refresh_idle_bar()


func _refresh_idle_bar() -> void:
	_idle_rate_lbl.text = "Home Rate: %.1f Credits/min (Cap: 4h)" % _profile.home_credits_per_min
	var pending := _profile.get_pending_credits()
	_collect_btn.text = "Collect (+%d Credits)" % pending
	_collect_btn.disabled = pending <= 0


func refresh_ui() -> void:
	var rep := _profile.guild_rep
	_rep_lbl.text = "Ark Credits: %d  |  Rep — Overclockers: %d  |  Growers: %d  |  Breachers: %d" % [
		_profile.credits,
		int(rep.get("overclockers", 0)),
		int(rep.get("growers", 0)),
		int(rep.get("breachers", 0)),
	]
	_refresh_idle_bar()

	for child in _stages_row.get_children():
		child.queue_free()
	for stage_def in PartRegistry.STAGES:
		var sid := int(stage_def["id"])
		var unlocked := sid <= _profile.highest_stage_unlocked
		var card := Button.new()
		card.custom_minimum_size = Vector2(210, 105)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.toggle_mode = true
		card.button_pressed = (sid == _selected_stage_id)
		card.disabled = not unlocked
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var lock_txt := "LOCKED" if not unlocked else ("%d Rounds" % int(stage_def["rounds"]))
		card.text = "Stage %d: %s\n%s\nQuotas: %s" % [sid, stage_def["title"], lock_txt, str(stage_def["quotas"])]
		card.pressed.connect(func():
			_selected_stage_id = sid
			refresh_ui()
		)
		_stages_row.add_child(card)

	for child in _toolbox_slots.get_children():
		child.queue_free()
	for slot_idx in range(_profile.toolbox_slots):
		var slot_btn := Button.new()
		slot_btn.custom_minimum_size = Vector2(120, 46)
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if slot_idx < _profile.selected_toolbox.size():
			var pid := _profile.selected_toolbox[slot_idx]
			var def: PartRegistry.PartDef = PartRegistry.PART_DEFS.get(pid, null)
			slot_btn.text = "%s [x]" % (def.short_label if def else pid)
			slot_btn.pressed.connect(func():
				_profile.remove_from_toolbox_at(slot_idx)
				refresh_ui()
			)
		else:
			slot_btn.text = "[Empty]"
			slot_btn.disabled = true
		_toolbox_slots.add_child(slot_btn)

	for child in _perm_grid.get_children():
		child.queue_free()
	for pid in PartRegistry.PART_ORDER:
		var owned := _profile.get_permanent_stock(pid)
		var used := _profile.get_toolbox_count(pid)
		var avail := maxi(0, owned - used)
		var def: PartRegistry.PartDef = PartRegistry.PART_DEFS[pid]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(88, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s\n(%d/%d)" % [def.short_label, avail, owned]
		btn.disabled = avail <= 0 or _profile.selected_toolbox.size() >= _profile.toolbox_slots
		btn.pressed.connect(func():
			_profile.add_to_toolbox(pid)
			refresh_ui()
		)
		_perm_grid.add_child(btn)
