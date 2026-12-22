extends Node
## Manages local player identity metadata and active match player registry.

signal local_profile_updated(profile: Dictionary)
signal player_registered(peer_id: int, player_node: Node)
signal player_unregistered(peer_id: int)

var local_profile: Dictionary = {
	"player_id": "",
	"username": "pilot_guest",
	"display_name": "Guest Pilot",
	"avatar_url": "",
	"is_authenticated": false,
}

var _active_players: Dictionary = {} # peer_id (int) -> Node


func set_local_profile(profile: Dictionary) -> void:
	local_profile.merge(profile, true)
	local_profile_updated.emit(local_profile)


func clear_local_profile() -> void:
	local_profile = {
		"player_id": "",
		"username": "pilot_guest",
		"display_name": "Guest Pilot",
		"avatar_url": "",
		"is_authenticated": false,
	}
	local_profile_updated.emit(local_profile)


func register_player(peer_id: int, player_node: Node) -> void:
	_active_players[peer_id] = player_node
	player_registered.emit(peer_id, player_node)


func unregister_player(peer_id: int) -> void:
	if _active_players.has(peer_id):
		_active_players.erase(peer_id)
		player_unregistered.emit(peer_id)


func get_player(peer_id: int) -> Node:
	return _active_players.get(peer_id, null)


func get_all_players() -> Array:
	return _active_players.values()


func get_local_player() -> Node:
	var local_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	return _active_players.get(local_id, null)
