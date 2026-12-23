extends Node

const DUSTYARD_SCENE := preload("res://scenes/maps/dustyard/dustyard.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const SupabaseServerReporterScript := preload("res://scripts/networking/supabase_server_reporter.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase46Test] Starting Phase 4.6 validation suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase46Test] ALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase46Test] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	# 1. Invalid server port rejection
	var err_zero := NetworkManager.host_room(0, 2, "P46-BAD", "Test", "127.0.0.1")
	_assert(err_zero != OK, "host_room(0) should fail")
	_assert(not NetworkManager.last_error.is_empty(), "host_room(0) should set last_error")

	var err_high := NetworkManager.host_room(70000, 2, "P46-BAD", "Test", "127.0.0.1")
	_assert(err_high != OK, "host_room(70000) should fail")

	# 2. Valid host_room with server_name & public_address
	var ok_err := NetworkManager.host_room(7793, 4, "P46-ROOM", "VS-PUBLIC-TEST", "203.0.113.10")
	_assert(ok_err == OK, "host_room(7793) should succeed (got %d)" % ok_err)
	_assert(str(NetworkManager.room_info.get("server_name", "")) == "VS-PUBLIC-TEST", "server_name should be stored in room_info")
	_assert(str(NetworkManager.room_info.get("host_ip", "")) == "203.0.113.10", "host_ip should be stored in room_info")
	_assert(str(NetworkManager.room_info.get("room_id", "")) == "P46-ROOM", "room_id should be P46-ROOM")

	# 3. SupabaseServerReporter client-safety
	GameStateManager.is_dedicated_server = false
	var reporter: Node = SupabaseServerReporterScript.new()
	add_child(reporter)
	await get_tree().process_frame
	_assert(not reporter.is_reporter_enabled(), "SupabaseServerReporter must be disabled when not dedicated server")
	_assert(not reporter.record_match_session("P46-ROOM", "arena_01", "Test", 4), "record_match_session must return false on client")
	reporter.queue_free()

	# 4. DUSTYARD 12 spawns + NavigationRegion3D + Phase 4.6 barriers
	var map_inst := DUSTYARD_SCENE.instantiate()
	add_child(map_inst)
	await get_tree().process_frame
	var spawn_count: int = map_inst._spawn_points.size()
	_assert(spawn_count == 12, "DUSTYARD should have 12 spawn points (found %d)" % spawn_count)
	var nav := map_inst.get_node_or_null("NavigationRegion3D")
	_assert(nav != null and nav.navigation_mesh != null, "DUSTYARD NavigationRegion3D must have navigation_mesh")
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/NorthLaneBarrier") != null, "NorthLaneBarrier should exist")
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/SouthLaneBarrier") != null, "SouthLaneBarrier should exist")

	# 5. Server-side fire-rate cooldown rejection
	var p := PLAYER_SCENE.instantiate()
	p.name = "0"
	p.peer_id = 0
	p.set_multiplayer_authority(1)
	add_child(p)
	await get_tree().process_frame
	var prev_ammo: int = p.weapon_controller.get_current_mag()
	p.server_request_fire(Vector3(0, 1.5, 0), Vector3(0, 0, -1), 0)
	var after_first: int = p.weapon_controller.get_current_mag()
	p.server_request_fire(Vector3(0, 1.5, 0), Vector3(0, 0, -1), 0)
	var after_second: int = p.weapon_controller.get_current_mag()
	_assert(after_first == prev_ammo - 1, "First server_request_fire should consume 1 ammo (%d -> %d)" % [prev_ammo, after_first])
	_assert(after_second == after_first, "Immediate second server_request_fire must be rejected by server cooldown (%d vs %d)" % [after_second, after_first])

	p.queue_free()
	map_inst.queue_free()
	await get_tree().process_frame

	# 6. Return to lobby & clean shutdown
	NetworkManager.host_return_to_lobby()
	_assert(not bool(NetworkManager.room_info.get("in_match", true)), "host_return_to_lobby should set in_match=false")
	NetworkManager.shutdown_server()
	_assert(not NetworkManager.is_online_match(), "shutdown_server should leave online match")
