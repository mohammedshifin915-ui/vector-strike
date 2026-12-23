class_name MatchmakingService
extends Node
## Coordinates matchmaking queue tickets, Supabase room discovery, and Room ID lookup.
## Uses ONLY the public Supabase publishable key on clients; never stores service_role keys.

signal queue_joined(ticket_id: String)
signal queue_cancelled
signal match_found(lobby_info: Dictionary)
signal matchmaking_error(reason: String)
signal room_lookup_succeeded(room_data: Dictionary)
signal room_lookup_failed(reason: String)
signal rooms_listed(rooms: Array)

const DEFAULT_SUPABASE_URL := "https://ryvfhhszpvigezxzvkll.supabase.co"
const DEFAULT_PUBLISHABLE_KEY := "sb_publishable_cYwBAbfyGTHLj7iNpx0IKA_SLuSj3Tl"
const HEARTBEAT_TTL_SEC := 90.0
const REQUEST_TIMEOUT_SEC := 8.0

@export var supabase_url: String = DEFAULT_SUPABASE_URL
@export var publishable_key: String = DEFAULT_PUBLISHABLE_KEY

var _active_ticket_id: String = ""
var _is_queued: bool = false

# Deterministic local registry for offline/headless unit tests.
var use_local_registry: bool = false
var _local_rooms: Dictionary = {} # join_code -> Dictionary


func is_queued() -> bool:
	return _is_queued


func get_active_ticket_id() -> String:
	return _active_ticket_id


func local_clear_rooms() -> void:
	_local_rooms.clear()


func local_register_room(room_data: Dictionary) -> Dictionary:
	var code := str(room_data.get("join_code", "")).strip_edges()
	if code.is_empty():
		return {"ok": false, "error": "Room ID cannot be empty."}
	if _local_rooms.has(code) and str(_local_rooms[code].get("status", "")) != "closed":
		return {"ok": false, "error": "Duplicate Room ID '%s'." % code}
	var entry := {
		"join_code": code,
		"server_name": str(room_data.get("server_name", "VECTOR STRIKE ARENA")),
		"server_endpoint": str(room_data.get("server_endpoint", "127.0.0.1")),
		"udp_port": int(room_data.get("udp_port", NetworkProtocol.DEFAULT_PORT)),
		"current_players": int(room_data.get("current_players", 0)),
		"max_players": int(room_data.get("max_players", 8)),
		"status": str(room_data.get("status", "waiting")),
		"is_private": bool(room_data.get("is_private", false)),
		"last_heartbeat_unix": float(room_data.get("last_heartbeat_unix", Time.get_unix_time_from_system())),
	}
	_local_rooms[code] = entry
	return {"ok": true, "room": entry}


func local_update_heartbeat(room_id: String, current_players: int, status: String = "waiting", heartbeat_unix: float = -1.0) -> bool:
	if not _local_rooms.has(room_id):
		return false
	var entry: Dictionary = _local_rooms[room_id]
	entry["current_players"] = current_players
	entry["status"] = "full" if (status != "closed" and current_players >= int(entry.get("max_players", 8))) else status
	entry["last_heartbeat_unix"] = Time.get_unix_time_from_system() if heartbeat_unix < 0.0 else heartbeat_unix
	_local_rooms[room_id] = entry
	return true


func local_close_room(room_id: String) -> bool:
	if not _local_rooms.has(room_id):
		return false
	_local_rooms[room_id]["status"] = "closed"
	_local_rooms[room_id]["current_players"] = 0
	return true


func lookup_room_by_id(room_id: String) -> void:
	var code := room_id.strip_edges()
	if code.is_empty():
		room_lookup_failed.emit("Enter a Room ID to look up.")
		return
	if code.contains(" "):
		room_lookup_failed.emit("Room ID cannot contain spaces.")
		return

	if use_local_registry:
		if not _local_rooms.has(code):
			room_lookup_failed.emit("Room '%s' not found." % code)
			return
		var validation := _validate_room_record(_local_rooms[code])
		if not bool(validation.get("ok", false)):
			room_lookup_failed.emit(str(validation.get("error", "Room unavailable.")))
			return
		room_lookup_succeeded.emit(validation["room"])
		return

	var path := "match_lobbies?join_code=eq.%s&select=join_code,server_name,server_endpoint,udp_port,current_players,max_players,status,is_private,last_heartbeat_at" % code.uri_encode()
	_get_rest(path, func(ok: bool, data: Variant, err_msg: String) -> void:
		if not ok:
			room_lookup_failed.emit(err_msg)
			return
		if not (data is Array) or (data as Array).is_empty():
			room_lookup_failed.emit("Room '%s' not found or expired." % code)
			return
		var validation := _validate_room_record((data as Array)[0])
		if not bool(validation.get("ok", false)):
			room_lookup_failed.emit(str(validation.get("error", "Room unavailable.")))
			return
		room_lookup_succeeded.emit(validation["room"])
	)


