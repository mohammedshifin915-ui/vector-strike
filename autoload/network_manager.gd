extends Node
## Unified ENet multiplayer lifecycle, room/lobby state, and connection manager.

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

const DUSTYARD_SCENE := "res://scenes/maps/dustyard/dustyard.tscn"
const CONNECT_TIMEOUT_SEC := 8.0

var state: ConnectionState = ConnectionState.DISCONNECTED
var room_info: Dictionary = {
	"room_id": "",
	"host_ip": "127.0.0.1",
	"port": NetworkProtocol.DEFAULT_PORT,
	"max_players": 2,
	"in_match": false,
}
var room_players: Dictionary = {} # peer_id (int) -> { "name": String, "ready": bool, "team_id": int }

var _peer: ENetMultiplayerPeer
var _connect_timer: float = 0.0
var _last_host: String = "127.0.0.1"
var _last_port: int = NetworkProtocol.DEFAULT_PORT


func _ready() -> void:
	SceneManager.scene_changing.connect(_on_scene_changing)


func _process(delta: float) -> void:
	if state == ConnectionState.CONNECTING:
		_connect_timer -= delta
		if _connect_timer <= 0.0:
			_set_state(ConnectionState.ERROR, "Connection timed out after %.0fs." % CONNECT_TIMEOUT_SEC)
			disconnect_from_match(false)


func host_room(port: int = NetworkProtocol.DEFAULT_PORT, max_players: int = 2, room_id: String = "") -> Error:
	disconnect_from_match(false)
	var clamped_cap := clampi(max_players, 2, 8)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, clamped_cap)
	if err != OK:
		_set_state(ConnectionState.ERROR, "Failed to host on port %d (%s)." % [port, error_string(err)])
		return err

	multiplayer.multiplayer_peer = _peer
	_bind_multiplayer_signals()

	room_info = {
		"room_id": room_id if not room_id.is_empty() else "VS-%04d" % (randi() % 9000 + 1000),
		"host_ip": "127.0.0.1",
		"port": port,
		"max_players": clamped_cap,
		"in_match": false,
	}
	room_players.clear()

	if not GameStateManager.is_dedicated_server:
		var pname := str(PlayerManager.local_profile.get("display_name", "Host"))
		room_players[1] = {"name": pname, "ready": true, "team_id": 1}

	_set_state(ConnectionState.HOSTING, "Hosting %s on port %d" % [room_info["room_id"], port])
	room_updated.emit(room_info, room_players)
	return OK


func join_room(host_ip: String, port: int = NetworkProtocol.DEFAULT_PORT, _room_id: String = "") -> Error:
	disconnect_from_match(false)
	_last_host = host_ip.strip_edges()
	_last_port = port

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(_last_host, _last_port)
	if err != OK:
		_set_state(ConnectionState.ERROR, "Failed to connect to %s:%d (%s)." % [_last_host, _last_port, error_string(err)])
		return err

	multiplayer.multiplayer_peer = _peer
	_bind_multiplayer_signals()
	_connect_timer = CONNECT_TIMEOUT_SEC
	_set_state(ConnectionState.CONNECTING, "Connecting to %s:%d..." % [_last_host, _last_port])
	return OK


func reconnect_last_server() -> Error:
	return join_room(_last_host, _last_port)


func disconnect_from_match(emit_state: bool = true) -> void:
	_unbind_multiplayer_signals()
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	room_players.clear()
	room_info["in_match"] = false
	if emit_state:
		_set_state(ConnectionState.DISCONNECTED, "Disconnected")
	room_updated.emit(room_info, room_players)


func is_online_match() -> bool:
	return multiplayer.has_multiplayer_peer() and (state == ConnectionState.CONNECTED or state == ConnectionState.HOSTING)


func set_local_ready(ready: bool) -> void:
	if not is_online_match():
		return
	if multiplayer.is_server():
		server_set_ready(ready)
	else:
		server_set_ready.rpc_id(1, ready)


func host_start_match() -> void:
	if not is_online_match() or not multiplayer.is_server():
		return
	room_info["in_match"] = true
	_broadcast_room_state()
	client_start_match.rpc(DUSTYARD_SCENE)


@rpc("any_peer", "call_remote", "reliable")
func server_register_client(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var clean_name := player_name.strip_edges().substr(0, 24)
	if clean_name.is_empty():
		clean_name = "Pilot_%d" % sender_id
	var team_id := 1 if (room_players.size() % 2 == 0) else 2
	room_players[sender_id] = {"name": clean_name, "ready": false, "team_id": team_id}
	_broadcast_room_state()
	if bool(room_info.get("in_match", false)):
		client_start_match.rpc_id(sender_id, DUSTYARD_SCENE)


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
	GameStateManager.transition_to(GameStateManager.State.PLAYING_ONLINE)
	match_started.emit(scene_path)
	SceneManager.change_scene(scene_path)


func _broadcast_room_state() -> void:
	client_sync_room.rpc(room_info, room_players)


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
		if not room_players.has(peer_id):
			var team_id := 1 if (room_players.size() % 2 == 0) else 2
			room_players[peer_id] = {"name": "Pilot_%d" % peer_id, "ready": false, "team_id": team_id}
		_broadcast_room_state()
	peer_joined.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		room_players.erase(peer_id)
		_broadcast_room_state()
	peer_left.emit(peer_id)


func _on_connected_to_server() -> void:
	_set_state(ConnectionState.CONNECTED, "Connected to %s:%d" % [_last_host, _last_port])
	var pname := str(PlayerManager.local_profile.get("display_name", "Pilot"))
	server_register_client.rpc_id(1, pname)


func _on_connection_failed() -> void:
	_set_state(ConnectionState.ERROR, "Connection failed to %s:%d" % [_last_host, _last_port])
	disconnect_from_match(false)


func _on_server_disconnected() -> void:
	_set_state(ConnectionState.DISCONNECTED, "Server disconnected")
	disconnect_from_match(false)


func _on_scene_changing(target_path: String) -> void:
	if target_path.ends_with("main_menu.tscn") and state != ConnectionState.DISCONNECTED:
		disconnect_from_match()


func _set_state(new_state: ConnectionState, detail: String) -> void:
	state = new_state
	connection_state_changed.emit(state, detail)
