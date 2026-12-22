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


func unregister_player(peer_id: int, expected_node: Node = null) -> void:
	if not _active_players.has(peer_id):
		return
	# Prevent an outgoing scene's Player._exit_tree() from erasing a newly spawned Player with the same peer_id.
	if expected_node != null and _active_players[peer_id] != expected_node:
		return
	_active_players.erase(peer_id)
	player_unregistered.emit(peer_id)


func clear_active_players() -> void:
	_active_players.clear()


func get_player(peer_id: int) -> Node:
	var node: Variant = _active_players.get(peer_id, null)
	if node != null and not is_instance_valid(node):
		_active_players.erase(peer_id)
		return null
	return node


func get_all_players() -> Array:
	var valid: Array = []
	for pid in _active_players.keys():
		var p: Variant = _active_players[pid]
		if is_instance_valid(p):
			valid.append(p)
		else:
			_active_players.erase(pid)
	return valid


func get_local_player() -> Node:
	var local_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	return get_player(local_id)
