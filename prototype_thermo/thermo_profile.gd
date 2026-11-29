class_name ThermoProfile
extends RefCounted

## Persistent player meta-progression saved to user://thermo_profile.json.
## Tracks permanent parts, Toolbox, Guild Rep, Ark Credits, idle rate, and themes.

const PROFILE_PATH: String = "user://thermo_profile.json"
const MAX_IDLE_SECONDS: int = 14400 # 4 hours

var permanent_inventory: Dictionary = {}
var toolbox_slots: int = 3
var selected_toolbox: Array[String] = []
var guild_rep: Dictionary = {"overclockers": 0, "growers": 0, "breachers": 0}
var highest_stage_unlocked: int = 1
var home_board_json: String = ""

var credits: int = 0
var home_power_benchmark: int = 0
var home_credits_per_min: float = 0.0
var last_claim_unix: int = 0
var bonus_rerolls: int = 0
var unlocked_themes: Array[String] = ["default"]
var active_theme: String = "default"


func _init() -> void:
	_apply_defaults()


func _apply_defaults() -> void:
	permanent_inventory = {
		"water_tank": 1,
		"boiler": 1,
		"condenser": 1,
		"turbine": 1,
		"angled_pipe": 2,
		"pipe": 1,
		"splitter": 0,
		"pressure_valve": 0,
		"overclock_boiler": 0,
	}
	toolbox_slots = 3
	selected_toolbox.clear()
	guild_rep = {
		"overclockers": 0,
		"growers": 0,
		"breachers": 0,
	}
	highest_stage_unlocked = 1
	home_board_json = ""

	credits = 0
	home_power_benchmark = 0
	home_credits_per_min = 0.0
	last_claim_unix = int(Time.get_unix_time_from_system())
	bonus_rerolls = 0
	unlocked_themes = ["default"]
	active_theme = "default"


func reset_profile() -> void:
	_apply_defaults()
	save_profile()


func get_permanent_stock(part_id: String) -> int:
	return int(permanent_inventory.get(part_id, 0))


func add_permanent_part(part_id: String, amount: int = 1) -> void:
	permanent_inventory[part_id] = get_permanent_stock(part_id) + amount


func get_toolbox_count(part_id: String) -> int:
	var count := 0
	for pid in selected_toolbox:
		if pid == part_id:
			count += 1
	return count


func add_to_toolbox(part_id: String) -> bool:
	if selected_toolbox.size() >= toolbox_slots:
		return false
	if get_toolbox_count(part_id) >= get_permanent_stock(part_id):
		return false
	selected_toolbox.append(part_id)
	save_profile()
	return true


func remove_from_toolbox_at(idx: int) -> void:
	if idx >= 0 and idx < selected_toolbox.size():
		selected_toolbox.remove_at(idx)
		save_profile()


func sanitize_toolbox() -> void:
	var valid: Array[String] = []
	var used: Dictionary = {}
	for pid in selected_toolbox:
		if valid.size() >= toolbox_slots:
			break
		var cur_used := int(used.get(pid, 0))
		if cur_used < get_permanent_stock(pid):
			valid.append(pid)
			used[pid] = cur_used + 1
	selected_toolbox = valid


func get_pending_credits() -> int:
	if home_credits_per_min <= 0.0 or last_claim_unix <= 0:
		return 0
	var now_unix := int(Time.get_unix_time_from_system())
	var elapsed_sec := maxi(0, now_unix - last_claim_unix)
	var capped_min := float(mini(elapsed_sec, MAX_IDLE_SECONDS)) / 60.0
	return int(floor(capped_min * home_credits_per_min))


func claim_pending_credits() -> int:
	var amount := get_pending_credits()
	if amount > 0:
		credits += amount
		last_claim_unix = int(Time.get_unix_time_from_system())
		save_profile()
		return amount
	return 0


func debug_add_idle_hour() -> void:
	if last_claim_unix <= 0:
		last_claim_unix = int(Time.get_unix_time_from_system())
	last_claim_unix -= 3600
	save_profile()


func has_theme(theme_id: String) -> bool:
	return unlocked_themes.has(theme_id)


func unlock_theme(theme_id: String) -> void:
	if not unlocked_themes.has(theme_id):
		unlocked_themes.append(theme_id)


func save_profile() -> void:
	var data := {
		"permanent_inventory": permanent_inventory,
		"toolbox_slots": toolbox_slots,
		"selected_toolbox": selected_toolbox,
		"guild_rep": guild_rep,
		"highest_stage_unlocked": highest_stage_unlocked,
		"home_board_json": home_board_json,
		"credits": credits,
		"home_power_benchmark": home_power_benchmark,
		"home_credits_per_min": home_credits_per_min,
		"last_claim_unix": last_claim_unix,
		"bonus_rerolls": bonus_rerolls,
		"unlocked_themes": unlocked_themes,
		"active_theme": active_theme,
	}
	var file := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


func load_profile() -> void:
	if not FileAccess.file_exists(PROFILE_PATH):
		_apply_defaults()
		save_profile()
		return

	var file := FileAccess.open(PROFILE_PATH, FileAccess.READ)
	if not file:
		_apply_defaults()
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		_apply_defaults()
		return

	var data: Dictionary = parsed
	_apply_defaults()

	var raw_inv: Variant = data.get("permanent_inventory", {})
	if raw_inv is Dictionary:
		for pid in raw_inv.keys():
			permanent_inventory[str(pid)] = int(raw_inv[pid])

	toolbox_slots = clampi(int(data.get("toolbox_slots", 3)), 3, 5)

	selected_toolbox.clear()
	var raw_tb: Variant = data.get("selected_toolbox", [])
	if raw_tb is Array:
		for item in raw_tb:
			selected_toolbox.append(str(item))

	var raw_rep: Variant = data.get("guild_rep", {})
	if raw_rep is Dictionary:
		for g in guild_rep.keys():
			if raw_rep.has(g):
				guild_rep[g] = int(raw_rep[g])

	highest_stage_unlocked = clampi(int(data.get("highest_stage_unlocked", 1)), 1, 3)
	home_board_json = str(data.get("home_board_json", ""))

	credits = maxi(0, int(data.get("credits", 0)))
	home_power_benchmark = maxi(0, int(data.get("home_power_benchmark", 0)))
	home_credits_per_min = maxf(0.0, float(data.get("home_credits_per_min", 0.0)))
	var saved_claim := int(data.get("last_claim_unix", 0))
	if saved_claim > 0:
		last_claim_unix = saved_claim
	bonus_rerolls = clampi(int(data.get("bonus_rerolls", 0)), 0, 2)

	var raw_themes: Variant = data.get("unlocked_themes", ["default"])
	if raw_themes is Array:
		unlocked_themes.clear()
		for t in raw_themes:
			unlocked_themes.append(str(t))
	if not unlocked_themes.has("default"):
		unlocked_themes.append("default")

	active_theme = str(data.get("active_theme", "default"))
	if not unlocked_themes.has(active_theme):
		active_theme = "default"

	sanitize_toolbox()
