class_name DraftShopOverlay
extends Node

## Manages the Draft Screen (with rerolls), Stage Clear Guild Reward screen, and Ark Shop modal.

signal draft_option_picked(option: Dictionary)
signal guild_reward_picked(reward: Dictionary)
signal shop_closed
signal theme_changed

var _draft_overlay: ColorRect
var _draft_cards: HBoxContainer
var _reroll_btn: Button

var _guild_overlay: ColorRect
var _guild_title: Label
var _guild_cards: HBoxContainer

var _shop_overlay: ColorRect
var _shop_credits_lbl: Label
var _shop_upgrades_row: HBoxContainer
var _shop_themes_row: HBoxContainer
var _shop_back_btn: Button

var _profile: ProfileStore
var _rerolls_left: int = 1
var _exclude_room_expansion: bool = false
var _current_draft_options: Array[Dictionary] = []
var _current_guild_rewards: Array[Dictionary] = []


func bind_overlays(
	p_draft: ColorRect,
	p_guild: ColorRect,
	p_shop: ColorRect,
	p_profile: ProfileStore
) -> void:
	_draft_overlay = p_draft
	_guild_overlay = p_guild
	_shop_overlay = p_shop
	_profile = p_profile

	_draft_cards = _draft_overlay.get_node("Panel/VBox/Cards")
	_reroll_btn = _draft_overlay.get_node("Panel/VBox/RerollButton")
	_guild_title = _guild_overlay.get_node("Panel/VBox/Title")
	_guild_cards = _guild_overlay.get_node("Panel/VBox/Cards")
	_shop_credits_lbl = _shop_overlay.get_node("Panel/VBox/CreditsLabel")
	_shop_upgrades_row = _shop_overlay.get_node("Panel/VBox/UpgradesRow")
	_shop_themes_row = _shop_overlay.get_node("Panel/VBox/ThemesRow")
	_shop_back_btn = _shop_overlay.get_node("Panel/VBox/BackToHubButton")

	_reroll_btn.pressed.connect(_on_reroll_pressed)
	_shop_back_btn.pressed.connect(func():
		_shop_overlay.hide()
		shop_closed.emit()
	)


func hide_all() -> void:
	_draft_overlay.hide()
	_guild_overlay.hide()
	_shop_overlay.hide()


func open_draft(bonus_rerolls: int, exclude_expansion: bool) -> void:
	_rerolls_left = 1 + clampi(_profile.bonus_rerolls, 0, 2) + bonus_rerolls
	_exclude_room_expansion = exclude_expansion
	_roll_and_populate_draft()
	_draft_overlay.show()


func open_guild_reward(stage_id: int, total_run_score: int) -> void:
	_guild_title.text = "Stage %d Cleared! (Score: %d) — Pick 1 Guild Reward" % [stage_id, total_run_score]
	_current_guild_rewards = PartRegistry.roll_guild_rewards()

	for child in _guild_cards.get_children():
		child.queue_free()
	for i in range(_current_guild_rewards.size()):
		var rew := _current_guild_rewards[i]
		var card := Button.new()
		card.custom_minimum_size = Vector2(230, 165)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.modulate = rew["color"]
		card.text = "%s\n+1 Rep\n\n%s\n(%s)" % [rew["guild_name"], rew["part_name"], rew["part_desc"]]
		card.pressed.connect(func():
			_guild_overlay.hide()
			guild_reward_picked.emit(_current_guild_rewards[i])
		)
		_guild_cards.add_child(card)
	_guild_overlay.show()


func open_shop() -> void:
	_refresh_shop_ui()
	_shop_overlay.show()


