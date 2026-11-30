class_name LayerState
extends RefCounted

## Pure data container for a single simulation layer's board, fluid packets,
## thermal state, and routing caches.

var board: BoardState = BoardState.new()
var packets: Array[BoardState.WaterPacket] = []
var common_water: Dictionary = {} # Vector2i -> Dictionary {volume, temp_c}
var tile_temps: Dictionary = {} # Vector2i -> float
var tank_reserves: Dictionary = {} # Vector2i -> float cm³
var intermediate_pumps: Dictionary = {} # Vector2i -> PartInstance
var boiler_queues: Dictionary = {} # Vector2i -> Array[Dictionary]
var condenser_buffers: Dictionary = {} # Vector2i -> int
var flow_map: Dictionary = {} # Vector2i -> Vector2i
var t_split_dirs: Dictionary = {} # Vector2i -> Array[Vector2i]
