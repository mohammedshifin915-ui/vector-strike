extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")
const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const CharacterVisualScript := preload("res://scripts/player/character_visual.gd")
const VfxPoolScript := preload("res://scripts/vfx/vfx_pool.gd")
const TouchHudScene := preload("res://scenes/ui/touch_hud.tscn")

const SCRATCH_DIR := "C:/Users/user/.gemini/antigravity/brain/36f40fa2-c6f2-4400-9f51-82626c319828/scratch"

var _failures: Array[String] = []
var _prev_dedicated: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: %s" % msg)


func _ready() -> void:
	_prev_dedicated = GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	call_deferred("_run_all")


func _run_all() -> void:
	var saved_xp := ProgressionManager.xp
	var saved_lvl := ProgressionManager.level
	var saved_stats := ProgressionManager.stats.duplicate()
	var saved_ach := ProgressionManager.unlocked_achievements.duplicate()

	await _test_all_maps_and_presets()
	await _test_all_six_operators()
	await _test_hud_combat_celebration_tdm_ffa()

	ProgressionManager.xp = saved_xp
	ProgressionManager.level = saved_lvl
	ProgressionManager.stats = saved_stats
	ProgressionManager.unlocked_achievements = saved_ach
	ProgressionManager.save_progression()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_30_IMMERSION_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_30_IMMERSION_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_all_maps_and_presets() -> void:
	var prev_preset := str(ConfigManager.get_value("graphics", "preset", "medium"))
	for preset_name: String in ["low", "medium", "high"]:
		ConfigManager.set_value("graphics", "preset", preset_name, false)
		for m: Dictionary in MapRegistryScript.get_all_maps():
			var mid := str(m["id"])
			var packed := ResourceLoader.load(str(m.get("scene", ""))) as PackedScene
			_assert(packed != null, "Failed to load %s under %s" % [mid, preset_name])
			if packed == null:
				continue
			var map_node := packed.instantiate()
			add_child(map_node)
			await get_tree().process_frame
			var pool := VfxPoolScript.get_or_create(map_node)
			_assert(pool != null, "Missing VfxPool on %s" % mid)
			if pool != null:
				pool.spawn_bullet_impact(Vector3.ZERO, Vector3.UP, "ground")
				pool.spawn_bullet_impact(Vector3(1, 0, 0), Vector3.UP, "metal")
				pool.spawn_footstep_dust(Vector3.ZERO, true, true)
			if mid == "arena_05":
				var jenv := map_node.get_node_or_null("JungleRuinsEnvironment")
				if jenv != null and jenv.get("_leaf_particles") != null:
					var lp := jenv.get("_leaf_particles") as CPUParticles3D
					_assert(lp.visible == (preset_name != "low"), "Jungle leaves visibility mismatch on %s" % preset_name)
			map_node.queue_free()
			await get_tree().process_frame
	ConfigManager.set_value("graphics", "preset", prev_preset, false)


func _test_all_six_operators() -> void:
	var chars := CharacterRegistryScript.get_all_characters()
	_assert(chars.size() == 6, "Expected 6 operators")
	for c: Dictionary in chars:
		var cv := CharacterVisualScript.new() as Node3D
		add_child(cv)
		cv.call("apply_customization", {"character_id": str(c["id"])})
		await get_tree().process_frame
		_assert(cv.get("_skeleton") != null, "Operator %s missing skeleton" % str(c["id"]))
		cv.queue_free()
		await get_tree().process_frame


func _test_hud_combat_celebration_tdm_ffa() -> void:
	for mode_val: int in [NetworkProtocol.GameMode.TEAM_DEATHMATCH, NetworkProtocol.GameMode.DEATHMATCH]:
		var mm := MatchManager.new()
		mm.name = "MatchManager"
		add_child(mm)
		mm.configure(mode_val, 180.0, 25, false)
		mm.register_participant(1, "Vanguard", 1 if mode_val == NetworkProtocol.GameMode.TEAM_DEATHMATCH else 0)
		mm.register_participant(2, "Ghost", 2 if mode_val == NetworkProtocol.GameMode.TEAM_DEATHMATCH else 0)
		mm.start_match()
		mm.record_kill(1, 2)
		mm.record_kill(1, 2)

		var hud := TouchHudScene.instantiate() as TouchHUD
		add_child(hud)
		await get_tree().process_frame
		hud._match_manager = mm
		hud._show_match_intro(mm)
		hud._on_shot_confirmed(true, true)
		_assert(hud.hitmarker != null and hud.hitmarker.visible, "Hitmarker should appear on confirmed kill")
		_assert(hud.kill_feed_label != null and hud.kill_feed_label.visible, "Kill feed should show elimination")

		if mode_val == NetworkProtocol.GameMode.TEAM_DEATHMATCH and DisplayServer.get_name() != "headless":
			for _f in range(14):
				await get_tree().process_frame
			var intro_img := get_viewport().get_texture().get_image()
			if intro_img != null:
				intro_img.save_png("%s/match_intro_530.png" % SCRATCH_DIR)

		mm.end_match()
		hud._on_match_phase_changed(NetworkProtocol.MatchPhase.POST_MATCH)
		get_tree().paused = false
		_assert(hud.scoreboard_overlay != null and hud.scoreboard_overlay.visible, "Scoreboard celebration should appear on POST_MATCH")
		_assert(hud.get("_mvp_label") != null, "MVP spotlight label should exist on POST_MATCH")
		_assert(hud.get("_progression_label") != null, "Progression summary label should exist on POST_MATCH")

		if mode_val == NetworkProtocol.GameMode.TEAM_DEATHMATCH and DisplayServer.get_name() != "headless":
			for _f in range(18):
				await get_tree().process_frame
			var cel_img := get_viewport().get_texture().get_image()
			if cel_img != null:
				cel_img.save_png("%s/celebration_scoreboard_530.png" % SCRATCH_DIR)

		# Verify skip tap works
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = true
		hud._on_scoreboard_gui_input(tap)
		_assert(hud.scoreboard_overlay.modulate.a >= 0.99, "Tap should skip/complete celebration tween")

		hud.queue_free()
		mm.queue_free()
		await get_tree().process_frame
