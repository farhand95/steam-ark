class_name PartRegistry
extends RefCounted

## Central registry for part definitions, upgrades, draft pool, stages, guild rewards, and themes.

const GRID_WIDTH: int = 10
const GRID_HEIGHT: int = 10
const BASE_MAX_TICKS: int = 25
const TILE_VOLUME_CAP_ML: int = 1000
const TILE_VOLUME_CAP_CM3: int = 1000
const WATER_MASS_G: int = 1000
const STEAM_MASS_G: int = 500
const SHC_WATER: float = 4.184
const SHC_STEAM: float = 2.01
const SHC_ICE: float = 2.09
const LATENT_HEAT_VAPOR_J_PER_G: float = 2257.0
const POWER_PER_KJ: float = 0.2

const MATERIAL_PROPS: Dictionary = {
	"water": {"shc": 4.184, "conductivity": 0.609, "density_kg_m3": 1000.0, "vol_per_mass_cm3_g": 1.0, "tile_mass_g": 1000},
	"steam": {"shc": 2.01, "conductivity": 0.025, "density_kg_m3": 0.598, "vol_per_mass_cm3_g": 2.0, "tile_mass_g": 500},
	"ice": {"shc": 2.09, "conductivity": 2.18, "density_kg_m3": 917.0, "vol_per_mass_cm3_g": 1.09, "tile_mass_g": 1000},
	"metal_block": {"shc": 0.385, "conductivity": 60.0, "density_kg_m3": 8960.0, "vol_per_mass_cm3_g": 0.112, "tile_mass_g": 100000},
	"insulator_block": {"shc": 0.84, "conductivity": 0.0, "density_kg_m3": 2500.0, "vol_per_mass_cm3_g": 0.40, "tile_mass_g": 400000},
}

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
	var size: Vector2i
	var has_inlet_outlet: bool
	var description: String
	var thermal_mode: String
	var target_temp_c: float
	var delta_temp_c: float
	var max_flux_kj: float

	func _init(
		p_id: String,
		p_name: String,
		p_short: String,
		p_color: Color,
		p_rotatable: bool = false,
		p_desc: String = "",
		p_size: Vector2i = Vector2i(1, 1),
		p_has_io: bool = false,
		p_thermal_mode: String = "NONE",
		p_target_temp_c: float = 0.0,
		p_delta_temp_c: float = 0.0,
		p_max_flux_kj: float = 99999.0
	) -> void:
		id = p_id
		display_name = p_name
		short_label = p_short
		color = p_color
		rotatable = p_rotatable
		description = p_desc
		size = p_size
		has_inlet_outlet = p_has_io
		thermal_mode = p_thermal_mode
		target_temp_c = p_target_temp_c
		delta_temp_c = p_delta_temp_c
		max_flux_kj = p_max_flux_kj


const PART_ORDER: Array[String] = [
	"water_tank",
	"pump",
	"pipe",
	"boiler",
	"turbine",
	"condenser",
	"pressure_valve",
	"overclock_boiler",
	"metal_block",
	"insulator_block",
	"fire_pit",
	"layer_pump_fwd",
	"layer_pump_bwd",
]

