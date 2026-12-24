extends Node
## Main entry point routing between dedicated server mode and Android/Desktop client.

const ARENA_SCENE_PATH := "res://scenes/maps/dustyard/dustyard.tscn"
const SPLASH_SCENE_PATH := "res://scenes/ui/splash_screen.tscn"
const MAIN_MENU_SCENE_PATH := "res://scenes/ui/main_menu.tscn"
const SupabaseServerReporterScript := preload("res://scripts/networking/supabase_server_reporter.gd")

var _server_reporter: Node


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		_boot_dedicated_server()
	else:
		_boot_client()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and GameStateManager.is_dedicated_server:
		NetworkManager.shutdown_server()
		get_tree().quit(0)


func _boot_dedicated_server() -> void:
	var port := _parse_int_arg("--port=", int(ConfigManager.get_value("network", "default_server_port", NetworkProtocol.DEFAULT_PORT)))
	var max_players := _parse_int_arg("--max-players=", NetworkProtocol.MAX_CLIENTS)
	var room_id := _parse_str_arg("--room-id=", "VS-PUBLIC-01")
	var server_name := _parse_str_arg("--server-name=", "VECTOR STRIKE ARENA")
	var public_address := _parse_str_arg("--public-address=", "127.0.0.1")

	if port < 1 or port > 65535:
		push_error("[DedicatedServer] Invalid --port=%d (must be 1..65535)." % port)
		get_tree().quit(1)
		return

	_server_reporter = SupabaseServerReporterScript.new()
	_server_reporter.name = "SupabaseServerReporter"
	add_child(_server_reporter)
	NetworkManager.set_server_reporter(_server_reporter)

	var err := NetworkManager.host_room(port, max_players, room_id, server_name, public_address)
	if err == OK:
		NetworkManager.room_info["in_match"] = true
		GameStateManager.transition_to(GameStateManager.State.PLAYING_ONLINE)
		print("[DedicatedServer] READY | name='%s' addr=%s port=%d room=%s max_players=%d map=%s" % [
			server_name, public_address, port, room_id, max_players, ARENA_SCENE_PATH
		])
		await get_tree().process_frame
		await SceneManager.change_scene(ARENA_SCENE_PATH)
	else:
		push_error("[DedicatedServer] Fatal: failed to bind UDP port %d (%s)." % [port, error_string(err)])
		get_tree().quit(1)


func _boot_client() -> void:
	await get_tree().process_frame
	if not GameStateManager.splash_shown:
		GameStateManager.transition_to(GameStateManager.State.BOOT)
		await SceneManager.change_scene(SPLASH_SCENE_PATH)
	else:
		GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
		await SceneManager.change_scene(MAIN_MENU_SCENE_PATH)


func _parse_int_arg(prefix: String, fallback: int) -> int:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			var val := arg.trim_prefix(prefix)
			if val.is_valid_int():
				return int(val)
	return fallback


func _parse_str_arg(prefix: String, fallback: String) -> String:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback
