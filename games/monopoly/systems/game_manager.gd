class_name MonopolyGameManager
extends Node

enum TurnState {
	IDLE,
	ROLLING,
	MOVING,
	TILE_ACTION,
	DIALOGUE,
	GAME_OVER,
}

signal state_changed(new_state: TurnState)
signal turn_changed(turn_number: int)
signal cash_changed(new_cash: int)
signal dice_rolled(die_a: int, die_b: int, total: int)

@export var starting_cash: int = 1500
@export var low_cash_vignette_threshold: int = 300

var state: TurnState = TurnState.IDLE
var turn_number: int = 1
var cash: int = 1500


func _ready() -> void:
	cash = starting_cash
	cash_changed.emit(cash)
	turn_changed.emit(turn_number)


func set_state(new_state: TurnState) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


func roll_dice() -> int:
	set_state(TurnState.ROLLING)
	var die_a := randi_range(1, 6)
	var die_b := randi_range(1, 6)
	var total := die_a + die_b
	dice_rolled.emit(die_a, die_b, total)
	return total


func add_cash(amount: int) -> void:
	cash = maxi(0, cash + amount)
	cash_changed.emit(cash)
	if cash == 0:
		set_state(TurnState.GAME_OVER)


func next_turn() -> void:
	turn_number += 1
	turn_changed.emit(turn_number)
	set_state(TurnState.IDLE)


func get_vignette_tension() -> float:
	if cash >= low_cash_vignette_threshold:
		return 0.0
	return clampf(float(low_cash_vignette_threshold - cash) / float(low_cash_vignette_threshold), 0.0, 1.0)
