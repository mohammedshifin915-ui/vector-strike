extends Node

const MatchmakingServiceScript := preload("res://scripts/matchmaking/matchmaking_service.gd")
const LOBBY_SCENE := preload("res://scenes/ui/lobby_menu.tscn")
const DUSTYARD_SCENE := preload("res://scenes/maps/dustyard/dustyard.tscn")

var _failures: Array[String] = []
var _rooms: Array = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase410Test] Starting Phase 4.10 Public Internet Multiplayer suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase410Test] ALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase410Test] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	# 1. Public endpoint validation
	_assert(NetworkProtocol.is_valid_public_endpoint("203.0.113.10"), "Public IPv4 should be valid")
	_assert(NetworkProtocol.is_valid_public_endpoint("play.vectorstrike.example"), "Public hostname should be valid")

	# 2. Invalid public endpoints rejected
	for bad: String in ["", "127.0.0.1", "0.0.0.0", "192.168.1.42", "10.0.0.8", "172.16.0.1", "172.31.255.1", "localhost", "bad host"]:
		_assert(not NetworkProtocol.is_valid_public_endpoint(bad), "Invalid/private endpoint '%s' must be rejected" % bad)

	# 3 & 4 & 5 & 7. Server registration, heartbeat, room discovery, server restart
	var mm := MatchmakingServiceScript.new()
	mm.use_local_registry = true
	add_child(mm)
	mm.rooms_listed.connect(func(r: Array) -> void: _rooms = r)

	var reg := mm.local_register_room({
		"join_code": "PUB-01",
		"server_name": "Public VPS EU",
		"server_endpoint": "203.0.113.10",
		"udp_port": 7777,
		"current_players": 0,
		"max_players": 4,
		"status": "waiting",
	})
	_assert(bool(reg.get("ok", false)), "Public server registration should succeed")

	_assert(mm.local_update_heartbeat("PUB-01", 4, "waiting"), "Heartbeat update to full capacity should succeed")
	_rooms = []
	mm.fetch_available_rooms()
	_assert(_rooms.is_empty(), "Full room must not appear in discovery list")

	_assert(mm.local_update_heartbeat("PUB-01", 2, "waiting"), "Heartbeat update back to 2/4 should succeed")
	_rooms = []
	mm.fetch_available_rooms()
	_assert(_rooms.size() == 1, "Room with 2/4 should appear in discovery list")

	# Server restart: close then re-register same join_code
	_assert(mm.local_close_room("PUB-01"), "close_room should succeed")
	var restart_reg := mm.local_register_room({
		"join_code": "PUB-01",
		"server_name": "Public VPS EU",
		"server_endpoint": "203.0.113.10",
		"udp_port": 7777,
		"current_players": 0,
		"max_players": 4,
		"status": "waiting",
	})
	_assert(bool(restart_reg.get("ok", false)), "Re-registering closed room after restart should succeed without duplicate")

	# 6 & 8. Connection failure & LobbyMenu recovery
	var lobby := LOBBY_SCENE.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	lobby.find_join_button.disabled = true
	lobby._on_connection_state_changed(NetworkManager.ConnectionState.ERROR, "Connection timed out.")
	_assert(not lobby.find_join_button.disabled, "find_join_button must re-enable on ERROR")
	_assert(lobby.refresh_rooms_button.text == "RETRY", "refresh_rooms_button must show RETRY on ERROR")
	_assert(lobby.status_label.text.contains("Connection timed out"), "StatusLabel must show connection error")
	lobby.queue_free()

	# 9. DUSTYARD NorthSpawnCover & SouthSpawnCover + 12 spawns
	var map_inst := DUSTYARD_SCENE.instantiate()
	add_child(map_inst)
	await get_tree().process_frame
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/NorthSpawnCover") != null, "NorthSpawnCover must exist")
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/SouthSpawnCover") != null, "SouthSpawnCover must exist")
	_assert(map_inst._spawn_points.size() == 12, "DUSTYARD must preserve 12 spawn points")
	map_inst.queue_free()
	await get_tree().process_frame
