class_name SupabaseServerReporter
extends Node

const DEFAULT_TIMEOUT_SEC := 10.0

var _enabled: bool = false
var _supabase_url: String = ""
var _service_role_key: String = ""


func _ready() -> void:
	if not _is_dedicated_server():
		_enabled = false
		return
	_supabase_url = OS.get_environment("SUPABASE_URL").strip_edges().rstrip("/")
	_service_role_key = OS.get_environment("SUPABASE_SERVICE_ROLE_KEY").strip_edges()
	_enabled = not _supabase_url.is_empty() and not _service_role_key.is_empty()
	if not _enabled:
		print("[SupabaseServerReporter] Disabled: SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY not set in server environment.")
	else:
		print("[SupabaseServerReporter] Initialized for dedicated server persistence.")


func is_reporter_enabled() -> bool:
	return _enabled and _is_dedicated_server()


func _is_dedicated_server() -> bool:
	var gsm := get_node_or_null("/root/GameStateManager")
	if gsm == null:
		return false
	return bool(gsm.get("is_dedicated_server"))


func record_match_session(room_id: String, map_id: String, server_name: String, max_players: int, status: String = "active") -> bool:
	if not is_reporter_enabled():
		return false
	var payload := {
		"room_code": room_id,
		"map_id": map_id,
		"server_name": server_name,
		"max_players": max_players,
		"status": status,
	}
	return _post_rest("match_sessions", payload)


func record_match_participant(match_id: String, player_id: String, kills: int, deaths: int, score: int) -> bool:
	if not is_reporter_enabled():
		return false
	var payload := {
		"match_id": match_id,
		"player_id": player_id,
		"kills": kills,
		"deaths": deaths,
		"score": score,
	}
	return _post_rest("match_participants", payload)


func _post_rest(table_name: String, payload: Dictionary) -> bool:
	if not is_reporter_enabled():
		return false
	var http := HTTPRequest.new()
	http.timeout = DEFAULT_TIMEOUT_SEC
	add_child(http)
	var url := "%s/rest/v1/%s" % [_supabase_url, table_name]
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Content-Profile: vector_strike",
		"Prefer: return=minimal",
		"apikey: " + _service_role_key,
		"Authorization: Bearer " + _service_role_key,
	])
	http.request_completed.connect(func(_result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		if response_code < 200 or response_code >= 300:
			push_warning("[SupabaseServerReporter] REST POST %s returned HTTP %d" % [table_name, response_code])
		http.queue_free()
	, CONNECT_ONE_SHOT)
	var err := http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		push_warning("[SupabaseServerReporter] HTTPRequest failed to start for %s (err=%d)" % [table_name, err])
		http.queue_free()
		return false
	return true
