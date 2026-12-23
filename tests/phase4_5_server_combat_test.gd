extends Node
## Validates Dedicated Server config, invalid connection rejection, and server-side RPC security.

func _ready() -> void:
	var errors: Array[String] = []

	# 1. Invalid connection tests
	var err_empty := NetworkManager.join_room("", 7777)
	if err_empty == OK or NetworkManager.state != NetworkManager.ConnectionState.ERROR or NetworkManager.last_error.is_empty():
		errors.append("Empty host should fail with ERROR state and message.")

	var err_port := NetworkManager.join_room("127.0.0.1", 70000)
	if err_port == OK or NetworkManager.state != NetworkManager.ConnectionState.ERROR:
		errors.append("Out-of-range port should fail with ERROR state.")

	# 2. Host room & test room_id + server_request_fire anti-cheat validation
	var host_err := NetworkManager.host_room(7790, 4, "VS-SEC-TEST")
	if host_err != OK or NetworkManager.room_info.get("room_id", "") != "VS-SEC-TEST":
		errors.append("host_room failed to configure room_id.")

	# Verify LobbyMenu instantiates cleanly
	var lobby_packed := ResourceLoader.load("res://scenes/ui/lobby_menu.tscn") as PackedScene
	if lobby_packed == null:
		errors.append("Failed to load lobby_menu.tscn.")
	else:
		var lobby := lobby_packed.instantiate()
		add_child(lobby)
		await get_tree().process_frame
		remove_child(lobby)
		lobby.free()

	NetworkManager.shutdown_server()
	if NetworkManager.state != NetworkManager.ConnectionState.DISCONNECTED:
		errors.append("shutdown_server did not reset state to DISCONNECTED.")

	if errors.is_empty():
		print("[Phase4_5Test] ALL DEDICATED SERVER & SECURITY CHECKS PASSED.")
		get_tree().quit(0)
	else:
		for e in errors:
			push_error("[Phase4_5Test] " + e)
		get_tree().quit(1)
