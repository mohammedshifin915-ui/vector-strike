extends Node
## Phase 4.7B Multi-Process ENet Disconnect & Leave Integration Test.
## Run directly as orchestrator: godot --headless --path . res://tests/phase4_7b_disconnect_test.tscn

const PORT := 7799
const TIMEOUT_SEC := 28.0

var _role: String = "orchestrator"
var _port: int = PORT
var _watchdog: float = 0.0
var _host_closed_reason: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.trim_prefix("--role=")
		elif arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
	call_deferred("_run_role")


func _process(delta: float) -> void:
	if _role == "orchestrator":
		return
	_watchdog += delta
	if _watchdog > TIMEOUT_SEC:
		push_error("[Phase47B:%s] TIMEOUT" % _role)
		get_tree().quit(2)


func _run_role() -> void:
	await get_tree().process_frame
	match _role:
		"orchestrator":
			await _run_orchestrator()
		"server":
			await _run_server()
		"client1":
			await _run_client1()
		"client2":
			await _run_client2()
		"client2_rejoin":
			await _run_client2_rejoin()
		"client_abrupt":
			await _run_client_abrupt()
		_:
			push_error("[Phase47B] Unknown role: %s" % _role)
			get_tree().quit(1)


func _spawn_child(role_name: String) -> int:
	var exe := OS.get_executable_path()
	var args := PackedStringArray([
		"--headless",
		"--path",
		ProjectSettings.globalize_path("res://"),
		"res://tests/phase4_7b_disconnect_test.tscn",
		"--",
		"--role=" + role_name,
		"--port=" + str(_port),
	])
	return OS.create_process(exe, args, false)


func _run_orchestrator() -> void:
	print("[Phase47B] Starting multi-process disconnect & leave test suite...")
	var srv_pid := _spawn_child("server")
	await get_tree().create_timer(0.8).timeout
	var c1_pid := _spawn_child("client1")
	var c2_pid := _spawn_child("client2")

	var deadline := Time.get_ticks_msec() + 30000
	while OS.is_process_running(srv_pid) or OS.is_process_running(c1_pid) or OS.is_process_running(c2_pid):
		if Time.get_ticks_msec() > deadline:
			for p: int in [srv_pid, c1_pid, c2_pid]:
				if OS.is_process_running(p):
					OS.kill(p)
			push_error("[Phase47B] Orchestrator timed out waiting for ENet processes.")
			get_tree().quit(1)
			return
		await get_tree().create_timer(0.25).timeout

	var srv_exit := OS.get_process_exit_code(srv_pid)
	var c1_exit := OS.get_process_exit_code(c1_pid)
	var c2_exit := OS.get_process_exit_code(c2_pid)
	print("[Phase47B] Exits: server=%d client1=%d client2=%d" % [srv_exit, c1_exit, c2_exit])
	if srv_exit != 0 or c1_exit != 0 or c2_exit != 0:
		push_error("[Phase47B] One or more ENet test processes failed.")
		get_tree().quit(1)
		return

	print("[Phase47B] ALL 10 DISCONNECT & LEAVE CHECKS PASSED")
	get_tree().quit(0)


func _run_server() -> void:
	GameStateManager.is_dedicated_server = false
	var err: int = NetworkManager.host_room(_port, 4, "P47B-TEST", "P47B Server", "127.0.0.1")
	if err != OK:
		get_tree().quit(1)
		return
	NetworkManager.set_local_ready(true)

	while NetworkManager.room_players.size() < 3:
		await get_tree().process_frame

	while not NetworkManager.are_all_players_ready():
		await get_tree().process_frame

	NetworkManager.host_start_match()
	await SceneManager.scene_changed
	await get_tree().process_frame

	# 1. Wait for host + 2 clients = 3 players spawned
	while PlayerManager.get_all_players().size() < 3:
		await get_tree().process_frame
	print("[Phase47B:Server] 3 players active in DUSTYARD.")

	# 2-6. Wait for client2 intentional leave -> room_players drops to 2 and PlayerManager drops to 2
	while NetworkManager.room_players.size() > 2 or PlayerManager.get_all_players().size() > 2:
		await get_tree().process_frame
	print("[Phase47B:Server] Intentional leave cleaned up (remaining=%d)." % NetworkManager.room_players.size())

	# 8. Spawn abrupt-disconnect client, wait for it to join & spawn, then wait for ENet unexpected disconnect cleanup
	var abrupt_pid := _spawn_child("client_abrupt")
	while NetworkManager.room_players.size() < 3 or PlayerManager.get_all_players().size() < 3:
		await get_tree().process_frame
	print("[Phase47B:Server] Abrupt client joined; waiting for OS kill + ENet peer_disconnected...")
	OS.kill(abrupt_pid)
	while NetworkManager.room_players.size() > 2 or PlayerManager.get_all_players().size() > 2:
		await get_tree().process_frame
	print("[Phase47B:Server] Unexpected disconnect cleaned up (remaining=%d)." % NetworkManager.room_players.size())

	# 9. Spawn reconnecting client2 -> verify 3 players without duplicates
	var rejoin_pid := _spawn_child("client2_rejoin")
	while NetworkManager.room_players.size() < 3 or PlayerManager.get_all_players().size() < 3:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	if PlayerManager.get_all_players().size() != 3:
		push_error("[Phase47B:Server] Duplicate or missing player after reconnect!")
		OS.kill(rejoin_pid)
		get_tree().quit(1)
		return
	print("[Phase47B:Server] Reconnect verified with 3 unique players.")

	# 10. Host leaves -> notify remaining clients cleanly
	await NetworkManager.leave_match()
	if OS.is_process_running(rejoin_pid):
		OS.kill(rejoin_pid)
	print("[Phase47B:Server] PASS")
	get_tree().quit(0)


