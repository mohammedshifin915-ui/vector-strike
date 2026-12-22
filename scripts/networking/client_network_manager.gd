class_name ClientNetworkManager
extends Node
## Client-side ENet connection handler separated from server authority.

signal connected_to_server
signal connection_failed
signal disconnected_from_server

var _peer: ENetMultiplayerPeer


func connect_to_server(host: String, port: int = NetworkProtocol.DEFAULT_PORT) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(host, port)
	if err != OK:
		push_warning("ClientNetworkManager: Connect failed (%s)." % error_string(err))
		return err

	multiplayer.multiplayer_peer = _peer
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_disconnected):
		multiplayer.server_disconnected.connect(_on_disconnected)
	return OK


func disconnect_from_server() -> void:
	if _peer != null:
		_peer.close()
	multiplayer.multiplayer_peer = null


func _on_connected() -> void:
	connected_to_server.emit()


func _on_connection_failed() -> void:
	connection_failed.emit()


func _on_disconnected() -> void:
	disconnected_from_server.emit()
