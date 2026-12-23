extends Node

const LOBBY_SCENE := preload("res://scenes/ui/lobby_menu.tscn")
const DUSTYARD_SCENE := preload("res://scenes/maps/dustyard/dustyard.tscn")

var _failures: Array[String] = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase47ATest] Starting Phase 4.7A Room UX & LAN Join test suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase47ATest] ALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase47ATest] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	GameStateManager.is_dedicated_server = false

	# 1. LAN IP helper
	var lan_ip := NetworkManager.get_local_lan_ip()
	_assert(not lan_ip.is_empty(), "get_local_lan_ip() must return non-empty IP")

	# 2. Join input validation
	_assert(NetworkManager.join_room("", 7777, "") == ERR_INVALID_PARAMETER, "Empty host IP should fail")
	_assert(NetworkManager.last_error.contains("empty"), "Empty host IP should set descriptive last_error")
	_assert(NetworkManager.join_room("192.168.1. 5", 7777, "") == ERR_INVALID_PARAMETER, "Host IP with spaces should fail")
	_assert(NetworkManager.join_room("127.0.0.1", 0, "") == ERR_INVALID_PARAMETER, "Port 0 should fail")
	_assert(NetworkManager.join_room("127.0.0.1", 7777, "BAD ID") == ERR_INVALID_PARAMETER, "Room ID with spaces should fail")

	# 3. LobbyMenu UI & Create Room workflow
	var lobby := LOBBY_SCENE.instantiate()
	add_child(lobby)
	await get_tree().process_frame

	_assert(lobby.player_name_input != null, "player_name_input must exist")
	_assert(lobby.copy_room_id_button != null, "copy_room_id_button must exist")
	_assert(lobby.capacity_option.item_count == 3, "CapacityOption should have 2, 4, 8 options")
	_assert(lobby.host_ip_input.text.is_empty(), "HostInput must default to empty, not 127.0.0.1")
	_assert(lobby.host_ip_input.placeholder_text == "Enter Host LAN IP", "HostInput placeholder must be 'Enter Host LAN IP'")
	_assert(lobby.guide_label.text.contains("Host phone's LAN IP"), "GuideLabel must explain entering Host phone's LAN IP")

	NetworkManager.disconnect_from_match()
	lobby._on_join_pressed()
	_assert(lobby.status_label.text.contains("Host phone's LAN IP"), "Empty HostInput must show clear LAN IP error")
	_assert(NetworkManager.state == NetworkManager.ConnectionState.DISCONNECTED, "Empty HostInput must not start connection")

	lobby.player_name_input.text = "AlphaTester"
	lobby._on_player_name_changed("AlphaTester")
	_assert(str(PlayerManager.local_profile.get("display_name", "")) == "AlphaTester", "Player name should update PlayerManager")

	lobby.port_input.text = "7795"
	lobby.room_code_input.text = ""
	lobby._on_create_pressed()
	await get_tree().process_frame

	var rid := str(NetworkManager.room_info.get("room_id", ""))
	_assert(rid.begins_with("VS-"), "Auto-generated Room ID should start with VS- (got %s)" % rid)
	_assert(lobby.room_code_input.text == rid, "RoomCodeInput should display generated Room ID")
	_assert(not lobby.copy_room_id_button.disabled, "Copy Room ID button should be enabled after creation")
	_assert(lobby.room_id_label.text.contains(rid) and lobby.room_id_label.text.contains("7795"), "RoomInfoLabel should show Room ID and port")

	# 4. Ready-gating enforcement
	NetworkManager.room_players[2] = {"name": "BetaTester", "ready": false, "team_id": 2}
	lobby._refresh_ui()
	_assert(not NetworkManager.are_all_players_ready(), "are_all_players_ready() must be false when peer 2 is WAITING")
	_assert(lobby.start_button.disabled, "StartButton must be disabled when peer 2 is WAITING")
	_assert(not NetworkManager.host_start_match(), "host_start_match() must return false when peer 2 is WAITING")

	NetworkManager.room_players[2]["ready"] = true
	lobby._refresh_ui()
	_assert(NetworkManager.are_all_players_ready(), "are_all_players_ready() must be true when all peers are READY")
	_assert(not lobby.start_button.disabled, "StartButton must be enabled when all peers are READY")

	NetworkManager.disconnect_from_match()
	lobby.queue_free()
	await get_tree().process_frame

	# 5. DUSTYARD Phase 4.7A symmetric lane cover
	var map_inst := DUSTYARD_SCENE.instantiate()
	add_child(map_inst)
	await get_tree().process_frame
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/NorthLaneCoverCrate") != null, "NorthLaneCoverCrate must exist")
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/SouthLaneCoverCrate") != null, "SouthLaneCoverCrate must exist")
	map_inst.queue_free()
	await get_tree().process_frame
