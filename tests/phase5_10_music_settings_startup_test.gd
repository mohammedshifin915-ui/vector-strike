extends Node

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_10Test] FAIL: " + msg)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	call_deferred("_run")

func _run() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	GameStateManager.splash_shown = true

	# Re-init AudioManager & GraphicsSettings if launched in headless mode where _ready skipped
	if AudioManager.get_music_player() == null:
		AudioManager._init_buses()
		AudioManager._init_pools()
		AudioManager._apply_audio_settings()
		if not ConfigManager.config_changed.is_connected(AudioManager._on_config_changed):
			ConfigManager.config_changed.connect(AudioManager._on_config_changed)
		if not ConfigManager.config_loaded.is_connected(AudioManager._apply_audio_settings):
			ConfigManager.config_loaded.connect(AudioManager._apply_audio_settings)
		if not SceneManager.scene_changing.is_connected(AudioManager._on_scene_changing):
			SceneManager.scene_changing.connect(AudioManager._on_scene_changing)
		if not SceneManager.scene_changed.is_connected(AudioManager._on_scene_changed):
			SceneManager.scene_changed.connect(AudioManager._on_scene_changed)

	# 1. Verify MP3 asset exists and has loop enabled
	var mp3 := ResourceLoader.load("res://assets/audio/music/vector_strike_main_theme.mp3") as AudioStreamMP3
	_assert(mp3 != null, "Main theme MP3 failed to load")
	if mp3 != null:
		_assert(mp3.loop, "Main theme MP3 loop should be true")

	# 2. Verify main.tscn client boot goes to MainMenu, NOT Dustyard
	await SceneManager.change_scene("res://scenes/main/main.tscn")
	for _i in range(6):
		await get_tree().process_frame
	_assert(SceneManager.current_scene_path == "res://scenes/ui/main_menu.tscn", "Startup did not open MainMenu (got %s)" % SceneManager.current_scene_path)
	_assert(GameStateManager.current_state == GameStateManager.State.MAIN_MENU, "State should be MAIN_MENU")
	_assert(AudioManager.is_music_playing(), "Menu music should start automatically on MainMenu")
	var player_ref := AudioManager.get_music_player()
	await get_tree().create_timer(0.15).timeout
	var pos1 := player_ref.get_playback_position()

	# 3. Navigate between menus; music must keep playing continuously without restarting
	await SceneManager.change_scene("res://scenes/ui/settings_menu.tscn")
	for _i in range(3): await get_tree().process_frame
	_assert(AudioManager.is_music_playing(), "Music stopped on SettingsMenu")
	_assert(AudioManager.get_music_player() == player_ref, "Duplicate MusicPlayer created")
	await get_tree().create_timer(0.1).timeout
	var pos2 := player_ref.get_playback_position()
	_assert(pos2 >= pos1, "Music restarted on menu transition (pos1=%.3f pos2=%.3f)" % [pos1, pos2])

	await SceneManager.change_scene("res://scenes/ui/map_select_menu.tscn")
	await get_tree().process_frame
	_assert(AudioManager.is_music_playing(), "Music stopped on MapSelectMenu")

	await SceneManager.change_scene("res://scenes/ui/character_menu.tscn")
	await get_tree().process_frame
	_assert(AudioManager.is_music_playing(), "Music stopped on CharacterMenu")

	# 4. Settings Menu audio & graphics controls + persistence
	await SceneManager.change_scene("res://scenes/ui/settings_menu.tscn")
	await get_tree().process_frame
	var sm := get_tree().current_scene
	_assert(sm != null and sm.has_node("RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel"), "SettingsMenu missing AudioPanel")
	sm._master_slider.value = 0.50
	sm._music_slider.value = 0.40
	sm._sfx_slider.value = 0.70
	sm._music_toggle.button_pressed = false
	var m_idx := AudioServer.get_bus_index("Music")
	var s_idx := AudioServer.get_bus_index("SFX")
	_assert(m_idx >= 0 and s_idx >= 0, "Music/SFX buses missing")
	_assert(AudioServer.is_bus_mute(m_idx), "Music toggle OFF did not mute Music bus")
	sm._music_toggle.button_pressed = true
	_assert(not AudioServer.is_bus_mute(m_idx), "Music toggle ON did not unmute Music bus")

	# Verify persistence across ConfigManager.load_config()
	ConfigManager.load_config()
	_assert(is_equal_approx(float(ConfigManager.get_value("audio", "music_volume", 0.0)), 0.40), "Music volume did not persist")
	_assert(is_equal_approx(float(ConfigManager.get_value("audio", "sfx_volume", 0.0)), 0.70), "SFX volume did not persist")

	# Graphics & Shadow apply
	sm._quality_option.selected = 0 # low
	sm._shadow_quality_option.selected = 0 # off
	sm._shadows_toggle.button_pressed = false
	sm._on_apply_graphics_pressed()
	_assert(str(ConfigManager.get_value("graphics", "preset", "")) == "low", "Graphics preset low not saved")
	_assert(not bool(ConfigManager.get_value("graphics", "shadows_enabled", true)), "Shadows OFF not saved")

	# Reset to defaults
	sm._on_reset_pressed()
	_assert(str(ConfigManager.get_value("graphics", "preset", "")) == "medium", "Reset did not restore medium preset")
	_assert(bool(ConfigManager.get_value("audio", "music_enabled", false)), "Reset did not restore music_enabled")

	# 5. Transition to gameplay stops menu music; returning to MainMenu resumes it
	GameStateManager.match_settings["bot_count"] = 0
	await SceneManager.change_scene("res://scenes/maps/dustyard/dustyard.tscn")
	await get_tree().process_frame
	_assert(not AudioManager.is_music_playing(), "Menu music must stop during gameplay")

	await SceneManager.change_scene("res://scenes/ui/main_menu.tscn")
	await get_tree().process_frame
	_assert(AudioManager.is_music_playing(), "Menu music did not resume on returning to MainMenu")

	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_10Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
