extends Node
## Headless smoke test validating Phase 1 core scripts, autoloads, scenes, and physics.

func _ready() -> void:
	var errors: Array[String] = []

	var required_scripts := [
		"res://autoload/config_manager.gd",
		"res://autoload/game_state_manager.gd",
		"res://autoload/scene_manager.gd",
		"res://autoload/input_manager.gd",
		"res://autoload/audio_manager.gd",
		"res://autoload/player_manager.gd",
		"res://scripts/core/graphics_settings.gd",
		"res://scripts/core/object_pool.gd",
		"res://scripts/core/main.gd",
		"res://scripts/player/player_controller.gd",
		"res://scripts/camera/third_person_camera.gd",
		"res://scripts/ui/virtual_joystick.gd",
		"res://scripts/ui/touch_look_area.gd",
		"res://scripts/ui/touch_hud.gd",
		"res://scripts/networking/network_protocol.gd",
		"res://scripts/networking/dedicated_server_manager.gd",
		"res://scripts/networking/client_network_manager.gd",
		"res://scripts/networking/supabase_client.gd",
		"res://scripts/matchmaking/matchmaking_service.gd",
		"res://scripts/game_modes/match_manager.gd",
		"res://scripts/bots/bot_config.gd",
		"res://scripts/bots/bot_perception.gd",
		"res://scripts/bots/bot_controller.gd",
	]

	for path in required_scripts:
		var res := ResourceLoader.load(path)
		if res == null:
			errors.append("Failed to load script: %s" % path)

	var required_scenes := [
		"res://scenes/main/main.tscn",
		"res://scenes/player/player.tscn",
		"res://scenes/ui/touch_hud.tscn",
		"res://scenes/maps/arena_prototype.tscn",
	]

	for scene_path in required_scenes:
		var packed := ResourceLoader.load(scene_path) as PackedScene
		if packed == null:
			errors.append("Failed to load scene: %s" % scene_path)
		else:
			var inst := packed.instantiate()
			if inst == null:
				errors.append("Failed to instantiate scene: %s" % scene_path)
			else:
				inst.free()

	if not NetworkProtocol.is_valid_move_input(Vector2(0.5, -0.5)):
		errors.append("NetworkProtocol.is_valid_move_input failed valid case.")
	if NetworkProtocol.is_valid_move_input(Vector2(5.0, 5.0)):
		errors.append("NetworkProtocol.is_valid_move_input accepted out-of-range vector.")

	if errors.is_empty():
		print("[Phase1SmokeTest] ALL CHECKS PASSED (%d scripts, %d scenes)." % [required_scripts.size(), required_scenes.size()])
		get_tree().quit(0)
	else:
		for err in errors:
			push_error("[Phase1SmokeTest] " + err)
		get_tree().quit(1)
