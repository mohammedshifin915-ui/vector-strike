extends Node
## Unified ENet multiplayer lifecycle, room/lobby state, rate limiting, and structured logging.

enum ConnectionState {
	DISCONNECTED,
	CONNECTING,
	CONNECTED,
	HOSTING,
	ERROR,
}

signal connection_state_changed(new_state: ConnectionState, detail: String)
signal room_updated(room_info: Dictionary, players: Dictionary)
signal match_started(scene_path: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal room_start_blocked(reason: String)
signal host_disconnected(reason: String)

const DUSTYARD_SCENE := "res://scenes/maps/dustyard/dustyard.tscn"
const LOBBY_SCENE := "res://scenes/ui/lobby_menu.tscn"
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")
const LanDiscoveryScript := preload("res://scripts/networking/lan_discovery.gd")
const CONNECT_TIMEOUT_SEC := 8.0
const CONNECT_RATE_WINDOW_SEC := 2.0
const HEALTH_LOG_INTERVAL_SEC := 30.0

var state: ConnectionState = ConnectionState.DISCONNECTED
var last_error: String = ""
var room_info: Dictionary = {
	"server_name": "VECTOR STRIKE ARENA",
	"room_id": "",
	"host_ip": "127.0.0.1",
	"lan_ip": "127.0.0.1",
	"port": NetworkProtocol.DEFAULT_PORT,
	"max_players": 2,
	"map_id": "arena_01",
	"game_mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH,
	"duration_sec": 180.0,
	"kill_limit": 25,
	"friendly_fire": false,
	"in_match": false,
}
var room_players: Dictionary = {} # peer_id (int) -> { "name": String, "ready": bool, "team_id": int }

var _peer: ENetMultiplayerPeer
var _connect_timer: float = 0.0
var _health_timer: float = 0.0
var _last_host: String = "127.0.0.1"
var _last_port: int = NetworkProtocol.DEFAULT_PORT
var _expected_room_id: String = ""
var _ip_connect_timestamps: Dictionary = {} # ip (String) -> float (unix time)
var _server_reporter: Node = null
var _lan_broadcaster: Node = null
var _restart_in_progress: bool = false


func set_server_reporter(reporter: Node) -> void:
	_server_reporter = reporter


func _get_lobby_status_string() -> String:
	var max_p := int(room_info.get("max_players", 2))
	if room_players.size() >= max_p:
		return "full"
	return "in_match" if bool(room_info.get("in_match", false)) else "waiting"


func _sync_lobby_to_supabase(is_heartbeat: bool = false) -> void:
	if not GameStateManager.is_dedicated_server or _server_reporter == null:
		return
	var host_ip := str(room_info.get("host_ip", ""))
	if not NetworkProtocol.is_valid_public_endpoint(host_ip):
		return
	var rid := str(room_info.get("room_id", ""))
	if rid.is_empty():
		return
	var max_p := int(room_info.get("max_players", 2))
	var status_str := _get_lobby_status_string()
	if is_heartbeat:
		_server_reporter.call("send_lobby_heartbeat", rid, room_players.size(), max_p, status_str)
	else:
		_server_reporter.call("update_lobby_state", rid, room_players.size(), max_p, status_str)


func _ready() -> void:
	SceneManager.scene_changing.connect(_on_scene_changing)


func _process(delta: float) -> void:
	if state == ConnectionState.CONNECTING:
		_connect_timer -= delta
		if _connect_timer <= 0.0:
			_set_error("Connection timed out after %.0fs (%s:%d unreachable)." % [CONNECT_TIMEOUT_SEC, _last_host, _last_port])
			disconnect_from_match(false)
	elif state == ConnectionState.HOSTING and GameStateManager.is_dedicated_server:
		_health_timer += delta
		if _health_timer >= HEALTH_LOG_INTERVAL_SEC:
			_health_timer = 0.0
			_log_server("health", {
				"room_id": room_info.get("room_id", ""),
				"players": room_players.size(),
				"max_players": room_info.get("max_players", 8),
				"port": room_info.get("port", NetworkProtocol.DEFAULT_PORT),
			})
			_sync_lobby_to_supabase(true)


func host_room(
	port: int = NetworkProtocol.DEFAULT_PORT,
	max_players: int = 2,
	room_id: String = "",
	server_name: String = "VECTOR STRIKE ARENA",
	public_address: String = "127.0.0.1",
	map_id: String = "arena_01"
) -> Error:
	disconnect_from_match(false)
	last_error = ""
	if port < 1 or port > 65535:
		_set_error("Invalid server UDP port: %d." % port)
		return ERR_INVALID_PARAMETER
	if not MapRegistryScript.is_valid_map(map_id):
		_set_error("Unknown map ID: '%s'." % map_id)
		return ERR_INVALID_PARAMETER

	var clamped_cap := clampi(max_players, 2, 16)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, clamped_cap)
	if err != OK:
		_set_error("Failed to host on UDP port %d (%s)." % [port, error_string(err)])
		return err

	multiplayer.multiplayer_peer = _peer
	_bind_multiplayer_signals()

	var resolved_id := room_id.strip_edges()
	if resolved_id.is_empty():
		resolved_id = "VS-%04d" % (randi() % 9000 + 1000)

	var clean_sname := server_name.strip_edges().substr(0, 32)
	if clean_sname.is_empty():
		clean_sname = "VECTOR STRIKE ARENA"

	var lan_ip := get_local_lan_ip()
	var resolved_host_ip := public_address.strip_edges()
	if (resolved_host_ip.is_empty() or resolved_host_ip == "127.0.0.1") and not GameStateManager.is_dedicated_server:
		resolved_host_ip = lan_ip

	var initial_mode: int = int(GameStateManager.match_settings.get("game_mode", NetworkProtocol.GameMode.TEAM_DEATHMATCH))
	var initial_dur: float = clampf(float(GameStateManager.match_settings.get("duration_sec", 180.0)), 30.0, 1800.0)
	var initial_kl: int = clampi(int(GameStateManager.match_settings.get("kill_limit", 25)), 1, 200)
	var initial_ff: bool = bool(GameStateManager.match_settings.get("friendly_fire", false))

	room_info = {
		"server_name": clean_sname,
		"room_id": resolved_id,
		"host_ip": resolved_host_ip,
		"lan_ip": lan_ip,
		"port": port,
		"max_players": clamped_cap,
		"map_id": map_id,
		"game_mode": initial_mode,
		"duration_sec": initial_dur,
		"kill_limit": initial_kl,
		"friendly_fire": initial_ff,
		"in_match": false,
	}
	room_players.clear()
	_ip_connect_timestamps.clear()
	_health_timer = 0.0

	if not GameStateManager.is_dedicated_server:
		var pname := PlayerManager.get_display_name()
		var host_team := 1 if initial_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH else 0
		room_players[1] = {
			"name": pname,
			"ready": true,
			"team_id": host_team,
			"customization": PlayerManager.get_character_loadout(),
		}

	_set_state(ConnectionState.HOSTING, "Hosting %s (%s) on UDP %d (max %d)" % [clean_sname, resolved_id, port, clamped_cap])
	_log_server("server_started", {"server_name": clean_sname, "room_id": resolved_id, "port": port, "max_players": clamped_cap})
	if not GameStateManager.is_dedicated_server:
		if _lan_broadcaster == null:
			_lan_broadcaster = LanDiscoveryScript.new()
			_lan_broadcaster.name = "LanBroadcaster"
			add_child(_lan_broadcaster)
		_lan_broadcaster.start_hosting_broadcast(_build_lan_broadcast_info(), room_players.size())
	if GameStateManager.is_dedicated_server and _server_reporter != null:
		if NetworkProtocol.is_valid_public_endpoint(resolved_host_ip):
			_server_reporter.call("register_lobby", resolved_id, clean_sname, resolved_host_ip, port, clamped_cap, 0, "waiting")
		else:
			_log_server("public_registration_skipped", {"host_ip": resolved_host_ip, "reason": "not a public endpoint"})
	room_updated.emit(room_info, room_players)
	return OK


