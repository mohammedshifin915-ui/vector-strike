extends Node

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_16Test] FAIL: " + msg)

func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_sfx := bool(ConfigManager.get_value("audio", "sfx_enabled", true))
	GameStateManager.is_dedicated_server = false

	# Re-init AudioManager in case test launched in dedicated_server mode
	if AudioManager._players_2d.is_empty():
		AudioManager._init_buses()
		AudioManager._init_pools()
		AudioManager._init_ui_sfx()
	else:
		AudioManager._init_ui_sfx()

	# 1. Verify all 10 cinematic UI WAV assets loaded
	for key: String in ["tap", "nav", "back", "toggle_on", "toggle_off", "slider", "map_select", "char_select", "confirm", "error"]:
		_assert(AudioManager._ui_streams.has(key) and AudioManager._ui_streams[key] != null, "Missing UI SFX stream '%s'" % key)

	# 2. Verify playback, debounce, and SFX mute
	ConfigManager.set_value("audio", "sfx_enabled", true, false)
	AudioManager._ui_last_play_ms.clear()
	AudioManager.play_ui_sfx("tap")
	var playing_count := 0
	for p: AudioStreamPlayer in AudioManager._players_2d:
		if p.playing:
			playing_count += 1
	_assert(playing_count == 1, "Expected 1 SFX2D player active after tap, got %d" % playing_count)

	# Rapid duplicate call within 55ms cooldown should be debounced (still 1 player)
	AudioManager.play_ui_sfx("tap")
	var after_rapid := 0
	for p: AudioStreamPlayer in AudioManager._players_2d:
		if p.playing:
			after_rapid += 1
	_assert(after_rapid == 1, "Rapid duplicate tap should be debounced")

	# Stop all players and test sfx_enabled=false silence
	for p: AudioStreamPlayer in AudioManager._players_2d:
		p.stop()
	ConfigManager.set_value("audio", "sfx_enabled", false, false)
	AudioManager._ui_last_play_ms.clear()
	AudioManager.play_ui_sfx("confirm")
	var muted_count := 0
	for p: AudioStreamPlayer in AudioManager._players_2d:
		if p.playing:
			muted_count += 1
	_assert(muted_count == 0, "UI SFX must stay silent when sfx_enabled=false")
	ConfigManager.set_value("audio", "sfx_enabled", true, false)

	# 3. Verify all 6 menu scenes bind controls cleanly without touching TouchHUD
	for path: String in [
		"res://scenes/ui/main_menu.tscn",
		"res://scenes/ui/character_menu.tscn",
		"res://scenes/ui/settings_menu.tscn",
		"res://scenes/ui/map_select_menu.tscn",
		"res://scenes/ui/mode_settings_menu.tscn",
		"res://scenes/ui/lobby_menu.tscn",
	]:
		var before_bound := AudioManager._ui_bound_ids.size()
		var inst := (ResourceLoader.load(path) as PackedScene).instantiate()
		add_child(inst)
		await get_tree().process_frame
		await get_tree().process_frame
		_assert(AudioManager._ui_bound_ids.size() > before_bound, "%s did not bind UI controls" % path)
		inst.queue_free()
		await get_tree().process_frame

	# 4. Verify TouchHUD (gameplay HUD) is strictly excluded
	var hud := (ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene).instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame
	var before_hud := AudioManager._ui_bound_ids.size()
	AudioManager.bind_menu_ui_sounds(hud)
	_assert(AudioManager._ui_bound_ids.size() == before_hud, "TouchHUD must be excluded from UI SFX binding")
	hud.queue_free()

	# 5. Verify button classification
	var b_back := Button.new()
	b_back.name = "BackButton"
	var b_save := Button.new()
	b_save.name = "SaveButton"
	var b_set := Button.new()
	b_set.name = "SettingsButton"
	var char_row := GridContainer.new()
	char_row.name = "CharButtonsRow"
	var b_char := Button.new()
	b_char.name = "CharOp"
	char_row.add_child(b_char)
	var card := PanelContainer.new()
	card.name = "DustyardCard"
	var cvbox := VBoxContainer.new()
	var b_map := Button.new()
	b_map.name = "SelectButton"
	cvbox.add_child(b_map)
	card.add_child(cvbox)
	_assert(AudioManager._classify_menu_button(b_back) == "back", "BackButton classification mismatch")
	_assert(AudioManager._classify_menu_button(b_save) == "confirm", "SaveButton classification mismatch")
	_assert(AudioManager._classify_menu_button(b_set) == "nav", "SettingsButton classification mismatch")
	_assert(AudioManager._classify_menu_button(b_char) == "char_select", "CharButtonsRow button should classify as char_select")
	_assert(AudioManager._classify_menu_button(b_map) == "map_select", "Map card SelectButton should classify as map_select")
	b_back.free()
	b_save.free()
	b_set.free()
	char_row.free()
	card.free()

	ConfigManager.set_value("audio", "sfx_enabled", prev_sfx, false)
	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_16Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
