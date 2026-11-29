class_name BoardManager
extends Node

signal player_moved(from_index: int, to_index: int, passed_go: bool)

@export var tiles: Array[MonopolyTileData] = []
@export var board_size: int = 40

var current_tile_index: int = 0


func advance_by(steps: int) -> int:
	var from_index := current_tile_index
	var total_tiles := tiles.size() if tiles.size() > 0 else board_size
	var raw_target := current_tile_index + steps
	var passed_go := raw_target >= total_tiles
	current_tile_index = posmod(raw_target, total_tiles)
	player_moved.emit(from_index, current_tile_index, passed_go)
	return current_tile_index


func get_current_tile() -> MonopolyTileData:
	if current_tile_index >= 0 and current_tile_index < tiles.size():
		return tiles[current_tile_index]
	return null
