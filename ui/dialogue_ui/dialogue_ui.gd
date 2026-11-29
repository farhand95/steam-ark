class_name DialogueUI
extends CanvasLayer

signal dialogue_started
signal dialogue_ended

## The dialogue resource
@export var dialogue_resource: DialogueResource

## Start from a given cue when using balloon as a [Node] in a scene.
@export var start_from_cue: String = ""

## If running as a [Node] in a scene then auto start the dialogue.
@export var auto_start: bool = false

## If all other input is blocked as long as dialogue is shown.
@export var will_block_other_input: bool = true

## The action to use for advancing the dialogue
@export var next_action: StringName = &"ui_accept"

## The action to use to skip typing the dialogue
@export var skip_action: StringName = &""

## Auto-advance dialogue after typing finishes and a reading delay.
@export var auto_mode: bool = false
@export var auto_advance_base_delay: float = 1.0
@export var auto_advance_delay_per_character: float = 0.03

## Dimmed tint for passive/listening characters
@export var inactive_modulate: Color = Color(0.55, 0.55, 0.62, 0.85)
@export var tween_duration: float = 0.22
@export var bounce_offset_y: float = 14.0

## Fallback pitch when character has no profile in CharacterDatabase
@export var fallback_blip_pitch: float = 1.0
@export var fallback_blip_variance: float = 0.1

const ALL_SLOTS: Array[String] = ["far_left", "far_right", "mid_left", "mid_right"]

const EMOTE_MAP: Dictionary = {
	"worried": "💧",
	"confident": "✨",
	"shocked": "❗",
	"question": "❓",
	"exclamation": "❗",
	"concern": "💧",
	"happy": "✨",
	"surprise": "❗",
	"smile": "✨",
	"joy": "😂",
	"heart": "❤️",
	"love": "😍",
	"thumbs_up": "👍",
	"fire": "🔥",
	"sparkles": "✨",
	"angry": "😡",
	"cool": "😎",
	"thinking": "🤔",
	"clap": "👏",
	"pray": "🙏",
	"party": "🥳",
	"star": "⭐",
	"check": "✔️",
	"cross": "❌",
	"smug": "😏",
	"sleepy": "💤",
	"surprised": "😲",
	"wink": "😉",
	"neutral": "",
	"confused": "😕",
	"sweat": "😅",
	"hug": "🤗",
	"ok": "👌",
	"muscle": "💪",
	"money": "💰",
	"globe": "🌍",
	"sun": "☀️",
	"moon": "🌙",
	"flower": "🌸",
	"music": "🎵",
	"game": "🎮",
	"book": "📚",
	"computer": "💻",
	"phone": "📱",
	"sad": "☹️",
	"cry": "😢",
	"loud_cry": "😭",
	"disappointed": "🙁",
	"pensive": "😔",
	"pain": "💥 ",
	"musical1": "🎶",
}

var temporary_game_states: Array = []
var is_waiting_for_input: bool = false
var will_hide_balloon: bool = false
var _current_speaker_id: String = ""
var _auto_advance_token: int = 0
var _is_dialogue_active: bool = false

var dialogue_line: DialogueLine:
	set(value):
		if value:
			dialogue_line = value
			apply_dialogue_line()
		else:
			if _is_dialogue_active:
				_is_dialogue_active = false
				dialogue_ended.emit()
			if invisible_screen:
				invisible_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
				invisible_screen.hide()
			if owner == null:
				queue_free()
			else:
				hide()
	get:
		return dialogue_line

var mutation_cooldown: Timer = Timer.new()

@onready var invisible_screen: Control = get_node_or_null("Root/InvisibleScreen")
@onready var balloon: Control = get_node_or_null("Root/Balloon")
@onready var character_slots_container: Control = get_node_or_null("Root/CharacterSlots")
@onready var character_label: RichTextLabel = get_node_or_null("Root/Balloon/MarginContainer/VBoxContainer/CharacterLabel")
@onready var dialogue_label: DialogueLabel = get_node_or_null("Root/Balloon/MarginContainer/VBoxContainer/DialogueLabel")
@onready var responses_menu: DialogueResponsesMenu = get_node_or_null("Root/Balloon/MarginContainer/VBoxContainer/ResponsesMenu")
@onready var progress: Polygon2D = get_node_or_null("Root/Balloon/Progress")
@onready var talk_sound: AudioStreamPlayer = get_node_or_null("TalkSound")

var slot_nodes: Dictionary = {}
var active_characters: Dictionary = {}
var slot_base_positions: Dictionary = {}


func _exit_tree() -> void:
	if _is_dialogue_active:
		_is_dialogue_active = false
		dialogue_ended.emit()


