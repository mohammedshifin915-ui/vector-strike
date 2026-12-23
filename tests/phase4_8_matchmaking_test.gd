extends Node

const MatchmakingServiceScript := preload("res://scripts/matchmaking/matchmaking_service.gd")
const LOBBY_SCENE := preload("res://scenes/ui/lobby_menu.tscn")
const DUSTYARD_SCENE := preload("res://scenes/maps/dustyard/dustyard.tscn")

const TEST_PORT := 7801

var _failures: Array[String] = []
var _last_lookup_ok: Dictionary = {}
var _last_lookup_err: String = ""
var _last_rooms: Array = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase48Test] Starting Phase 4.8 Online Matchmaking & Room Discovery suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase48Test] ALL 10 MATCHMAKING CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase48Test] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	var mm := MatchmakingServiceScript.new()
	mm.use_local_registry = true
	add_child(mm)
	mm.room_lookup_succeeded.connect(func(d: Dictionary) -> void: _last_lookup_ok = d)
	mm.room_lookup_failed.connect(func(r: String) -> void: _last_lookup_err = r)
	mm.rooms_listed.connect(func(rooms: Array) -> void: _last_rooms = rooms)

	# 1. Room registration
	var reg := mm.local_register_room({
		"join_code": "P48-01",
		"server_name": "VS Public EU",
		"server_endpoint": "127.0.0.1",
		"udp_port": TEST_PORT,
		"current_players": 1,
		"max_players": 4,
		"status": "waiting",
	})
	_assert(bool(reg.get("ok", false)), "Room registration should succeed")

	# 2. Room lookup
	_last_lookup_ok = {}
	_last_lookup_err = ""
	mm.lookup_room_by_id("P48-01")
	_assert(str(_last_lookup_ok.get("join_code", "")) == "P48-01", "Room lookup should return P48-01")
	_assert(int(_last_lookup_ok.get("udp_port", 0)) == TEST_PORT, "Room lookup should return TEST_PORT")

	# 3. Invalid Room ID
	_last_lookup_ok = {}
	_last_lookup_err = ""
	mm.lookup_room_by_id("NO-SUCH-ROOM")
	_assert(_last_lookup_ok.is_empty() and _last_lookup_err.contains("not found"), "Invalid Room ID should fail with not found")

	# 4. Duplicate Room ID
	var dup := mm.local_register_room({
		"join_code": "P48-01",
		"server_endpoint": "127.0.0.1",
		"udp_port": TEST_PORT,
	})
	_assert(not bool(dup.get("ok", true)) and str(dup.get("error", "")).contains("Duplicate"), "Duplicate Room ID must be rejected")

	# 5. Full room
	mm.local_register_room({
		"join_code": "P48-FULL",
		"server_endpoint": "127.0.0.1",
		"udp_port": TEST_PORT,
		"current_players": 4,
		"max_players": 4,
		"status": "waiting",
	})
	_last_lookup_err = ""
	mm.lookup_room_by_id("P48-FULL")
	_assert(_last_lookup_err.contains("full"), "Full room must be rejected")

	# 6. Closed room
	mm.local_register_room({
		"join_code": "P48-CLOSED",
		"server_endpoint": "127.0.0.1",
		"udp_port": TEST_PORT,
		"status": "closed",
	})
	_last_lookup_err = ""
	mm.lookup_room_by_id("P48-CLOSED")
	_assert(_last_lookup_err.contains("closed"), "Closed room must be rejected")

	# 7. Expired room
	mm.local_register_room({
		"join_code": "P48-EXP",
		"server_endpoint": "127.0.0.1",
		"udp_port": TEST_PORT,
		"status": "waiting",
		"last_heartbeat_unix": Time.get_unix_time_from_system() - 200.0,
	})
	_last_lookup_err = ""
	mm.lookup_room_by_id("P48-EXP")
	_assert(_last_lookup_err.contains("expired"), "Expired room must be rejected")

	# 8. Server heartbeat revives heartbeat & updates player count
	_assert(mm.local_update_heartbeat("P48-EXP", 2, "waiting"), "Heartbeat update should succeed")
	_last_lookup_ok = {}
	mm.lookup_room_by_id("P48-EXP")
	_assert(str(_last_lookup_ok.get("join_code", "")) == "P48-EXP", "Fresh heartbeat should make room valid again")

	# Room browser excludes full/closed/expired
	_last_rooms = []
	mm.fetch_available_rooms()
	_assert(_last_rooms.size() == 2, "Room browser should return only 2 joinable rooms (found %d)" % _last_rooms.size())

	# 9. Room cleanup
	_assert(mm.local_close_room("P48-EXP"), "close_room should succeed")
	_last_rooms = []
	mm.fetch_available_rooms()
	_assert(_last_rooms.size() == 1, "After close_room, only 1 joinable room should remain")

	# 10. ENet connection after successful lookup (client joins local ENet host using looked-up endpoint & port)
	var exe := OS.get_executable_path()
	var srv_pid := OS.create_process(exe, PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"res://tests/mp_peer_driver.tscn", "--", "--role=server", "--port=" + str(TEST_PORT)
	]), false)
	await get_tree().create_timer(1.0).timeout

	_last_lookup_ok = {}
	mm.lookup_room_by_id("P48-01")
	var join_err: int = NetworkManager.join_room(
		str(_last_lookup_ok.get("server_endpoint", "")),
		int(_last_lookup_ok.get("udp_port", TEST_PORT)),
		"VS-TEST"
	)
	_assert(join_err == OK, "ENet join_room after lookup should succeed")
	var deadline := Time.get_ticks_msec() + 5000
	while NetworkManager.state != NetworkManager.ConnectionState.CONNECTED and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_assert(NetworkManager.state == NetworkManager.ConnectionState.CONNECTED, "Client must reach CONNECTED state via looked-up endpoint")
	await NetworkManager.leave_match()
	if OS.is_process_running(srv_pid):
		OS.kill(srv_pid)

	# LobbyMenu Online Rooms UI check + DUSTYARD CentralCrossBarrier check
	var lobby := LOBBY_SCENE.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	_assert(lobby.find_join_button != null and lobby.online_rooms_list != null and lobby.refresh_rooms_button != null, "LobbyMenu Online Rooms UI nodes must exist")
	lobby.queue_free()

	var map_inst := DUSTYARD_SCENE.instantiate()
	add_child(map_inst)
	await get_tree().process_frame
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/CentralCrossBarrier") != null, "CentralCrossBarrier must exist in DUSTYARD")
	map_inst.queue_free()
	await get_tree().process_frame
