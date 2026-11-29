class_name TursoClient
extends Node

## Minimal Turso (libSQL) HTTP v2 pipeline client for Godot.
## Configure TURSO_DATABASE_URL and TURSO_AUTH_TOKEN in res://.env.

signal query_completed(ok: bool, data: Dictionary, error: String)

var database_url: String = ""
var auth_token: String = ""
var _http: HTTPRequest


func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	reload_config()


func reload_config() -> void:
	var env := EnvLoader.load_env()
	database_url = str(env.get("TURSO_DATABASE_URL", OS.get_environment("TURSO_DATABASE_URL"))).strip_edges()
	auth_token = str(env.get("TURSO_AUTH_TOKEN", OS.get_environment("TURSO_AUTH_TOKEN"))).strip_edges()


func is_configured() -> bool:
	return not database_url.is_empty() and not auth_token.is_empty()


func execute(sql: String, args: Array = []) -> Error:
	if not is_configured():
		var msg := "TursoClient is not configured. Set TURSO_DATABASE_URL and TURSO_AUTH_TOKEN in .env."
		push_warning(msg)
		query_completed.emit(false, {}, msg)
		return ERR_UNCONFIGURED

	var endpoint := _get_pipeline_url()
	var headers := PackedStringArray([
		"Authorization: Bearer %s" % auth_token,
		"Content-Type: application/json",
	])

	var formatted_args: Array = []
	for arg in args:
		formatted_args.append(_encode_arg(arg))

	var body := JSON.stringify({
		"requests": [
			{
				"type": "execute",
				"stmt": {
					"sql": sql,
					"args": formatted_args,
				},
			},
			{"type": "close"},
		]
	})

	return _http.request(endpoint, headers, HTTPClient.METHOD_POST, body)


func _get_pipeline_url() -> String:
	var base := database_url
	if base.begins_with("libsql://"):
		base = "https://" + base.substr("libsql://".length())
	elif base.begins_with("ws://"):
		base = "http://" + base.substr("ws://".length())
	elif base.begins_with("wss://"):
		base = "https://" + base.substr("wss://".length())
	return base.trim_suffix("/") + "/v2/pipeline"


func _encode_arg(value: Variant) -> Dictionary:
	if value == null:
		return {"type": "null"}
	if value is int:
		return {"type": "integer", "value": str(value)}
	if value is float:
		return {"type": "float", "value": value}
	return {"type": "text", "value": str(value)}


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		query_completed.emit(false, {}, "HTTP request failed with result code %d" % result)
		return

	var text := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if response_code < 200 or response_code >= 300:
		query_completed.emit(false, parsed if parsed is Dictionary else {}, "HTTP %d: %s" % [response_code, text])
		return

	if parsed is Dictionary:
		query_completed.emit(true, parsed, "")
	else:
		query_completed.emit(false, {}, "Invalid JSON response from Turso.")