func _ready() -> void:
	layer = 100
	if invisible_screen:
		invisible_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	if balloon:
		balloon.hide()
	Engine.get_singleton("DialogueManager").mutated.connect(_on_mutated)

	if responses_menu and responses_menu.next_action.is_empty():
		responses_menu.next_action = next_action

	mutation_cooldown.timeout.connect(_on_mutation_cooldown_timeout)
	add_child(mutation_cooldown)

	if dialogue_label:
		dialogue_label.spoke.connect(_on_dialogue_label_spoke)

	_setup_slots()

	if auto_start:
		start()


func _setup_slots() -> void:
	slot_nodes.clear()
	slot_base_positions.clear()

	var slot_map := {
		"far_left": ["Root/CharacterSlots/FarLeftSlot"],
		"mid_left": ["Root/CharacterSlots/MidLeftSlot"],
		"mid_right": ["Root/CharacterSlots/MidRightSlot"],
		"far_right": ["Root/CharacterSlots/FarRightSlot"],
	}

	for slot_name in slot_map.keys():
		for path in slot_map[slot_name]:
			var node: Control = get_node_or_null(path)
			if node:
				slot_nodes[slot_name] = node
				node.hide()
				slot_base_positions[slot_name] = node.position
				break


func _process(_delta: float) -> void:
	if is_instance_valid(dialogue_line) and is_instance_valid(progress) and is_instance_valid(dialogue_label):
		progress.visible = not dialogue_label.is_typing and dialogue_line.responses.size() == 0 and not dialogue_line.has_tag("voice")


func _unhandled_input(event: InputEvent) -> void:
	if _is_advance_event(event):
		if _handle_advance_or_skip(event):
			return

	if event.is_action_pressed(&"ui_cancel") or (event is InputEventKey and event.is_pressed() and event.keycode == KEY_ESCAPE):
		return

	if will_block_other_input:
		get_viewport().set_input_as_handled()


func start(with_dialogue_resource: DialogueResource = null, cue: String = "", extra_game_states: Array = []) -> void:
	if is_instance_valid(with_dialogue_resource):
		dialogue_resource = with_dialogue_resource
	if not is_instance_valid(dialogue_resource):
		push_warning("DialogueUI.start(): dialogue_resource is null or invalid.")
		return

	if not _is_dialogue_active:
		_is_dialogue_active = true
		dialogue_started.emit()

	temporary_game_states = [self] + extra_game_states
	is_waiting_for_input = false
	if not cue.is_empty():
		start_from_cue = cue

	dialogue_line = await dialogue_resource.get_next_dialogue_line(start_from_cue, temporary_game_states)
	show()


func _canonical_char_id(raw_id: String) -> String:
	return CharacterDatabase.resolve_id(raw_id)


func _get_best_slot_for(char_id: String) -> String:
	if active_characters.has(char_id):
		return active_characters[char_id]["slot"]

	var preferred: String = CharacterDatabase.get_default_slot(char_id)
	if not preferred.is_empty():
		var is_occupied := false
		for existing_char in active_characters.keys():
			if active_characters[existing_char]["slot"] == preferred:
				is_occupied = true
				break
		if not is_occupied and slot_nodes.has(preferred):
			return preferred

	for slot_candidate in ALL_SLOTS:
		if not slot_nodes.has(slot_candidate):
			continue
		var taken := false
		for existing_char in active_characters.keys():
			if active_characters[existing_char]["slot"] == slot_candidate:
				taken = true
				break
		if not taken:
			return slot_candidate

	var keys := slot_nodes.keys()
	return keys[0] if keys.size() > 0 else "far_left"


func show_char(raw_char: String, slot_name: String = "", emotion: String = "neutral") -> void:
	var char_id := _canonical_char_id(raw_char)
	if not CharacterDatabase.has_character(char_id):
		return

	if slot_name.is_empty() or not slot_nodes.has(slot_name):
		slot_name = _get_best_slot_for(char_id)

	if not slot_nodes.has(slot_name):
		return

	var slot_node: Control = slot_nodes[slot_name]
	var tex_rect: TextureRect = slot_node.get_node_or_null("Texture")
	var tex: Texture2D = CharacterDatabase.get_portrait(char_id, emotion)
	if tex and tex_rect:
		tex_rect.texture = tex

	slot_node.show()
	active_characters[char_id] = {
		"slot": slot_name,
		"emotion": emotion
	}


func hide_char(raw_char: String) -> void:
	var char_id := _canonical_char_id(raw_char)
	if not active_characters.has(char_id):
		return

	var slot_name: String = active_characters[char_id]["slot"]
	if slot_nodes.has(slot_name):
		var slot_node: Control = slot_nodes[slot_name]
		var tw := create_tween()
		tw.tween_property(slot_node, "modulate:a", 0.0, tween_duration)
		tw.tween_callback(func():
			if is_instance_valid(slot_node):
				slot_node.hide()
				slot_node.modulate.a = 1.0
		)

	active_characters.erase(char_id)


func set_emotion(raw_char: String, emotion: String) -> void:
	var char_id := _canonical_char_id(raw_char)
	if not CharacterDatabase.has_character(char_id):
		return

	var emotion_key := emotion.strip_edges().to_lower()
	if not active_characters.has(char_id):
		show_char(char_id, "", emotion_key)
		return

	active_characters[char_id]["emotion"] = emotion_key
	var slot_name: String = active_characters[char_id]["slot"]
	if not slot_nodes.has(slot_name):
		return

	var slot_node: Control = slot_nodes[slot_name]
	var tex_rect: TextureRect = slot_node.get_node_or_null("Texture")
	var tex: Texture2D = CharacterDatabase.get_portrait(char_id, emotion_key)
	if tex and tex_rect:
		tex_rect.texture = tex

	if EMOTE_MAP.has(emotion_key) and not EMOTE_MAP[emotion_key].is_empty():
		emote(char_id, emotion_key)


func react_all(emotion: String) -> void:
	for char_id in active_characters.keys():
		set_emotion(char_id, emotion)


func emote(raw_char: String, emote_key: String) -> void:
	var char_id := _canonical_char_id(raw_char)
	if not active_characters.has(char_id):
		return

	var slot_name: String = active_characters[char_id]["slot"]
	if not slot_nodes.has(slot_name):
		return

	var slot_node: Control = slot_nodes[slot_name]
	var emote_lbl: Label = slot_node.get_node_or_null("Emote")
	if not emote_lbl:
		return

	var symbol: String = EMOTE_MAP.get(emote_key.strip_edges().to_lower(), emote_key)
	if symbol.is_empty():
		emote_lbl.hide()
		return

	emote_lbl.text = symbol
	emote_lbl.show()
	emote_lbl.modulate.a = 1.0
	emote_lbl.scale = Vector2(0.5, 0.5)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(emote_lbl, "scale", Vector2(1.2, 1.2), 0.15).set_trans(Tween.TRANS_BACK)
	tw.chain().tween_property(emote_lbl, "scale", Vector2(1.0, 1.0), 0.1)
	tw.chain().tween_property(emote_lbl, "modulate:a", 0.0, 0.6).set_delay(1.2)
	tw.chain().tween_callback(emote_lbl.hide)


func _highlight_speaker(speaker_char_id: String) -> void:
	for char_id in active_characters.keys():
		var slot_name: String = active_characters[char_id]["slot"]
		if not slot_nodes.has(slot_name):
			continue
		var slot_node: Control = slot_nodes[slot_name]

		var tw := create_tween().set_parallel(true)
		if char_id == speaker_char_id:
			slot_node.move_to_front()
			tw.tween_property(slot_node, "modulate", Color.WHITE, tween_duration)

			var base_pos: Vector2 = slot_base_positions.get(slot_name, slot_node.position)
			slot_node.position.y = base_pos.y - bounce_offset_y
			tw.tween_property(slot_node, "position:y", base_pos.y, tween_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			tw.tween_property(slot_node, "modulate", inactive_modulate, tween_duration)
			var base_pos: Vector2 = slot_base_positions.get(slot_name, slot_node.position)
			tw.tween_property(slot_node, "position:y", base_pos.y, tween_duration)


func apply_dialogue_line() -> void:
	mutation_cooldown.stop()

	if is_instance_valid(progress):
		progress.hide()
	is_waiting_for_input = false
	if balloon:
		balloon.focus_mode = Control.FOCUS_ALL
		balloon.grab_focus()

	var raw_char := dialogue_line.character
	var speaker_id := ""
	var emotion := "neutral"
	var display_name := raw_char

	if "(" in raw_char and ")" in raw_char:
		var s := raw_char.find("(")
		var e := raw_char.find(")")
		emotion = raw_char.substr(s + 1, e - s - 1).strip_edges().to_lower()
		speaker_id = _canonical_char_id(raw_char.substr(0, s))
		display_name = raw_char.substr(0, s).strip_edges()
	else:
		speaker_id = _canonical_char_id(raw_char)

	if dialogue_line.has_tag("emotion"):
		emotion = dialogue_line.get_tag_value("emotion").to_lower()

	_current_speaker_id = speaker_id

	if character_label:
		character_label.visible = not display_name.is_empty()
		character_label.text = tr(display_name, "dialogue")

	if not speaker_id.is_empty() and CharacterDatabase.has_character(speaker_id):
		if not active_characters.has(speaker_id):
			show_char(speaker_id, "", emotion)
		else:
			set_emotion(speaker_id, emotion)

	for tag in dialogue_line.tags:
		if ":" in tag:
			var parts := tag.split(":")
			if parts.size() == 2:
				var target := _canonical_char_id(parts[0])
				var val := parts[1].strip_edges().to_lower()
				if target == "react_all":
					react_all(val)
				elif target == "hide":
					hide_char(val)
				elif target == "emote":
					emote(speaker_id, val)
				elif CharacterDatabase.has_character(target):
					set_emotion(target, val)
			elif parts.size() == 3 and parts[0] == "emote":
				var target := _canonical_char_id(parts[1])
				var val := parts[2].strip_edges().to_lower()
				emote(target, val)

	_highlight_speaker(speaker_id)
	_setup_speaker_blip(speaker_id)

	if dialogue_label:
		dialogue_label.hide()
		dialogue_label.dialogue_line = dialogue_line

	if responses_menu:
		responses_menu.hide()
		responses_menu.responses = dialogue_line.responses

	if balloon:
		balloon.show()
	will_hide_balloon = false

	if dialogue_label:
		dialogue_label.show()
		if not dialogue_line.text.is_empty():
			dialogue_label.type_out()
			await dialogue_label.finished_typing

	if dialogue_line.responses.size() > 0:
		if balloon:
			balloon.focus_mode = Control.FOCUS_NONE
		if responses_menu:
			responses_menu.show()
	elif dialogue_line.time != "" or auto_mode:
		var wait_time: float = auto_advance_base_delay + (dialogue_line.text.length() * auto_advance_delay_per_character) if (dialogue_line.time == "auto" or (dialogue_line.time == "" and auto_mode)) else dialogue_line.time.to_float()
		is_waiting_for_input = true
		if balloon:
			balloon.focus_mode = Control.FOCUS_ALL
			balloon.grab_focus()
		_auto_advance_token += 1
		var token := _auto_advance_token
		await get_tree().create_timer(wait_time).timeout
		if _auto_advance_token == token and is_waiting_for_input:
			is_waiting_for_input = false
			next(dialogue_line.next_id)
	else:
		is_waiting_for_input = true
		if balloon:
			balloon.focus_mode = Control.FOCUS_ALL
			balloon.grab_focus()


func _setup_speaker_blip(speaker_id: String) -> void:
	if not talk_sound:
		return
	var profile: CharacterProfile = CharacterDatabase.get_profile(speaker_id)
	if profile and profile.voice_blip:
		talk_sound.stream = profile.voice_blip


func next(next_id: String) -> void:
	_auto_advance_token += 1
	is_waiting_for_input = false
	dialogue_line = await dialogue_resource.get_next_dialogue_line(next_id, temporary_game_states)


func _on_mutation_cooldown_timeout() -> void:
	if will_hide_balloon:
		will_hide_balloon = false
		if balloon:
			balloon.hide()


func _on_mutated(mutation: Dictionary) -> void:
	if not mutation.is_inline:
		is_waiting_for_input = false
		will_hide_balloon = true
		mutation_cooldown.start(0.1)


func _is_advance_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch and event.pressed:
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		return true
	if next_action != &"" and event.is_action_pressed(next_action):
		return true
	if skip_action != &"" and event.is_action_pressed(skip_action):
		return true
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			return true
	return false


func _handle_advance_or_skip(event: InputEvent) -> bool:
	if not _is_advance_event(event):
		return false

	if dialogue_label and dialogue_label.is_typing:
		get_viewport().set_input_as_handled()
		dialogue_label.skip_typing()
		return true

	if is_instance_valid(dialogue_line) and dialogue_line.responses.size() > 0:
		return false

	if is_waiting_for_input and is_instance_valid(dialogue_line):
		get_viewport().set_input_as_handled()
		next(dialogue_line.next_id)
		return true

	return false


func _on_balloon_gui_input(event: InputEvent) -> void:
	_handle_advance_or_skip(event)


func _on_responses_menu_response_selected(response: DialogueResponse) -> void:
	next(response.next_id)


func _on_dialogue_label_spoke(letter: String, _letter_index: int, _speed: float) -> void:
	if not is_instance_valid(dialogue_line) or dialogue_line.has_tag("voice") or letter.strip_edges().is_empty():
		return

	if talk_sound and not talk_sound.playing:
		var pitch_base := fallback_blip_pitch
		var pitch_var := fallback_blip_variance
		var profile: CharacterProfile = CharacterDatabase.get_profile(_current_speaker_id)
		if profile:
			pitch_base = profile.blip_pitch_base
			pitch_var = profile.blip_pitch_variance
		talk_sound.pitch_scale = pitch_base + randf_range(-pitch_var, pitch_var)
		talk_sound.play()
