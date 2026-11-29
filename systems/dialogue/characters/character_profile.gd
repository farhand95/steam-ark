class_name CharacterProfile
extends Resource

## Character dialogue profile: portraits, voice blip, and default screen slot.
## Create one .tres per character and register it in CharacterDatabase.PROFILES.

@export var voice_blip: AudioStream
@export var blip_pitch_base: float = 1.0
@export var blip_pitch_variance: float = 0.1

## Dictionary of emotion_key (String) -> Texture2D (e.g. "neutral", "happy", "shocked").
@export var portraits: Dictionary = {}

## Alternative IDs that map to this character in dialogue scripts.
@export var aliases: PackedStringArray = []

## Default slot in DialogueUI: far_left, mid_left, mid_right, far_right.
@export var default_slot: String = "far_left"