func join_room(host_ip: String, port: int = NetworkProtocol.DEFAULT_PORT, room_id: String = "") -> Error:
	disconnect_from_match(false)
	last_error = ""
	_last_host = host_ip.strip_edges()
	if _last_host.is_empty():
		_set_error("Server IP address cannot be empty.")
		return ERR_INVALID_PARAMETER
	if _last_host.contains(" "):
		_set_error("Server IP address cannot contain spaces.")
		return ERR_INVALID_PARAMETER
	if port < 1 or port > 65535:
		_set_error("UDP port must be between 1 and 65535 (got %d)." % port)
		return ERR_INVALID_PARAMETER
	var clean_room := room_id.strip_edges()
	if clean_room.contains(" "):
		_set_error("Room ID cannot contain spaces.")
		return ERR_INVALID_PARAMETER

	_last_port = port
	_expected_room_id = clean_room.substr(0, 24)

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(_last_host, _last_port)
	if err != OK:
		_set_error("Failed to connect to %s:%d (%s)." % [_last_host, _last_port, error_string(err)])
		return err

	multiplayer.multiplayer_peer = _peer
	_bind_multiplayer_signals()
	_connect_timer = CONNECT_TIMEOUT_SEC
	_set_state(ConnectionState.CONNECTING, "Connecting to %s:%d..." % [_last_host, _last_port])
	return OK


