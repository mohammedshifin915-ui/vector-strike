extends Node
## Main entry point routing between dedicated server mode and Android/Desktop client.

const ARENA_SCENE_PATH := "res://scenes/maps/dustyard/dustyard.tscn"

var _server_manager: DedicatedServerManager


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		_boot_dedicated_server()
	else:
		_boot_client()


func _boot_dedicated_server() -> void:
	_server_manager = DedicatedServerManager.new()
	_server_manager.name = "DedicatedServerManager"
	add_child(_server_manager)

	var port := _parse_server_port()
	var err := _server_manager.start_server(port)
	if err == OK:
		GameStateManager.transition_to(GameStateManager.State.PLAYING_ONLINE)
		await get_tree().process_frame
		await SceneManager.change_scene(ARENA_SCENE_PATH)
	else:
		push_error("Main: Dedicated server failed to start.")


func _boot_client() -> void:
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	await get_tree().process_frame
	await SceneManager.change_scene(ARENA_SCENE_PATH)


func _parse_server_port() -> int:
	var default_port := int(ConfigManager.get_value("network", "default_server_port", NetworkProtocol.DEFAULT_PORT))
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			return int(arg.trim_prefix("--port="))
	return default_port