func _roll_and_populate_draft() -> void:
	_current_draft_options = PartRegistry.roll_draft_options(3, _exclude_room_expansion)
	for child in _draft_cards.get_children():
		child.queue_free()
	for i in range(_current_draft_options.size()):
		var opt := _current_draft_options[i]
		var card := Button.new()
		card.custom_minimum_size = Vector2(220, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.text = "%s\n\n%s" % [opt["title"], opt["desc"]]
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.pressed.connect(func():
			_draft_overlay.hide()
			draft_option_picked.emit(_current_draft_options[i])
		)
		_draft_cards.add_child(card)

	_reroll_btn.text = "Reroll (%d Left)" % _rerolls_left
	_reroll_btn.disabled = _rerolls_left <= 0


func _on_reroll_pressed() -> void:
	if _rerolls_left <= 0:
		return
	_rerolls_left -= 1
	_roll_and_populate_draft()


func _refresh_shop_ui() -> void:
	_shop_credits_lbl.text = "Ark Credits: %d" % _profile.credits
	for child in _shop_upgrades_row.get_children():
		child.queue_free()

	var tb_btn := Button.new()
	tb_btn.custom_minimum_size = Vector2(220, 100)
	tb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _profile.toolbox_slots >= 5:
		tb_btn.text = "Toolbox Slot +1\n(5/5 Slots)\nMAXED"
		tb_btn.disabled = true
	else:
		var cost := 150 if _profile.toolbox_slots == 3 else 400
		tb_btn.text = "Toolbox Slot +1\n(%d -> %d Slots)\nBuy (%d Cr)" % [_profile.toolbox_slots, _profile.toolbox_slots + 1, cost]
		tb_btn.disabled = _profile.credits < cost
		tb_btn.pressed.connect(func():
			if _profile.credits >= cost and _profile.toolbox_slots < 5:
				_profile.credits -= cost
				_profile.toolbox_slots += 1
				_profile.save_profile()
				_refresh_shop_ui()
		)
	_shop_upgrades_row.add_child(tb_btn)

	var rr_btn := Button.new()
	rr_btn.custom_minimum_size = Vector2(220, 100)
	rr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _profile.bonus_rerolls >= 2:
		rr_btn.text = "Draft Reroll Chip\n(+2 Extra Rerolls)\nMAXED"
		rr_btn.disabled = true
	else:
		var cost := 120 if _profile.bonus_rerolls == 0 else 300
		rr_btn.text = "Draft Reroll Chip\n(+1 Extra Draft Reroll)\nBuy (%d Cr)" % cost
		rr_btn.disabled = _profile.credits < cost
		rr_btn.pressed.connect(func():
			if _profile.credits >= cost and _profile.bonus_rerolls < 2:
				_profile.credits -= cost
				_profile.bonus_rerolls += 1
				_profile.save_profile()
				_refresh_shop_ui()
		)
	_shop_upgrades_row.add_child(rr_btn)

	var pipe_btn := Button.new()
	pipe_btn.custom_minimum_size = Vector2(220, 100)
	pipe_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pipe_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pipe_btn.text = "Basic Pipe Pack\n+2 Straight, +2 Corner\nBuy (80 Cr)"
	pipe_btn.disabled = _profile.credits < 80
	pipe_btn.pressed.connect(func():
		if _profile.credits >= 80:
			_profile.credits -= 80
			_profile.add_permanent_part("pipe", 2)
			_profile.add_permanent_part("angled_pipe", 2)
			_profile.save_profile()
			_refresh_shop_ui()
	)
	_shop_upgrades_row.add_child(pipe_btn)

	for child in _shop_themes_row.get_children():
		child.queue_free()
	for t in PartRegistry.SHOP_THEMES:
		var tid := str(t["id"])
		var tname := str(t["name"])
		var tcost := int(t["cost"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 88)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if _profile.active_theme == tid:
			btn.text = "%s\nEquipped" % tname
			btn.disabled = true
			btn.modulate = Color(0.55, 1.0, 0.7)
		elif _profile.has_theme(tid):
			btn.text = "%s\nEquip" % tname
			btn.pressed.connect(func():
				_profile.active_theme = tid
				_profile.save_profile()
				theme_changed.emit()
				_refresh_shop_ui()
			)
		else:
			btn.text = "%s\nBuy (%d Cr)" % [tname, tcost]
			btn.disabled = _profile.credits < tcost
			btn.pressed.connect(func():
				if _profile.credits >= tcost and not _profile.has_theme(tid):
					_profile.credits -= tcost
					_profile.unlock_theme(tid)
					_profile.active_theme = tid
					_profile.save_profile()
					theme_changed.emit()
					_refresh_shop_ui()
			)
		_shop_themes_row.add_child(btn)
