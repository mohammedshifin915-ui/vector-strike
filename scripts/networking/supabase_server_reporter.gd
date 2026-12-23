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
		print("[SupabaseServerReporter] Initialized for dedicated server persistence & room registration.")


func is_reporter_enabled() -> bool:
	return _enabled and _is_dedicated_server()


func _is_dedicated_server() -> bool:
	var gsm := get_node_or_null("/root/GameStateManager")
	if gsm == null:
		return false
	return bool(gsm.get("is_dedicated_server"))


func register_lobby(
	room_id: String,
	server_name: String,
	server_endpoint: String,
	udp_port: int,
	max_players: int,
	current_players: int = 0,
	status: String = "waiting",
	game_mode: String = "deathmatch",
	region: String = "global",
	is_private: bool = false
) -> bool:
	if not is_reporter_enabled() or room_id.strip_edges().is_empty():
		return false
	var resolved_status := _compute_effective_status(status, current_players, max_players)
	var payload := {
		"join_code": room_id.strip_edges(),
		"server_name": server_name.strip_edges(),
		"server_endpoint": server_endpoint.strip_edges(),
		"udp_port": clampi(udp_port, 1, 65535),
		"max_players": clampi(max_players, 2, 16),
		"current_players": maxi(0, current_players),
		"status": resolved_status,
		"game_mode": game_mode,
		"region": region,
		"is_private": is_private,
		"last_heartbeat_at": Time.get_datetime_string_from_system(true) + "Z",
	}
	return _send_rest("match_lobbies?on_conflict=join_code", HTTPClient.METHOD_POST, payload, "resolution=merge-duplicates,return=minimal")


func update_lobby_state(room_id: String, current_players: int, max_players: int, status: String) -> bool:
	if not is_reporter_enabled() or room_id.strip_edges().is_empty():
		return false
	var resolved_status := _compute_effective_status(status, current_players, max_players)
	var payload := {
		"current_players": maxi(0, current_players),
		"max_players": clampi(max_players, 2, 16),
		"status": resolved_status,
		"last_heartbeat_at": Time.get_datetime_string_from_system(true) + "Z",
	}
	var query := "match_lobbies?join_code=eq.%s" % room_id.strip_edges().uri_encode()
	return _send_rest(query, HTTPClient.METHOD_PATCH, payload)


func send_lobby_heartbeat(room_id: String, current_players: int, max_players: int, status: String) -> bool:
	return update_lobby_state(room_id, current_players, max_players, status)


func close_lobby(room_id: String) -> bool:
	if not is_reporter_enabled() or room_id.strip_edges().is_empty():
		return false
	var payload := {
		"status": "closed",
		"current_players": 0,
		"last_heartbeat_at": Time.get_datetime_string_from_system(true) + "Z",
	}
	var query := "match_lobbies?join_code=eq.%s" % room_id.strip_edges().uri_encode()
	return _send_rest(query, HTTPClient.METHOD_PATCH, payload)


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
	return _send_rest("match_sessions", HTTPClient.METHOD_POST, payload)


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
	return _send_rest("match_participants", HTTPClient.METHOD_POST, payload)


func _compute_effective_status(base_status: String, current_players: int, max_players: int) -> String:
	if base_status == "closed":
		return "closed"
	if current_players >= max_players:
		return "full"
	return base_status


func _send_rest(resource_path: String, method: HTTPClient.Method, payload: Dictionary, prefer_header: String = "return=minimal") -> bool:
	if not is_reporter_enabled():
		return false
	var http := HTTPRequest.new()
	http.timeout = DEFAULT_TIMEOUT_SEC
	add_child(http)
	var url := "%s/rest/v1/%s" % [_supabase_url, resource_path]
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Content-Profile: vector_strike",
		"Prefer: " + prefer_header,
		"apikey: " + _service_role_key,
		"Authorization: Bearer " + _service_role_key,
	])
	http.request_completed.connect(func(_result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		if response_code < 200 or response_code >= 300:
			push_warning("[SupabaseServerReporter] REST %s returned HTTP %d" % [resource_path, response_code])
		http.queue_free()
	, CONNECT_ONE_SHOT)
	var err := http.request(url, headers, method, JSON.stringify(payload))
	if err != OK:
		push_warning("[SupabaseServerReporter] HTTPRequest failed to start for %s (err=%d)" % [resource_path, err])
		http.queue_free()
		return false
	return true
