extends Node
## Manages local player identity metadata and active match player registry.

signal local_profile_updated(profile: Dictionary)
signal character_loadout_updated(loadout: Dictionary)
signal player_registered(peer_id: int, player_node: Node)
signal player_unregistered(peer_id: int)
signal gunfire_detected(shooter_peer_id: int, world_pos: Vector3, team_id: int)

const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const CosmeticRegistryScript := preload("res://scripts/characters/cosmetic_registry.gd")
const DEFAULT_DISPLAY_NAME := "Guest Pilot"
const MAX_NAME_LENGTH := 16

var local_profile: Dictionary = {
	"player_id": "",
	"username": "pilot_guest",
	"display_name": "Guest Pilot",
	"avatar_url": "",
	"is_authenticated": false,
}

var character_loadout: Dictionary = {
	"character_id": "op_vanguard_m",
	"outfit_id": "outfit_default",
	"head": "helmet_tactical",
	"face": "none",
	"back": "none",
	"vest": "vest_plate",
}

var _active_players: Dictionary = {} # peer_id (int) -> Node


func _ready() -> void:
	load_character_loadout()
	load_display_name()


static func sanitize_display_name(raw_name: String) -> String:
	var buf := ""
	for i in range(raw_name.length()):
		var code := raw_name.unicode_at(i)
		if code >= 32 and code != 127:
			buf += raw_name[i]
	var clean := buf.strip_edges()
	while clean.contains("  "):
		clean = clean.replace("  ", " ")
	clean = clean.substr(0, MAX_NAME_LENGTH).strip_edges()
	if clean.is_empty():
		return DEFAULT_DISPLAY_NAME
	return clean


func load_display_name() -> String:
	var saved := str(ConfigManager.get_value("player", "display_name", DEFAULT_DISPLAY_NAME))
	var clean := sanitize_display_name(saved)
	local_profile["display_name"] = clean
	return clean


func get_display_name() -> String:
	return sanitize_display_name(str(local_profile.get("display_name", DEFAULT_DISPLAY_NAME)))


func set_display_name(raw_name: String, persist: bool = true) -> String:
	var clean := sanitize_display_name(raw_name)
	local_profile["display_name"] = clean
	if persist:
		ConfigManager.set_value("player", "display_name", clean)
	local_profile_updated.emit(local_profile)
	return clean


func load_character_loadout() -> Dictionary:
	var raw := {
		"character_id": ConfigManager.get_value("character", "character_id", "op_vanguard_m"),
		"outfit_id": ConfigManager.get_value("character", "outfit_id", "outfit_default"),
		"head": ConfigManager.get_value("character", "head", "helmet_tactical"),
		"face": ConfigManager.get_value("character", "face", "none"),
		"back": ConfigManager.get_value("character", "back", "none"),
		"vest": ConfigManager.get_value("character", "vest", "vest_plate"),
	}
	character_loadout = CosmeticRegistryScript.sanitize_loadout(raw)
	return character_loadout.duplicate()


func set_character_loadout(cfg: Dictionary, persist: bool = true) -> Dictionary:
	character_loadout = CosmeticRegistryScript.sanitize_loadout(cfg)
	if persist:
		for k: String in character_loadout.keys():
			ConfigManager.set_value("character", k, character_loadout[k])
	character_loadout_updated.emit(character_loadout.duplicate())
	return character_loadout.duplicate()


func get_character_loadout() -> Dictionary:
	return character_loadout.duplicate()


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
