class_name ThermoData
extends RefCounted

## Pure data classes, part registry, roguelike RunState, and Turso-ready JSON serialization
## for the 6x6 -> 8x8 -> 10x10 Water Thermodynamics Contraption game.

const GRID_WIDTH: int = 10
const GRID_HEIGHT: int = 10
const BASE_MAX_TICKS: int = 20

enum State {
	ICE,
	WATER,
	STEAM,
}


class PartDef extends RefCounted:
	var id: String
	var display_name: String
	var short_label: String
	var color: Color
	var rotatable: bool
	var description: String

	func _init(p_id: String, p_name: String, p_short: String, p_color: Color, p_rotatable: bool = false, p_desc: String = "") -> void:
		id = p_id
		display_name = p_name
		short_label = p_short
		color = p_color
		rotatable = p_rotatable
		description = p_desc


class PartInstance extends RefCounted:
	var part_id: String
	var pos: Vector2i
	var rotation: int

	func _init(p_id: String = "", p_pos: Vector2i = Vector2i.ZERO, p_rot: int = 0) -> void:
		part_id = p_id
		pos = p_pos
		rotation = posmod(p_rot, 2)

	func to_dict() -> Dictionary:
		return {
			"id": part_id,
			"x": pos.x,
			"y": pos.y,
			"rot": rotation,
		}

	static func from_dict(d: Dictionary) -> PartInstance:
		return PartInstance.new(
			str(d.get("id", "")),
			Vector2i(int(d.get("x", 0)), int(d.get("y", 0))),
			int(d.get("rot", 0))
		)


class WaterPacket extends RefCounted:
	var id: int
	var pos: Vector2i
	var state: State
	var last_dir: Vector2i
	var trapped_ticks: int = 0
	var power_mult: int = 1
	var superheated: bool = false

	func _init(p_id: int, p_pos: Vector2i, p_state: State = State.WATER, p_dir: Vector2i = Vector2i(0, 1)) -> void:
		id = p_id
		pos = p_pos
		state = p_state
		last_dir = p_dir


class BoardState extends RefCounted:
	var grid_size: Vector2i = Vector2i(GRID_WIDTH, GRID_HEIGHT)
	var unlocked_rect: Rect2i = Rect2i(2, 2, 6, 6)
	var parts: Dictionary = {} # Vector2i -> PartInstance

	func is_in_grid(pos: Vector2i) -> bool:
		return pos.x >= 0 and pos.x < grid_size.x and pos.y >= 0 and pos.y < grid_size.y

	func is_in_bounds(pos: Vector2i) -> bool:
		return unlocked_rect.has_point(pos)

	func is_max_expanded() -> bool:
		return unlocked_rect == Rect2i(0, 0, grid_size.x, grid_size.y)

	func expand_grid() -> bool:
		if is_max_expanded():
			return false
		var full_rect := Rect2i(0, 0, grid_size.x, grid_size.y)
		var next_rect := unlocked_rect.grow(1).intersection(full_rect)
		if next_rect == unlocked_rect:
			return false
		unlocked_rect = next_rect
		return true

	func set_part(part: PartInstance) -> void:
		if is_in_bounds(part.pos) and ThermoData.PART_DEFS.has(part.part_id):
			parts[part.pos] = part

	func remove_part(pos: Vector2i) -> void:
		parts.erase(pos)

	func get_part(pos: Vector2i) -> PartInstance:
		return parts.get(pos, null)

	func clear() -> void:
		parts.clear()
		unlocked_rect = Rect2i(2, 2, 6, 6)

	func to_json() -> String:
		var serialized_parts: Array = []
		var sorted_keys := parts.keys()
		sorted_keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.y < b.y or (a.y == b.y and a.x < b.x)
		)
		for key in sorted_keys:
			var part: PartInstance = parts[key]
			serialized_parts.append(part.to_dict())

		return JSON.stringify({
			"grid_size": [grid_size.x, grid_size.y],
			"unlocked_rect": [
				unlocked_rect.position.x,
				unlocked_rect.position.y,
				unlocked_rect.size.x,
				unlocked_rect.size.y,
			],
			"parts": serialized_parts,
		})

	func from_json(json_str: String) -> bool:
		var parsed: Variant = JSON.parse_string(json_str)
		if not (parsed is Dictionary):
			return false

		var data: Dictionary = parsed
		var size_arr: Variant = data.get("grid_size", [GRID_WIDTH, GRID_HEIGHT])
		if size_arr is Array and size_arr.size() >= 2:
			grid_size = Vector2i(int(size_arr[0]), int(size_arr[1]))

		var rect_arr: Variant = data.get("unlocked_rect", [2, 2, 6, 6])
		if rect_arr is Array and rect_arr.size() >= 4:
			unlocked_rect = Rect2i(int(rect_arr[0]), int(rect_arr[1]), int(rect_arr[2]), int(rect_arr[3]))
		else:
			unlocked_rect = Rect2i(2, 2, 6, 6)

		parts.clear()
		var raw_parts: Variant = data.get("parts", [])
		if raw_parts is Array:
			for item in raw_parts:
				if item is Dictionary:
					var inst := PartInstance.from_dict(item)
					set_part(inst)
		return true


