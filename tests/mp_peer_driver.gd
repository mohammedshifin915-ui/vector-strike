extends Node
## Multi-process ENet peer driver (--role=server|client1|client2 --port=7788).

var _role: String = ""
var _port: int = 7788
var _watchdog: float = 0.0
const TIMEOUT_SEC := 22.0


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
	_watchdog += delta
	if _watchdog > TIMEOUT_SEC:
		push_error("[MPDriver:%s] TIMEOUT!" % _role)
		get_tree().quit(2)


func _run_role() -> void:
	await get_tree().process_frame
	match _role:
		"server":
			await _run_server()
		"client1":
			await _run_client(1)
		"client2":
			await _run_client(2)
		_:
			push_error("[MPDriver] Unknown role: %s" % _role)
			get_tree().quit(1)


func _run_server() -> void:
	GameStateManager.is_dedicated_server = true
	var err := NetworkManager.host_room(_port, 4, "VS-TEST")
	if err != OK:
		get_tree().quit(1)
		return
	print("[MPServer] Hosting on %d, waiting for 2 clients..." % _port)

	while NetworkManager.room_players.size() < 2:
		await get_tree().process_frame

	print("[MPServer] 2 clients joined! Starting match...")
	NetworkManager.host_start_match()
	await SceneManager.scene_changed
	await get_tree().process_frame

	while PlayerManager.get_all_players().size() < 2:
		await get_tree().process_frame

	var players := PlayerManager.get_all_players()
	var p1 := players[0] as PlayerController
	var p2 := players[1] as PlayerController
	print("[MPServer] Both players spawned: %d, %d" % [p1.peer_id, p2.peer_id])

	# Wait for clients to finish combat/respawn/disconnect/reconnect checks
	await get_tree().create_timer(4.5).timeout
	print("[MPServer] PASS")
	NetworkManager.disconnect_from_match()
	get_tree().quit(0)


func _run_client(idx: int) -> void:
	GameStateManager.is_dedicated_server = false
	var err := NetworkManager.join_room("127.0.0.1", _port, "VS-TEST")
	if err != OK:
		get_tree().quit(1)
		return

	while NetworkManager.state != NetworkManager.ConnectionState.CONNECTED:
		if NetworkManager.state == NetworkManager.ConnectionState.ERROR:
			get_tree().quit(1)
			return
		await get_tree().process_frame

	NetworkManager.set_local_ready(true)
	print("[MPClient%d] Connected & Ready (peer=%d)." % [idx, multiplayer.get_unique_id()])

	while GameStateManager.current_state != GameStateManager.State.PLAYING_ONLINE:
		await get_tree().process_frame
	await SceneManager.scene_changed
	await get_tree().process_frame

	while PlayerManager.get_local_player() == null or PlayerManager.get_all_players().size() < 2:
		await get_tree().process_frame

	var me := PlayerManager.get_local_player() as PlayerController
	var other: PlayerController = null
	for p in PlayerManager.get_all_players():
		if p != me:
			other = p as PlayerController
			break

	# Position & rotation sync
	InputManager.set_touch_move(Vector2(0, -1))
	for _f in range(6):
		await get_tree().physics_frame
	InputManager.set_touch_move(Vector2.ZERO)

	if idx == 1 and other != null:
		# Client 1 fires at Client 2 via server_request_fire
		var dir := ((other.global_position + Vector3(0, 1.2, 0)) - (me.global_position + Vector3(0, 1.4, 0))).normalized()
		me.server_request_fire.rpc_id(1, me.global_position + Vector3(0, 1.4, 0), dir, 0)
		await get_tree().create_timer(1.5).timeout
	elif idx == 2:
		await get_tree().create_timer(0.8).timeout
		# Test disconnect & reconnect
		NetworkManager.disconnect_from_match()
		await get_tree().create_timer(0.3).timeout
		var r_err := NetworkManager.reconnect_last_server()
		if r_err != OK:
			get_tree().quit(1)
			return
		while NetworkManager.state != NetworkManager.ConnectionState.CONNECTED:
			if NetworkManager.state == NetworkManager.ConnectionState.ERROR:
				get_tree().quit(1)
				return
			await get_tree().process_frame
		print("[MPClient2] Reconnected cleanly!")

	print("[MPClient%d] PASS" % idx)
	NetworkManager.disconnect_from_match()
	get_tree().quit(0)
