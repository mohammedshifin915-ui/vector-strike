extends Node3D

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_4PolishTest] FAIL: " + msg)


func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	await get_tree().process_frame
	await get_tree().process_frame

	await _test_recoil_and_weapons()
	await _test_hit_feedback_and_kill_fx()
	_test_bot_difficulty_presets()
	await _test_match_manager_and_scoreboard()

	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_4PolishTest] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_recoil_and_weapons() -> void:
	var ar := ResourceLoader.load("res://resources/weapons/weapon_assault_rifle.tres") as WeaponData
	var pistol := ResourceLoader.load("res://resources/weapons/weapon_pistol.tres") as WeaponData
	var shotgun := ResourceLoader.load("res://resources/weapons/weapon_shotgun.tres") as WeaponData
	_assert(ar != null and pistol != null and shotgun != null, "All 3 weapons load")
	_assert(shotgun.recoil_pitch_deg > ar.recoil_pitch_deg and ar.recoil_pitch_deg > 0.5, "Shotgun has stronger recoil than AR")
	_assert(shotgun.kickback_distance > ar.kickback_distance, "Shotgun has stronger kickback than AR")

	var player_scene := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	add_child(player)
	await get_tree().process_frame
	player.camera_rig.apply_recoil(2.5, 0.5, 10.0)
	_assert(player.camera_rig._recoil_pitch_offset > 0.02, "Camera recoil kick applies immediately")
	for _i in 12:
		player.camera_rig._process(0.05)
	_assert(player.camera_rig._recoil_pitch_offset < 0.005, "Camera recoil recovers smoothly")
	player.queue_free()


func _test_hit_feedback_and_kill_fx() -> void:
	var hud_scene := ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene
	var hud := hud_scene.instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame

	hud._on_shot_confirmed(true, false)
	_assert(hud.hitmarker.visible and hud.hitmarker.modulate.g > 0.6, "Normal hit shows amber/white hitmarker")
	hud._on_shot_confirmed(true, true)
	_assert(hud.hitmarker.visible and hud.hitmarker.modulate.r > 0.9 and hud.hitmarker.modulate.g < 0.35, "Kill confirm turns hitmarker red")
	_assert(hud.kill_feed_label.visible, "Kill feed banner displays on elimination")
	hud._on_player_damaged(20.0, 2)
	_assert(hud.damage_vignette.visible and hud.damage_vignette.color.a > 0.2, "Incoming damage flashes DamageVignette")
	hud.queue_free()


func _test_bot_difficulty_presets() -> void:
	var easy := BotConfig.create_preset(BotConfig.Difficulty.EASY)
	var med := BotConfig.create_preset(BotConfig.Difficulty.MEDIUM)
	var hard := BotConfig.create_preset(BotConfig.Difficulty.HARD)
	_assert(easy.reaction_interval > med.reaction_interval and med.reaction_interval > hard.reaction_interval, "Difficulty scales reaction_interval")
	_assert(easy.fire_interval > med.fire_interval and med.fire_interval > hard.fire_interval, "Difficulty scales fire_interval")
	_assert(easy.aim_jitter > med.aim_jitter and med.aim_jitter > hard.aim_jitter, "Difficulty scales aim_jitter")
	_assert(hard.detection_range > med.detection_range and med.detection_range > easy.detection_range, "Difficulty scales detection_range")


func _test_match_manager_and_scoreboard() -> void:
	var mm := MatchManager.new()
	mm.name = "MatchManager"
	add_child(mm)
	mm.register_participant(1, "You")
	mm.register_participant(100, "Bot #1")
	mm.start_match()
	mm.record_kill(1, 100)
	mm.record_kill(1, 100)
	var board := mm.get_sorted_scoreboard()
	_assert(board.size() == 2 and int(board[0]["peer_id"]) == 1 and int(board[0]["kills"]) == 2 and int(board[0]["score"]) == 200, "MatchManager tracks authoritative kills and sorts scoreboard")
	_assert(int(board[1]["deaths"]) == 2, "MatchManager tracks victim deaths")

	var hud_scene := ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene
	var hud := hud_scene.instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame
	hud._bind_match_manager()
	mm.end_match()
	_assert(mm.current_phase == NetworkProtocol.MatchPhase.POST_MATCH, "MatchManager enters POST_MATCH")
	_assert(hud.scoreboard_overlay.visible, "ScoreboardOverlay appears at POST_MATCH")
	_assert(hud.scoreboard_list.get_child_count() == 2, "ScoreboardOverlay populates participant rows")
	get_tree().paused = false
	hud.queue_free()
	mm.queue_free()