func reconnect_last_server() -> Error:
	return join_room(_last_host, _last_port, _expected_room_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_online_match():
		if multiplayer.is_server():
			client_host_closed_room.rpc("Host closed the game.")
		else:
			server_notify_leave.rpc_id(1)
		if _peer != null:
			_peer.poll()
		disconnect_from_match(false)


func leave_match() -> void:
	if is_online_match() and _peer != null:
		if multiplayer.is_server():
			client_host_closed_room.rpc("Host left the match.")
		else:
			server_notify_leave.rpc_id(1)
		_peer.poll()
		if is_inside_tree():
			await get_tree().process_frame
	disconnect_from_match(true)


func disconnect_from_match(emit_state: bool = true) -> void:
	if _lan_broadcaster != null:
		_lan_broadcaster.stop_hosting_broadcast()
	_unbind_multiplayer_signals()
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	room_players.clear()
	room_info["in_match"] = false
	_restart_in_progress = false
	if emit_state:
		_set_state(ConnectionState.DISCONNECTED, "Disconnected")
	room_updated.emit(room_info, room_players)


func shutdown_server() -> void:
	if state == ConnectionState.HOSTING:
		var rid := str(room_info.get("room_id", ""))
		_log_server("server_shutdown", {"room_id": rid, "players": room_players.size()})
		if GameStateManager.is_dedicated_server and _server_reporter != null and not rid.is_empty():
			_server_reporter.call("close_lobby", rid)
	disconnect_from_match(true)


func is_online_match() -> bool:
	return multiplayer.has_multiplayer_peer() and (state == ConnectionState.CONNECTED or state == ConnectionState.HOSTING)


func set_local_ready(ready: bool) -> void:
	if not is_online_match():
		return
	if multiplayer.is_server():
		server_set_ready(ready)
	else:
		server_set_ready.rpc_id(1, ready)


func are_all_players_ready() -> bool:
	if room_players.is_empty():
		return false
	for pid: int in room_players.keys():
		var p: Dictionary = room_players[pid]
		if not bool(p.get("ready", false)):
			return false
	return true


func get_local_lan_ip() -> String:
	var fallback_ipv4 := ""
	for addr: String in IP.get_local_addresses():
		if addr.is_empty() or addr == "127.0.0.1" or addr == "::1":
			continue
		if addr.contains(":"):
			continue
		if addr.begins_with("169.254."):
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10.") or addr.begins_with("172."):
			return addr
		if fallback_ipv4.is_empty():
			fallback_ipv4 = addr
	return fallback_ipv4 if not fallback_ipv4.is_empty() else "127.0.0.1"


func set_host_map(map_id: String) -> bool:
	if not is_online_match() or not multiplayer.is_server():
		return false
	if not MapRegistryScript.is_valid_map(map_id):
		_set_error("Rejected unknown map ID: '%s'." % map_id)
		return false
	room_info["map_id"] = map_id
	_broadcast_room_state()
	return true


func set_host_match_settings(game_mode: int, duration_sec: float = 180.0, kill_limit: int = 25, friendly_fire: bool = false) -> bool:
	if not is_online_match() or not multiplayer.is_server():
		return false
	var clamped_mode := NetworkProtocol.GameMode.TEAM_DEATHMATCH if game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH else NetworkProtocol.GameMode.DEATHMATCH
	room_info["game_mode"] = clamped_mode
	room_info["duration_sec"] = clampf(duration_sec, 30.0, 1800.0)
	room_info["kill_limit"] = clampi(kill_limit, 1, 200)
	room_info["friendly_fire"] = friendly_fire if clamped_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH else false
	_rebalance_room_teams()
	_broadcast_room_state()
	return true


func _rebalance_room_teams() -> void:
	var is_tdm := int(room_info.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	var idx := 0
	for pid: int in room_players.keys():
		if not is_tdm:
			room_players[pid]["team_id"] = 0
		else:
			room_players[pid]["team_id"] = 1 if (idx % 2 == 0) else 2
		idx += 1


func _assign_balanced_team(exclude_peer_id: int = -1) -> int:
	if int(room_info.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH)) != NetworkProtocol.GameMode.TEAM_DEATHMATCH:
		return 0
	var blue_count := 0
	var red_count := 0
	for pid: int in room_players.keys():
		if pid == exclude_peer_id:
			continue
		var tid := int(room_players[pid].get("team_id", 0))
		if tid == 1:
			blue_count += 1
		elif tid == 2:
			red_count += 1
	return 1 if blue_count <= red_count else 2


func host_start_match(force: bool = false) -> bool:
	if not is_online_match() or not multiplayer.is_server():
		return false
	if not force and not GameStateManager.is_dedicated_server and not are_all_players_ready():
		var msg := "Cannot start: all connected players must be READY."
		last_error = msg
		room_start_blocked.emit(msg)
		return false
	var mid := str(room_info.get("map_id", "arena_01"))
	var target_scene := MapRegistryScript.get_map_scene(mid)
	if target_scene.is_empty():
		_set_error("Invalid room map ID: '%s'." % mid)
		return false
	room_info["in_match"] = true
	_broadcast_room_state()
	_sync_lobby_to_supabase(false)
	_log_server("match_start", {"room_id": room_info.get("room_id", ""), "players": room_players.size(), "map_id": mid})
	client_start_match.rpc(target_scene)
	return true


func host_restart_match() -> bool:
	if not is_online_match() or not multiplayer.is_server():
		return false
	if _restart_in_progress or SceneManager.is_transitioning():
		return false
	var mid := str(room_info.get("map_id", "arena_01"))
	var target_scene := MapRegistryScript.get_map_scene(mid)
	if target_scene.is_empty():
		var msg := "Cannot restart match: invalid map '%s'." % mid
		_set_error(msg)
		room_start_blocked.emit(msg)
		return false
	# Prune any disconnected peers from room_players before restarting.
	var connected_set := {}
	if not GameStateManager.is_dedicated_server:
		connected_set[1] = true
	for pid: int in multiplayer.get_peers():
		connected_set[pid] = true
	for pid_var: Variant in room_players.keys():
		var pid := int(pid_var)
		if not connected_set.has(pid):
			room_players.erase(pid)
	_restart_in_progress = true
	room_info["in_match"] = true
	_broadcast_room_state()
	_sync_lobby_to_supabase(false)
	_log_server("match_restart", {"room_id": room_info.get("room_id", ""), "players": room_players.size(), "map_id": mid})
	client_start_match.rpc(target_scene)
	return true


func host_return_to_lobby() -> void:
	if not is_online_match() or not multiplayer.is_server():
		return
	room_info["in_match"] = false
	_broadcast_room_state()
	_sync_lobby_to_supabase(false)
	_log_server("return_to_lobby", {"room_id": room_info.get("room_id", "")})
	client_return_to_lobby.rpc(LOBBY_SCENE)


@rpc("any_peer", "call_remote", "reliable")
func server_notify_leave() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	_handle_server_peer_departure(sender_id, "client_leave")
	if _peer != null and _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		_peer.disconnect_peer(sender_id, true)


@rpc("authority", "call_remote", "reliable")
func client_host_closed_room(reason: String) -> void:
	_set_error(reason)
	disconnect_from_match(false)
	host_disconnected.emit(reason)


@rpc("any_peer", "call_remote", "reliable")
func server_register_client(player_name: String, requested_room_id: String = "", customization: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var req_id := requested_room_id.strip_edges()
	var active_id := str(room_info.get("room_id", ""))
	if not req_id.is_empty() and not active_id.is_empty() and req_id != active_id:
		_log_server("reject_room_mismatch", {"peer_id": sender_id, "requested": req_id, "expected": active_id})
		client_reject_connection.rpc_id(sender_id, "Room ID mismatch (expected '%s')." % active_id)
		_peer.disconnect_peer(sender_id, false)
		return
	var max_p := int(room_info.get("max_players", 2))
	if not room_players.has(sender_id) and room_players.size() >= max_p:
		_log_server("reject_room_full", {"peer_id": sender_id, "max_players": max_p})
		client_reject_connection.rpc_id(sender_id, "Room is full (%d/%d)." % [room_players.size(), max_p])
		_peer.disconnect_peer(sender_id, false)
		return

	var clean_name := PlayerManager.sanitize_display_name(player_name)
	var existing_team := int(room_players[sender_id].get("team_id", 0)) if room_players.has(sender_id) else _assign_balanced_team(sender_id)
	if int(room_info.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH and existing_team == 0:
		existing_team = _assign_balanced_team(sender_id)
	elif int(room_info.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH)) != NetworkProtocol.GameMode.TEAM_DEATHMATCH:
		existing_team = 0
	var clean_cust := PlayerManager.CosmeticRegistryScript.sanitize_loadout(customization)
	room_players[sender_id] = {"name": clean_name, "ready": false, "team_id": existing_team, "customization": clean_cust}
	_log_server("peer_registered", {"peer_id": sender_id, "name": clean_name, "team_id": existing_team})
	_broadcast_room_state()
	_sync_lobby_to_supabase(false)
	if bool(room_info.get("in_match", false)):
		var target_scene := MapRegistryScript.get_map_scene(str(room_info.get("map_id", "arena_01")))
		if not target_scene.is_empty():
			client_start_match.rpc_id(sender_id, target_scene)


@rpc("authority", "call_remote", "reliable")
func client_reject_connection(reason: String) -> void:
	_set_error(reason)
	disconnect_from_match(false)


@rpc("any_peer", "call_remote", "reliable")
func server_set_ready(ready: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if room_players.has(sender_id):
		room_players[sender_id]["ready"] = ready
		_broadcast_room_state()


@rpc("authority", "call_local", "reliable")
func client_sync_room(info: Dictionary, players: Dictionary) -> void:
	room_info = info
	room_players = players
	room_updated.emit(room_info, room_players)


@rpc("authority", "call_local", "reliable")
func client_start_match(scene_path: String) -> void:
	if not MapRegistryScript.is_valid_scene_path(scene_path):
		_restart_in_progress = false
		_set_error("Rejected unknown map scene: '%s'." % scene_path)
		return
	if SceneManager.is_transitioning():
		return
	GameStateManager.set_match_settings({
		"game_mode": int(room_info.get("game_mode", NetworkProtocol.GameMode.TEAM_DEATHMATCH)),
		"duration_sec": float(room_info.get("duration_sec", 180.0)),
		"kill_limit": int(room_info.get("kill_limit", 25)),
		"friendly_fire": bool(room_info.get("friendly_fire", false)),
	})
	GameStateManager.transition_to(GameStateManager.State.PLAYING_ONLINE)
	match_started.emit(scene_path)
	var err := await SceneManager.change_scene(scene_path)
	_restart_in_progress = false
	if err != OK and err != ERR_BUSY:
		var msg := "Failed to load match scene (%s)." % error_string(err)
		_set_error(msg)
		room_start_blocked.emit(msg)


@rpc("authority", "call_local", "reliable")
func client_return_to_lobby(scene_path: String) -> void:
	GameStateManager.transition_to(GameStateManager.State.LOBBY)
	SceneManager.change_scene(scene_path)


func _broadcast_room_state() -> void:
	client_sync_room.rpc(room_info, room_players)
	if _lan_broadcaster != null and state == ConnectionState.HOSTING and not GameStateManager.is_dedicated_server:
		_lan_broadcaster.update_broadcast_payload(_build_lan_broadcast_info(), room_players.size())


func _build_lan_broadcast_info() -> Dictionary:
	var info := room_info.duplicate()
	var mid := str(info.get("map_id", "arena_01"))
	var minfo := MapRegistryScript.get_map_info(mid)
	info["map_name"] = str(minfo.get("name", mid.to_upper()))
	return info


func _bind_multiplayer_signals() -> void:
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)


func _unbind_multiplayer_signals() -> void:
	if multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.disconnect(_on_peer_connected)
	if multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	if multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.disconnect(_on_connected_to_server)
	if multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.disconnect(_on_connection_failed)
	if multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.disconnect(_on_server_disconnected)


func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		var enet_peer := _peer.get_peer(peer_id)
		if enet_peer != null:
			enet_peer.set_timeout(16, 4000, 8000)
			var remote_ip := enet_peer.get_remote_address()
			if remote_ip != "127.0.0.1" and remote_ip != "::1" and not remote_ip.is_empty():
				var now := Time.get_unix_time_from_system()
				var last_ts := float(_ip_connect_timestamps.get(remote_ip, 0.0))
				if now - last_ts < CONNECT_RATE_WINDOW_SEC:
					_log_server("rate_limit_disconnect", {"ip": remote_ip, "peer_id": peer_id})
					_peer.disconnect_peer(peer_id, false)
					return
				_ip_connect_timestamps[remote_ip] = now

		if not room_players.has(peer_id):
			var team_id := _assign_balanced_team(peer_id)
			room_players[peer_id] = {"name": "Pilot_%d" % peer_id, "ready": false, "team_id": team_id}
		_broadcast_room_state()
	peer_joined.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		_handle_server_peer_departure(peer_id, "peer_disconnected")


func _handle_server_peer_departure(peer_id: int, reason: String) -> void:
	if not multiplayer.is_server():
		return
	if not room_players.has(peer_id) and PlayerManager.get_player(peer_id) == null:
		return
	room_players.erase(peer_id)
	_log_server(reason, {"peer_id": peer_id, "remaining": room_players.size()})
	_broadcast_room_state()
	_sync_lobby_to_supabase(false)
	peer_left.emit(peer_id)


func _on_connected_to_server() -> void:
	_set_state(ConnectionState.CONNECTED, "Connected to %s:%d" % [_last_host, _last_port])
	var pname := PlayerManager.get_display_name()
	server_register_client.rpc_id(1, pname, _expected_room_id, PlayerManager.get_character_loadout())


func _on_connection_failed() -> void:
	_set_error("Connection failed to %s:%d." % [_last_host, _last_port])
	disconnect_from_match(false)


func _on_server_disconnected() -> void:
	var msg := "Lost connection to host/server."
	_set_error(msg)
	disconnect_from_match(false)
	host_disconnected.emit(msg)


func _on_scene_changing(target_path: String) -> void:
	if target_path.ends_with("main_menu.tscn") and state != ConnectionState.DISCONNECTED:
		disconnect_from_match()


func _set_error(msg: String) -> void:
	last_error = msg
	_set_state(ConnectionState.ERROR, msg)


func _set_state(new_state: ConnectionState, detail: String) -> void:
	state = new_state
	connection_state_changed.emit(state, detail)


func _log_server(event_name: String, fields: Dictionary) -> void:
	print("[SERVER_EVENT] ts=%s event=%s data=%s" % [Time.get_datetime_string_from_system(true), event_name, JSON.stringify(fields)])
