extends Node

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_11Test] FAIL: " + msg)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	call_deferred("_run")

func _run() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	GameStateManager.splash_shown = false

	if AudioManager.get_music_player() == null:
		AudioManager._init_buses()
		AudioManager._init_pools()
		AudioManager._apply_audio_settings()
		if not SceneManager.scene_changing.is_connected(AudioManager._on_scene_changing):
			SceneManager.scene_changing.connect(AudioManager._on_scene_changing)
		if not SceneManager.scene_changed.is_connected(AudioManager._on_scene_changed):
			SceneManager.scene_changed.connect(AudioManager._on_scene_changed)

	# 1. Verify all branding assets load
	for p in [
		"res://assets/branding/vector_strike_emblem.png",
		"res://assets/branding/vector_strike_wordmark.png",
		"res://assets/branding/vector_strike_logo_full.png",
		"res://assets/branding/android_icon_192.png",
		"res://assets/branding/android_adaptive_fg_432.png",
		"res://assets/branding/android_adaptive_bg_432.png",
	]:
		_assert(ResourceLoader.load(p) != null, "Failed to load branding asset: %s" % p)

	# 2. Fresh launch of main.tscn -> opens SplashScreen (not Dustyard, not MainMenu yet)
	await SceneManager.change_scene("res://scenes/main/main.tscn")
	for _i in range(4):
		await get_tree().process_frame
	_assert(SceneManager.current_scene_path == "res://scenes/ui/splash_screen.tscn", "Fresh launch must open SplashScreen (got %s)" % SceneManager.current_scene_path)
	_assert(GameStateManager.splash_shown, "splash_shown must be true during SplashScreen")
	_assert(not AudioManager.is_music_playing(), "Menu music must NOT play during SplashScreen")

	# 3. Wait for 3.5s splash animation to transition to MainMenu
	var start_ms := Time.get_ticks_msec()
	while SceneManager.current_scene_path != "res://scenes/ui/main_menu.tscn" and (Time.get_ticks_msec() - start_ms) < 5500:
		await get_tree().process_frame
	_assert(SceneManager.current_scene_path == "res://scenes/ui/main_menu.tscn", "SplashScreen did not transition to MainMenu")
	await get_tree().process_frame
	_assert(AudioManager.is_music_playing(), "Main Menu music must start after SplashScreen enters MainMenu")

	# 4. Re-entering main.tscn in same session skips splash and goes straight to MainMenu
	await SceneManager.change_scene("res://scenes/main/main.tscn")
	for _i in range(4):
		await get_tree().process_frame
	_assert(SceneManager.current_scene_path == "res://scenes/ui/main_menu.tscn", "Splash must appear only once per launch")

	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_11Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
