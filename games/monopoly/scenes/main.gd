extends Node2D

const INTRO_DIALOGUE_PATH := "res://games/monopoly/dialogue/intro.dialogue"

@onready var game_manager: MonopolyGameManager = $GameManager
@onready var board_manager: BoardManager = $BoardManager
@onready var dialogue_runner: DialogueRunner = $DialogueRunner
@onready var vignette: VignetteFilter = $UILayer/Vignette
@onready var cash_label: Label = $UILayer/HUD/TopBar/CashLabel
@onready var turn_label: Label = $UILayer/HUD/TopBar/TurnLabel
@onready var status_label: Label = $UILayer/HUD/StatusLabel

var _vignette_demo_on: bool = false


func _ready() -> void:
	game_manager.cash_changed.connect(_on_cash_changed)
	game_manager.turn_changed.connect(_on_turn_changed)
	game_manager.dice_rolled.connect(_on_dice_rolled)
	dialogue_runner.dialogue_started.connect(func(): game_manager.set_state(MonopolyGameManager.TurnState.DIALOGUE))
	dialogue_runner.dialogue_finished.connect(func(): game_manager.set_state(MonopolyGameManager.TurnState.IDLE))

	_on_cash_changed(game_manager.cash)
	_on_turn_changed(game_manager.turn_number)


func _on_cash_changed(new_cash: int) -> void:
	cash_label.text = "Cash: $%d" % new_cash
	if not _vignette_demo_on:
		vignette.set_intensity(game_manager.get_vignette_tension())


func _on_turn_changed(turn_number: int) -> void:
	turn_label.text = "Turn: %d" % turn_number


func _on_dice_rolled(die_a: int, die_b: int, total: int) -> void:
	var new_tile := board_manager.advance_by(total)
	status_label.text = "Rolled %d + %d = %d -> Tile #%d" % [die_a, die_b, total, new_tile]
	game_manager.next_turn()


func _on_roll_button_pressed() -> void:
	if game_manager.state != MonopolyGameManager.TurnState.IDLE:
		return
	game_manager.roll_dice()


func _on_dialogue_button_pressed() -> void:
	if dialogue_runner.is_active:
		return
	dialogue_runner.play_path(INTRO_DIALOGUE_PATH, "start")


func _on_vignette_button_pressed() -> void:
	_vignette_demo_on = not _vignette_demo_on
	vignette.set_intensity(0.85 if _vignette_demo_on else game_manager.get_vignette_tension())