func _run_client1() -> void:
	GameStateManager.is_dedicated_server = false
	NetworkManager.host_disconnected.connect(func(reason: String) -> void:
		_host_closed_reason = reason
	)
	var err: int = NetworkManager.join_room("127.0.0.1", _port, "P47B-TEST")
	if err != OK:
		get_tree().quit(1)
		return
	while NetworkManager.state != NetworkManager.ConnectionState.CONNECTED:
		await get_tree().process_frame
	NetworkManager.set_local_ready(true)

	await SceneManager.scene_changed
	await get_tree().process_frame
	while PlayerManager.get_all_players().size() < 3:
		await get_tree().process_frame

	# Wait for client2 to leave and verify count drops to 2 on client1 too
	while NetworkManager.room_players.size() > 2 or PlayerManager.get_all_players().size() > 2:
		await get_tree().process_frame

	# 7. Verify remaining player can still move and fire after departure
	var local_p := PlayerManager.get_local_player() as PlayerController
	if local_p == null:
		push_error("[Phase47B:Client1] Local player missing after peer departure!")
		get_tree().quit(1)
		return
	var start_pos := local_p.global_position
	InputManager.set_touch_move(Vector2(0.0, 1.0))
	for _i in range(10):
		await get_tree().physics_frame
	InputManager.set_touch_move(Vector2.ZERO)
	if local_p.global_position.distance_to(start_pos) < 0.05:
		push_error("[Phase47B:Client1] Remaining player could not move after peer left!")
		get_tree().quit(1)
		return
	var ammo_before: int = local_p.weapon_controller.get_current_mag()
	local_p.weapon_controller.try_fire(local_p, local_p.peer_id, local_p.global_position + Vector3(0, 1.4, 0), Vector3(0, 0, -1))
	if local_p.weapon_controller.get_current_mag() != ammo_before - 1:
		push_error("[Phase47B:Client1] Remaining player could not fire after peer left!")
		get_tree().quit(1)
		return

	# Wait for host disconnect notification (step 10)
	while _host_closed_reason.is_empty():
		await get_tree().process_frame
	if NetworkManager.is_online_match():
		push_error("[Phase47B:Client1] Client still marked online after host left!")
		get_tree().quit(1)
		return
	print("[Phase47B:Client1] PASS (host_closed_reason='%s')" % _host_closed_reason)
	get_tree().quit(0)


func _run_client2() -> void:
	GameStateManager.is_dedicated_server = false
	var err: int = NetworkManager.join_room("127.0.0.1", _port, "P47B-TEST")
	if err != OK:
		get_tree().quit(1)
		return
	while NetworkManager.state != NetworkManager.ConnectionState.CONNECTED:
		await get_tree().process_frame
	NetworkManager.set_local_ready(true)

	await SceneManager.scene_changed
	await get_tree().process_frame
	while PlayerManager.get_all_players().size() < 3:
		await get_tree().process_frame

	await get_tree().create_timer(0.3).timeout
	await NetworkManager.leave_match()
	print("[Phase47B:Client2] PASS")
	get_tree().quit(0)


func _run_client_abrupt() -> void:
	GameStateManager.is_dedicated_server = false
	var err: int = NetworkManager.join_room("127.0.0.1", _port, "P47B-TEST")
	if err != OK:
		get_tree().quit(1)
		return
	while NetworkManager.state != NetworkManager.ConnectionState.CONNECTED:
		await get_tree().process_frame
	await SceneManager.scene_changed
	# Stay alive until killed by server orchestrator
	while true:
		await get_tree().create_timer(1.0).timeout


func _run_client2_rejoin() -> void:
	GameStateManager.is_dedicated_server = false
	var err: int = NetworkManager.join_room("127.0.0.1", _port, "P47B-TEST")
	if err != OK:
		get_tree().quit(1)
		return
	while NetworkManager.state != NetworkManager.ConnectionState.CONNECTED:
		await get_tree().process_frame
	await SceneManager.scene_changed
	while true:
		await get_tree().create_timer(1.0).timeout
