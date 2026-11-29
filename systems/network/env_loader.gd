class_name EnvLoader
extends RefCounted

## Lightweight .env parser for local development.
## Reads res://.env if present, falling back to OS environment variables.


static func load_env(path: String = "res://.env") -> Dictionary:
	var result: Dictionary = {}
	if not FileAccess.file_exists(path):
		return result

	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return result

	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var eq_idx := line.find("=")
		if eq_idx <= 0:
			continue
		var key := line.substr(0, eq_idx).strip_edges()
		var val := line.substr(eq_idx + 1).strip_edges()
		if (val.begins_with("\"") and val.ends_with("\"")) or (val.begins_with("'") and val.ends_with("'")):
			if val.length() >= 2:
				val = val.substr(1, val.length() - 2)
		result[key] = val

	return result


static func get_var(key: String, default_value: String = "", path: String = "res://.env") -> String:
	var env := load_env(path)
	if env.has(key) and not str(env[key]).is_empty():
		return str(env[key])
	if OS.has_environment(key):
		return OS.get_environment(key)
	return default_value