func fetch_available_rooms() -> void:
	if use_local_registry:
		var out: Array[Dictionary] = []
		for code: String in _local_rooms.keys():
			var row: Dictionary = _local_rooms[code]
			if bool(row.get("is_private", false)):
				continue
			var validation := _validate_room_record(row)
			if bool(validation.get("ok", false)):
				out.append(validation["room"])
		rooms_listed.emit(out)
		return

	var path := "match_lobbies?is_private=eq.false&status=in.(waiting,open,in_match,in_progress)&select=join_code,server_name,server_endpoint,udp_port,current_players,max_players,status,is_private,last_heartbeat_at&order=created_at.desc&limit=20"
	_get_rest(path, func(ok: bool, data: Variant, err_msg: String) -> void:
		if not ok:
			room_lookup_failed.emit(err_msg)
			return
		var out: Array[Dictionary] = []
		if data is Array:
			for item: Variant in (data as Array):
				if item is Dictionary:
					var validation := _validate_room_record(item as Dictionary)
					if bool(validation.get("ok", false)):
						out.append(validation["room"])
		rooms_listed.emit(out)
	)


func _validate_room_record(raw: Dictionary) -> Dictionary:
	var code := str(raw.get("join_code", "")).strip_edges()
	var status := str(raw.get("status", "closed")).strip_edges()
	var current_p := int(raw.get("current_players", 0))
	var max_p := int(raw.get("max_players", 0))
	var endpoint := str(raw.get("server_endpoint", "")).strip_edges()
	var port := int(raw.get("udp_port", NetworkProtocol.DEFAULT_PORT))

	if status == "closed":
		return {"ok": false, "error": "Room '%s' is closed." % code}
	if _is_room_expired(raw):
		return {"ok": false, "error": "Room '%s' has expired." % code}
	if status == "full" or current_p >= max_p:
		return {"ok": false, "error": "Room '%s' is full (%d/%d)." % [code, current_p, max_p]}
	if endpoint.is_empty() or port < 1 or port > 65535:
		return {"ok": false, "error": "Room '%s' has an invalid server endpoint." % code}

	return {
		"ok": true,
		"room": {
			"join_code": code,
			"server_name": str(raw.get("server_name", "VECTOR STRIKE ARENA")),
			"server_endpoint": endpoint,
			"udp_port": port,
			"current_players": current_p,
			"max_players": max_p,
			"status": status,
		},
	}


func _is_room_expired(raw: Dictionary) -> bool:
	var now_unix := Time.get_unix_time_from_system()
	if raw.has("last_heartbeat_unix"):
		return (now_unix - float(raw["last_heartbeat_unix"])) > HEARTBEAT_TTL_SEC
	var iso := str(raw.get("last_heartbeat_at", "")).strip_edges()
	if iso.is_empty():
		return false
	var parsed_unix := Time.get_unix_time_from_datetime_string(iso)
	if parsed_unix <= 0:
		return false
	return (now_unix - float(parsed_unix)) > HEARTBEAT_TTL_SEC


func _get_rest(resource_path: String, cb: Callable) -> void:
	if supabase_url.is_empty() or publishable_key.is_empty():
		cb.call(false, null, "Supabase matchmaking is not configured.")
		return
	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SEC
	add_child(http)
	var url := "%s/rest/v1/%s" % [supabase_url.rstrip("/"), resource_path]
	var headers := PackedStringArray([
		"Accept: application/json",
		"Accept-Profile: vector_strike",
		"apikey: " + publishable_key,
		"Authorization: Bearer " + publishable_key,
	])
	http.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
			cb.call(false, null, "Matchmaking server unavailable (HTTP %d)." % response_code)
			return
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		cb.call(true, parsed, "")
	, CONNECT_ONE_SHOT)
	var err := http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		cb.call(false, null, "Failed to start matchmaking request (%s)." % error_string(err))


func request_match(game_mode: String, region: String) -> Error:
	if _is_queued:
		return ERR_ALREADY_IN_USE
	if game_mode not in ["deathmatch", "team_deathmatch"]:
		matchmaking_error.emit("Unsupported game mode: %s" % game_mode)
		return ERR_INVALID_PARAMETER

	_is_queued = true
	_active_ticket_id = "pending-%s-%s" % [game_mode, region]
	queue_joined.emit(_active_ticket_id)
	return OK


func cancel_match() -> void:
	_is_queued = false
	_active_ticket_id = ""
	queue_cancelled.emit()