class RunState extends RefCounted:
	var stage_id: int = 1
	var stage_title: String = "Sector 4 Soup Heater"
	var round_index: int = 1
	var max_rounds: int = 3
	var quotas: Array[int] = [20, 40, 65]
	var expand_rounds: Array[int] = [3]
	var inventory: Dictionary = {}
	var toolbox_parts: Array[String] = []
	var upgrades: Array[String] = []
	var total_run_score: int = 0

	func _init() -> void:
		start_stage(1, [])

	func reset_new_run() -> void:
		start_stage(stage_id, toolbox_parts)

	func start_stage(p_stage_id: int, p_toolbox: Array[String] = []) -> void:
		var stage_def := ThermoData.get_stage_def(p_stage_id)
		stage_id = int(stage_def["id"])
		stage_title = str(stage_def["title"])
		max_rounds = int(stage_def["rounds"])

		quotas.clear()
		for q in stage_def["quotas"]:
			quotas.append(int(q))

		expand_rounds.clear()
		for er in stage_def["expand_rounds"]:
			expand_rounds.append(int(er))

		round_index = 1
		total_run_score = 0
		upgrades.clear()
		toolbox_parts = p_toolbox.duplicate()

		# Borrowed Starter Kit
		inventory = {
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
		# Add permanent parts brought from Mechanic's Toolbox
		for pid in toolbox_parts:
			if ThermoData.PART_DEFS.has(pid):
				inventory[pid] = get_stock(pid) + 1

	func get_stock(part_id: String) -> int:
		return int(inventory.get(part_id, 0))

	func consume_part(part_id: String) -> bool:
		var cur := get_stock(part_id)
		if cur <= 0:
			return false
		inventory[part_id] = cur - 1
		return true

	func refund_part(part_id: String) -> void:
		inventory[part_id] = get_stock(part_id) + 1

	func get_current_quota() -> int:
		return quotas[clampi(round_index - 1, 0, quotas.size() - 1)]

	func get_upgrade_count(upgrade_id: String) -> int:
		var count := 0
		for u in upgrades:
			if u == upgrade_id:
				count += 1
		return count

	func get_max_ticks() -> int:
		return ThermoData.BASE_MAX_TICKS + 3 * get_upgrade_count("extended_cycle")

	func apply_draft_option(option: Dictionary, board: BoardState = null) -> void:
		if option.has("parts"):
			var bundle: Dictionary = option["parts"]
			for pid in bundle.keys():
				inventory[pid] = get_stock(pid) + int(bundle[pid])
		if option.has("upgrade"):
			upgrades.append(str(option["upgrade"]))
		if option.get("expand", false) and board != null:
			board.expand_grid()


const PART_ORDER: Array[String] = [
	"water_tank",
	"angled_pipe",
	"pipe",
	"boiler",
	"turbine",
	"condenser",
	"splitter",
	"pressure_valve",
	"overclock_boiler",
]

static var PART_DEFS: Dictionary = {
	"water_tank": PartDef.new("water_tank", "Water Tank", "Tank", Color(0.2, 0.55, 0.95), false, "Spawns 1 Water packet on Tick 1."),
	"angled_pipe": PartDef.new("angled_pipe", "Angled Pipe", "Angle", Color(0.75, 0.78, 0.82), true, "Deflects packets 90 deg (\\ or /). Tap to rotate."),
	"pipe": PartDef.new("pipe", "Straight Pipe", "Pipe", Color(0.5, 0.55, 0.62), false, "Preserves packet direction against gravity."),
	"boiler": PartDef.new("boiler", "Boiler", "Boiler", Color(0.95, 0.42, 0.18), false, "Heats Water into rising Steam."),
	"turbine": PartDef.new("turbine", "Turbine", "Turbine", Color(0.95, 0.82, 0.2), false, "Scores +10 Power for Steam (+2 Water)."),
	"condenser": PartDef.new("condenser", "Condenser", "Condense", Color(0.3, 0.85, 0.9), false, "Cools Steam back into falling Water."),
	"splitter": PartDef.new("splitter", "Splitter", "Split", Color(0.65, 0.25, 0.9), false, "Splits packet into 2 perpendicular streams."),
	"pressure_valve": PartDef.new("pressure_valve", "Pressure Valve", "Valve", Color(0.68, 0.14, 0.18), false, "Holds packet 3 ticks, then grants 3x Turbine Power."),
	"overclock_boiler": PartDef.new("overclock_boiler", "Overclock Boiler", "OC Boil", Color(0.95, 0.2, 0.75), false, "Solid. Superheats cell above: 2 tiles/tick & 2x Power."),
}

const UPGRADE_NAMES: Dictionary = {
	"copper_coils": "Copper Coils (+5 Steam Power)",
	"hydro_fins": "Hydro Fins (+4 Water Power)",
	"extended_cycle": "Extended Cycle (+3 Ticks)",
}

const DRAFT_POOL: Array[Dictionary] = [
	{"id": "plumbing_power", "title": "Plumbing & Power", "desc": "+2 Angled Pipe, +2 Pipe, +1 Turbine", "parts": {"angled_pipe": 2, "pipe": 2, "turbine": 1}},
	{"id": "turbine_kit", "title": "Turbine Kit", "desc": "+2 Turbine, +1 Angled Pipe", "parts": {"turbine": 2, "angled_pipe": 1}},
	{"id": "thermal_core", "title": "Thermal Core", "desc": "+1 Boiler, +1 Condenser, +1 Pipe", "parts": {"boiler": 1, "condenser": 1, "pipe": 1}},
	{"id": "extra_tank", "title": "Extra Tank", "desc": "+1 Water Tank, +2 Angled Pipe", "parts": {"water_tank": 1, "angled_pipe": 2}},
	{"id": "splitter_module", "title": "Splitter Module", "desc": "+1 Splitter, +2 Pipe", "parts": {"splitter": 1, "pipe": 2}},
	{"id": "pressure_valve_kit", "title": "Pressure Valve", "desc": "+1 Pressure Valve, +1 Turbine", "parts": {"pressure_valve": 1, "turbine": 1}},
	{"id": "overclock_boiler_kit", "title": "Overclock Boiler", "desc": "+1 Overclock Boiler, +1 Condenser", "parts": {"overclock_boiler": 1, "condenser": 1}},
	{"id": "room_expansion", "title": "Room Expansion", "desc": "Unlock +1 outer ring early, +2 Pipe, +2 Angled Pipe", "parts": {"pipe": 2, "angled_pipe": 2}, "expand": true},
	{"id": "copper_coils", "title": "Copper Coils", "desc": "Passive: +5 Power when Steam hits a Turbine", "upgrade": "copper_coils"},
	{"id": "hydro_fins", "title": "Hydro Fins", "desc": "Passive: +4 Power when Water hits a Turbine", "upgrade": "hydro_fins"},
	{"id": "extended_cycle", "title": "Extended Cycle", "desc": "Passive: +3 Ticks per round", "upgrade": "extended_cycle"},
]


const STAGES: Array[Dictionary] = [
	{
		"id": 1,
		"title": "Sector 4 Soup Heater",
		"rounds": 3,
		"quotas": [20, 40, 65],
		"expand_rounds": [3],
	},
	{
		"id": 2,
		"title": "Hydroponics Steam Loop",
		"rounds": 4,
		"quotas": [25, 50, 85, 130],
		"expand_rounds": [3],
	},
	{
		"id": 3,
		"title": "Reactor Core Overhaul",
		"rounds": 5,
		"quotas": [30, 60, 100, 150, 210],
		"expand_rounds": [3, 5],
	},
]

const GUILD_REWARDS: Array[Dictionary] = [
	{
		"guild": "overclockers",
		"guild_name": "The Overclockers",
		"color": Color(0.95, 0.52, 0.18),
		"pool": ["overclock_boiler", "turbine"],
	},
	{
		"guild": "growers",
		"guild_name": "The Growers",
		"color": Color(0.28, 0.85, 0.42),
		"pool": ["splitter", "condenser", "water_tank"],
	},
	{
		"guild": "breachers",
		"guild_name": "The Breachers",
		"color": Color(0.7, 0.35, 0.95),
		"pool": ["pressure_valve", "angled_pipe"],
	},
]


static func get_stage_def(p_stage_id: int) -> Dictionary:
	for s in STAGES:
		if int(s["id"]) == p_stage_id:
			return s
	return STAGES[0]


static func roll_guild_rewards() -> Array[Dictionary]:
	var rewards: Array[Dictionary] = []
	for g in GUILD_REWARDS:
		var pool: Array = g["pool"]
		var picked_id: String = str(pool[randi() % pool.size()])
		var def: PartDef = PART_DEFS.get(picked_id, null)
		rewards.append({
			"guild": g["guild"],
			"guild_name": g["guild_name"],
			"color": g["color"],
			"part_id": picked_id,
			"part_name": def.display_name if def else picked_id,
			"part_desc": def.description if def else "",
		})
	return rewards


static func roll_draft_options(count: int = 3, exclude_room_expansion: bool = false) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for opt in DRAFT_POOL:
		if exclude_room_expansion and opt.get("id", "") == "room_expansion":
			continue
		pool.append(opt)
	pool.shuffle()
	var picks: Array[Dictionary] = []
	for i in range(mini(count, pool.size())):
		picks.append(pool[i])
	return picks


static func grid_to_world(pos: Vector2i) -> Vector3:
	return Vector3(float(pos.x), -float(pos.y), 0.0)


static func get_test_loop_json() -> String:
	return JSON.stringify({
		"grid_size": [10, 10],
		"unlocked_rect": [2, 2, 6, 6],
		"parts": [
			{"id": "water_tank", "x": 4, "y": 2, "rot": 0},
			{"id": "condenser", "x": 4, "y": 3, "rot": 0},
			{"id": "pipe", "x": 5, "y": 3, "rot": 0},
			{"id": "angled_pipe", "x": 6, "y": 3, "rot": 0},
			{"id": "turbine", "x": 6, "y": 4, "rot": 0},
			{"id": "turbine", "x": 6, "y": 5, "rot": 0},
			{"id": "angled_pipe", "x": 4, "y": 6, "rot": 0},
			{"id": "pipe", "x": 5, "y": 6, "rot": 0},
			{"id": "boiler", "x": 6, "y": 6, "rot": 0},
		],
	})