static var PART_DEFS: Dictionary = {
	"water_tank": PartDef.new("water_tank", "Water Tank", "Tank", Color(0.2, 0.55, 0.95), false, "1x1. Holds 1 m³ (1,000,000 cm³) Water @ 25°C; releases 2 L/tick.", Vector2i(1, 1), false),
	"pump": PartDef.new("pump", "Suction Pump", "Pump", Color(0.15, 0.78, 0.72), false, "1x1 (Source). Sucks open-air fluid into a PipeRun (1.0 L/tile).", Vector2i(1, 1), false),
	"pipe": PartDef.new("pipe", "Pipe", "Pipe", Color(0.55, 0.62, 0.70), false, "Pipe layer. 1.0 L/tile cap. Drag or Tap A→B (1 stock per run).", Vector2i(1, 1), false),
	"boiler": PartDef.new("boiler", "Boiler", "Boiler", Color(0.95, 0.42, 0.18), false, "1x1 Exchanger. Heats fluid to 180°C (Boils Water).", Vector2i(1, 1), false, "FIXED_TARGET", 180.0, 0.0, 99999.0),
	"turbine": PartDef.new("turbine", "Turbine", "Turbine", Color(0.95, 0.82, 0.2), false, "1x1 Passive Turbine. Extracts 50°C from >=150°C Steam (+10 Power) in pipe or open air.", Vector2i(1, 1), false, "FIXED_DELTA", 0.0, -50.0, 99999.0),
	"condenser": PartDef.new("condenser", "Condenser", "Condense", Color(0.3, 0.85, 0.9), false, "1x1 Exchanger. Cools fluid to 45°C (Condenses Steam).", Vector2i(1, 1), false, "FIXED_TARGET", 45.0, 0.0, 99999.0),
	"pressure_valve": PartDef.new("pressure_valve", "Pressure Valve", "Valve", Color(0.68, 0.14, 0.18), false, "1x1 Block Gate. Holds molecules below until pressure > 100 kPa, then vents through (3x Power).", Vector2i(1, 1), false),
	"overclock_boiler": PartDef.new("overclock_boiler", "Overclock Boiler", "OC Boil", Color(0.95, 0.2, 0.75), false, "1x1 Exchanger. Heats fluid to 260°C (Boils Water).", Vector2i(1, 1), false, "FIXED_TARGET", 260.0, 0.0, 99999.0),
	"metal_block": PartDef.new("metal_block", "Metal Block", "Metal", Color(0.62, 0.68, 0.76), false, "1x1 Plate Tile. Receives 100% heat and conducts 50% cross-tile.", Vector2i(1, 1), false),
	"insulator_block": PartDef.new("insulator_block", "Insulator Block", "Insul", Color(0.28, 0.24, 0.36), false, "1x1 Solid Tile. Blocks all heat transfer and encloses water.", Vector2i(1, 1), false),
	"fire_pit": PartDef.new("fire_pit", "Fire Pit", "FirePit", Color(0.95, 0.34, 0.10), false, "1x1 Heater. Heats 1 tile directly above it (200°C).", Vector2i(1, 1), false, "FIXED_TARGET", 200.0, 0.0, 99999.0),
	"layer_pump_fwd": PartDef.new("layer_pump_fwd", "Layer Pump →", "LPump+", Color(0.25, 0.85, 0.55), false, "1x1. Sucks 1 L/tick (water, steam, or pipe) to next layer via intermediate step.", Vector2i(1, 1), false),
	"layer_pump_bwd": PartDef.new("layer_pump_bwd", "Layer Pump ←", "LPump-", Color(0.85, 0.55, 0.25), false, "1x1. Sucks 1 L/tick (water, steam, or pipe) to previous layer via intermediate step.", Vector2i(1, 1), false),
}

const UPGRADE_NAMES: Dictionary = {
	"copper_coils": "Copper Coils (+5 Steam Power)",
	"hydro_fins": "Hydro Fins (+4 Water Power)",
	"extended_cycle": "Extended Cycle (+3 Ticks)",
}

const DRAFT_POOL: Array[Dictionary] = [
	{"id": "plumbing_power", "title": "Plumbing & Power", "desc": "+2 Pipe, +1 Turbine", "parts": {"pipe": 2, "turbine": 1}},
	{"id": "turbine_kit", "title": "Turbine Kit", "desc": "+2 Turbine, +1 Pipe", "parts": {"turbine": 2, "pipe": 1}},
	{"id": "thermal_core", "title": "Thermal Core", "desc": "+1 Boiler, +1 Condenser, +1 Pipe", "parts": {"boiler": 1, "condenser": 1, "pipe": 1}},
	{"id": "extra_tank", "title": "Extra Tank", "desc": "+1 Water Tank, +1 Pipe", "parts": {"water_tank": 1, "pipe": 1}},
	{"id": "pump_kit", "title": "Pump Kit", "desc": "+1 Suction Pump, +2 Pipe", "parts": {"pump": 1, "pipe": 2}},
	{"id": "pressure_valve_kit", "title": "Pressure Valve", "desc": "+1 Pressure Valve, +1 Turbine", "parts": {"pressure_valve": 1, "turbine": 1}},
	{"id": "overclock_boiler_kit", "title": "Overclock Boiler", "desc": "+1 Overclock Boiler, +1 Condenser", "parts": {"overclock_boiler": 1, "condenser": 1}},
	{"id": "room_expansion", "title": "Room Expansion", "desc": "Unlock +1 outer ring early, +2 Pipe", "parts": {"pipe": 2}, "expand": true},
	{"id": "copper_coils", "title": "Copper Coils", "desc": "Passive: +5 Power when Steam hits a Turbine", "upgrade": "copper_coils"},
	{"id": "hydro_fins", "title": "Hydro Fins", "desc": "Passive: +4 Power when Water hits a Turbine", "upgrade": "hydro_fins"},
	{"id": "extended_cycle", "title": "Extended Cycle", "desc": "Passive: +3 Ticks per round", "upgrade": "extended_cycle"},
]

const STAGES: Array[Dictionary] = [
	{
		"id": 1,
		"title": "Sector 4 Soup Heater",
		"rounds": 3,
		"quotas": [30, 60, 100],
		"expand_rounds": [3],
	},
	{
		"id": 2,
		"title": "Hydroponics Steam Loop",
		"rounds": 4,
		"quotas": [40, 80, 130, 190],
		"expand_rounds": [3],
	},
	{
		"id": 3,
		"title": "Reactor Core Overhaul",
		"rounds": 5,
		"quotas": [50, 100, 160, 230, 320],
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
		"pool": ["condenser", "water_tank"],
	},
	{
		"guild": "breachers",
		"guild_name": "The Breachers",
		"color": Color(0.7, 0.35, 0.95),
		"pool": ["pressure_valve", "angled_pipe"],
	},
]

const SHOP_THEMES: Array[Dictionary] = [
	{"id": "default", "name": "Standard Ark", "cost": 0},
	{"id": "copper", "name": "Copper Foundry", "cost": 100},
	{"id": "cryo", "name": "Cryo Deck", "cost": 100},
	{"id": "neon", "name": "Neon Ark", "cost": 200},
]


static func is_pipe_part(part_id: String) -> bool:
	return part_id == "pipe"


static func is_block_part(part_id: String) -> bool:
	return part_id == "metal_block" or part_id == "insulator_block"


static func is_intermediate_part(part_id: String) -> bool:
	return part_id == "layer_pump_fwd" or part_id == "layer_pump_bwd"


static func is_passable_machine(part_id: String) -> bool:
	return part_id == "turbine" or part_id == "pump" or part_id == "boiler" or part_id == "overclock_boiler" or part_id == "condenser" or part_id == "layer_pump_fwd" or part_id == "layer_pump_bwd"


static func is_solid_machine(part_id: String) -> bool:
	return PART_DEFS.has(part_id) and not is_pipe_part(part_id) and not is_passable_machine(part_id)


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


static func evaluate_efficiency_tier(final_power: int, quota: int) -> Dictionary:
	var pct := int(round((float(final_power) / float(maxi(1, quota))) * 100.0))
	if pct >= 350:
		return {"tier": "MASTER ENGINEER", "pct": pct, "credits": 60, "bonus_rerolls": 1}
	elif pct >= 200:
		return {"tier": "OVERDRIVE", "pct": pct, "credits": 25, "bonus_rerolls": 0}
	return {"tier": "PASS", "pct": pct, "credits": 0, "bonus_rerolls": 0}


static func get_test_loop_json() -> String:
	return JSON.stringify({
		"grid_size": [10, 10],
		"unlocked_rect": [2, 2, 6, 6],
		"machines": [
			{"id": "water_tank", "x": 2, "y": 5, "rot": 0},
			{"id": "boiler", "x": 4, "y": 5, "rot": 0},
			{"id": "turbine", "x": 4, "y": 3, "rot": 0},
			{"id": "condenser", "x": 4, "y": 2, "rot": 0},
		],
		"pipe_runs": [
			{"id": 1, "cells": [[2, 5], [3, 5], [4, 5]]},
		],
	})
