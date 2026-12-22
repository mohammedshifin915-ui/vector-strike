class_name DedicatedServerManager
extends Node
## Headless, server-authoritative multiplayer host for VECTOR STRIKE.

signal server_started(port: int)
signal server_stopped
signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)

@export var listen_port: int = NetworkProtocol.DEFAULT_PORT
@export var max_players: int = NetworkProtocol.MAX_CLIENTS

var _peer: ENetMultiplayerPeer
var _connected_peers: Dictionary = {} # peer_id -> { "connected_at": int, "session_token": String }
var _is_running: bool = false


func start_server(port: int = listen_port) -> Error:
	if _is_running:
		return ERR_ALREADY_IN_USE

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, max_players)
	if err != OK:
		push_error("DedicatedServerManager: Failed to start ENet server on port %d (%s)." % [port, error_string(err)])
		return err

	multiplayer.multiplayer_peer = _peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	_is_running = true
	listen_port = port
	print("[DedicatedServer] Listening on UDP port %d (max %d players)." % [port, max_players])
	server_started.emit(port)
	return OK


func stop_server() -> void:
	if not _is_running:
		return
	if multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.disconnect(_on_peer_connected)
	if multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	if _peer != null:
		_peer.close()
	multiplayer.multiplayer_peer = null
	_connected_peers.clear()
	_is_running = false
	server_stopped.emit()


func is_running() -> bool:
	return _is_running


func get_connected_peer_ids() -> Array:
	return _connected_peers.keys()


func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_connected_peers[peer_id] = {
		"connected_at": Time.get_unix_time_from_system(),
		"validated": false,
	}
	print("[DedicatedServer] Peer connected: %d" % peer_id)
	peer_connected.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_connected_peers.erase(peer_id)
	print("[DedicatedServer] Peer disconnected: %d" % peer_id)
	peer_disconnected.emit(peer_id)
