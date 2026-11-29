class_name CharacterDatabase
extends RefCounted

## Single source of truth for dialogue character profiles.
## Add a CharacterProfile .tres in res://systems/dialogue/characters/profiles/
## and register it in PROFILES below.

const PROFILES: Dictionary = {
	# "banker": preload("res://systems/dialogue/characters/profiles/banker.tres"),
}

static var _alias_cache: Dictionary = {}
static var _cache_built: bool = false


static func _ensure_cache() -> void:
	if _cache_built:
		return
	_cache_built = true
	for char_id in PROFILES.keys():
		var profile: CharacterProfile = PROFILES[char_id]
		if not profile:
			continue
		for alias in profile.aliases:
			_alias_cache[alias.to_lower()] = char_id


static func resolve_id(raw_name: String) -> String:
	_ensure_cache()
	var clean: String = raw_name.strip_edges().to_lower()
	if PROFILES.has(clean):
		return clean
	return _alias_cache.get(clean, clean)


static func get_profile(raw_name: String) -> CharacterProfile:
	var char_id: String = resolve_id(raw_name)
	if PROFILES.has(char_id):
		return PROFILES[char_id]
	return null


static func has_character(raw_name: String) -> bool:
	return get_profile(raw_name) != null


static func get_all_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in PROFILES.keys():
		ids.append(str(key))
	return ids


static func get_portrait(raw_name: String, emotion: String = "neutral") -> Texture2D:
	var profile: CharacterProfile = get_profile(raw_name)
	if not profile:
		return null
	var emo: String = emotion.strip_edges().to_lower()
	if profile.portraits.has(emo):
		return profile.portraits[emo]
	return profile.portraits.get("neutral", null)


static func get_default_slot(raw_name: String) -> String:
	var profile: CharacterProfile = get_profile(raw_name)
	if profile:
		return profile.default_slot
	return ""
