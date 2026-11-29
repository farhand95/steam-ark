class_name DialogueRunner
extends Node

signal dialogue_started
signal dialogue_finished

const DIALOGUE_UI_SCENE := preload("res://ui/dialogue_ui/dialogue_ui.tscn")

var is_active: bool = false


func play(dialogue_resource: DialogueResource, title: String = "start", extra_game_states: Array = []) -> DialogueUI:
	if not is_instance_valid(dialogue_resource):
		push_warning("DialogueRunner.play(): invalid dialogue_resource.")
		return null

	var ui: DialogueUI = DIALOGUE_UI_SCENE.instantiate()
	is_active = true
	dialogue_started.emit()

	ui.tree_exited.connect(func():
		is_active = false
		dialogue_finished.emit()
	)
	get_tree().root.add_child(ui)
	ui.start(dialogue_resource, title, extra_game_states)
	return ui


func play_path(dialogue_path: String, title: String = "start", extra_game_states: Array = []) -> DialogueUI:
	var res := load(dialogue_path) as DialogueResource
	return play(res, title, extra_game_states)
