extends Node
## Phase 5.28 Multi-Process ENet Online Match Play Again / Restart Test.

const PORT := 7805
const TIMEOUT_SEC := 36.0

var _role: String = "orchestrator"
var _port: int = PORT
var _watchdog: float = 0.0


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
		push_error("[Phase528PlayAgain:%s] TIMEOUT" % _role)
		get_tree().quit(2)


func _run_role() -> void:
	await get_tree().process_frame
	match _role:
		"orchestrator":
			await _run_orchestrator()
		"server":
			await _run_server()
		"client1":
			await _run_client(1, false)
		"client2":
			await _run_client(2, true)
		_:
			push_error("[Phase528PlayAgain] Unknown role: %s" % _role)
			get_tree().quit(1)


func _spawn_child(role_name: String) -> int:
	var exe := OS.get_executable_path()
	var args := PackedStringArray([
		"--headless",
		"--path",
		ProjectSettings.globalize_path("res://"),
		"res://tests/phase5_28_play_again_test.tscn",
		"--",
		"--role=" + role_name,
		"--port=" + str(_port),
	])
	return OS.create_process(exe, args, false)


func _run_orchestrator() -> void:
	print("[Phase528PlayAgain] Starting multi-process Play Again test...")
	var srv_pid := _spawn_child("server")
	await get_tree().create_timer(0.8).timeout
	var c1_pid := _spawn_child("client1")
	var c2_pid := _spawn_child("client2")

	var deadline := Time.get_ticks_msec() + 38000
	while OS.is_process_running(srv_pid) or OS.is_process_running(c1_pid) or OS.is_process_running(c2_pid):
		if Time.get_ticks_msec() > deadline:
			for p: int in [srv_pid, c1_pid, c2_pid]:
				if OS.is_process_running(p):
					OS.kill(p)
			push_error("[Phase528PlayAgain] Orchestrator timed out.")
			get_tree().quit(1)
			return
		await get_tree().create_timer(0.25).timeout

	var srv_exit := OS.get_process_exit_code(srv_pid)
	var c1_exit := OS.get_process_exit_code(c1_pid)
	var c2_exit := OS.get_process_exit_code(c2_pid)
	print("[Phase528PlayAgain] Exits: server=%d client1=%d client2=%d" % [srv_exit, c1_exit, c2_exit])
	if srv_exit != 0 or c1_exit != 0 or c2_exit != 0:
		push_error("[Phase528PlayAgain] Failed: server=%d client1=%d client2=%d" % [srv_exit, c1_exit, c2_exit])
		get_tree().quit(1)
		return

	print("PHASE5_28_PLAY_AGAIN_TEST: ALL PASS")
	get_tree().quit(0)


func _wait_for_players(expected_count: int, max_sec: float = 10.0) -> bool:
	var t := 0.0
	while t < max_sec:
		var players := PlayerManager.get_all_players()
		if players.size() == expected_count and get_tree().current_scene != null and get_tree().current_scene.has_node("MatchManager"):
			return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false


func _run_server() -> void:
	GameStateManager.is_dedicated_server = false
	var err: int = NetworkManager.host_room(_port, 4, "P528-PA", "P528 Host", "127.0.0.1", "arena_01")
	if err != OK:
		get_tree().quit(1)
		return

	# Wait for both clients to join
	var t := 0.0
	while NetworkManager.room_players.size() < 3 and t < 12.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	if NetworkManager.room_players.size() < 3:
		push_error("[Phase528PlayAgain:server] Clients did not join")
		get_tree().quit(1)
		return

	# Start initial match
	print("[Phase528PlayAgain:server] Starting initial match...")
	if not NetworkManager.host_start_match(true):
		push_error("[Phase528PlayAgain:server] Initial host_start_match failed")
		get_tree().quit(1)
		return

	if not await _wait_for_players(3, 10.0):
		push_error("[Phase528PlayAgain:server] Initial match did not spawn 3 players (got %d)" % PlayerManager.get_all_players().size())
		get_tree().quit(1)
		return

	# End match -> POST_MATCH
	print("[Phase528PlayAgain:server] Ending match -> POST_MATCH...")
	var mm := get_tree().current_scene.get_node_or_null("MatchManager") as MatchManager
	mm.end_match()
	await get_tree().create_timer(0.3).timeout

	# Restart #1 + rapid duplicate restart attempt (must not crash or duplicate)
	print("[Phase528PlayAgain:server] Calling host_restart_match() x2...")
	NetworkManager.host_restart_match()
	NetworkManager.host_restart_match()
	await get_tree().create_timer(0.4).timeout
	if not await _wait_for_players(3, 10.0):
		push_error("[Phase528PlayAgain:server] Restart #1 did not spawn 3 players (got %d)" % PlayerManager.get_all_players().size())
		get_tree().quit(1)
		return
	print("[Phase528PlayAgain:server] Restart #1 OK (3 players)")

	# Wait for client2 to disconnect, then do Restart #2 & #3 with remaining client1
	t = 0.0
	while NetworkManager.room_players.size() > 2 and t < 8.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1

	for cycle in [2, 3]:
		mm = get_tree().current_scene.get_node_or_null("MatchManager") as MatchManager
		if mm != null:
			mm.end_match()
		await get_tree().create_timer(0.25).timeout
		NetworkManager.host_restart_match()
		await get_tree().create_timer(0.4).timeout
		if not await _wait_for_players(2, 10.0):
			push_error("[Phase528PlayAgain:server] Restart #%d did not spawn 2 players (got %d)" % [cycle, PlayerManager.get_all_players().size()])
			get_tree().quit(1)
			return

	await get_tree().create_timer(0.4).timeout
	await get_tree().create_timer(0.8).timeout
	NetworkManager.disconnect_from_match()
	get_tree().quit(0)


func _run_client(idx: int, leave_after_first_restart: bool) -> void:
	GameStateManager.is_dedicated_server = false
	PlayerManager.set_display_name("Client%d" % idx, false)
	var err: int = NetworkManager.join_room("127.0.0.1", _port, "P528-PA")
	if err != OK:
		get_tree().quit(1)
		return

	# Wait for initial match + 3 players
	if not await _wait_for_players(3, 12.0):
		push_error("[Phase528PlayAgain:client%d] Initial match spawn failed" % idx)
		get_tree().quit(1)
		return

	# Wait for Restart #1 (scene reload)
	var old_scene := get_tree().current_scene
	var t := 0.0
	while get_tree().current_scene == old_scene and t < 12.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	if not await _wait_for_players(3, 10.0):
		push_error("[Phase528PlayAgain:client%d] Restart #1 spawn failed (got %d)" % [idx, PlayerManager.get_all_players().size()])
		get_tree().quit(1)
		return

	if leave_after_first_restart:
		await get_tree().create_timer(0.8).timeout
		await NetworkManager.leave_match()
		get_tree().quit(0)
		return

	# Wait for Restart #2 and Restart #3
	for cycle in [2, 3]:
		old_scene = get_tree().current_scene
		t = 0.0
		while get_tree().current_scene == old_scene and t < 12.0:
			await get_tree().create_timer(0.1).timeout
			t += 0.1
		if not await _wait_for_players(2, 10.0):
			push_error("[Phase528PlayAgain:client%d] Restart #%d spawn failed (got %d)" % [idx, cycle, PlayerManager.get_all_players().size()])
			get_tree().quit(1)
			return

	await get_tree().create_timer(0.8).timeout
	NetworkManager.disconnect_from_match()
	get_tree().quit(0)
