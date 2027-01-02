extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")
const TouchHudScene := preload("res://scenes/ui/touch_hud.tscn")
const ProgressionMenuScene := preload("res://scenes/ui/progression_menu.tscn")
const VfxPoolScript := preload("res://scripts/vfx/vfx_pool.gd")
const MatchMomentTrackerScript := preload("res://scripts/game_modes/match_moment_tracker.gd")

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

	await _test_vfx_pool_and_all_maps()
	await _test_moments_and_both_modes()
	await _test_progression_and_career_ui()

	# Restore progression state so tests do not pollute user profile
	ProgressionManager.xp = saved_xp
	ProgressionManager.level = saved_lvl
	ProgressionManager.stats = saved_stats
	ProgressionManager.unlocked_achievements = saved_ach
	ProgressionManager.save_progression()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_29_VISUAL_ENGAGEMENT_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_29_VISUAL_ENGAGEMENT_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_vfx_pool_and_all_maps() -> void:
	GraphicsSettings.apply_preset("medium")
	for m: Dictionary in MapRegistryScript.get_all_maps():
		var mid := str(m["id"])
		var mpath := str(m.get("scene", ""))
		var packed := ResourceLoader.load(mpath) as PackedScene
		_assert(packed != null, "Failed to load map %s" % mid)
		if packed == null:
			continue
		var map_node := packed.instantiate()
		add_child(map_node)
		await get_tree().process_frame

		var pool := VfxPoolScript.get_or_create(map_node)
		_assert(pool != null, "Missing VfxPool on %s" % mid)
		if pool != null:
			var before_children := pool.get_child_count()
			for surf: String in ["concrete", "metal", "wood", "ground"]:
				pool.spawn_bullet_impact(Vector3(0, 1, 0), Vector3.UP, surf)
			pool.spawn_footstep_dust(Vector3.ZERO, true, false)
			pool.spawn_footstep_dust(Vector3.ZERO, false, true)
			pool.spawn_elimination_fx(Vector3(1, 0, 1))
			pool.spawn_explosion_fx(Vector3(-2, 0, 2), 2.5)
			pool.spawn_objective_fx(Vector3(2, 0, -2), Color(0.2, 0.85, 0.45))
			_assert(pool.get_child_count() == before_children, "VfxPool allocated new nodes at runtime on %s" % mid)

		if mid == "arena_01" and DisplayServer.get_name() != "headless":
			var cam := Camera3D.new()
			map_node.add_child(cam)
			cam.global_position = Vector3(0.0, 2.2, 4.5)
			cam.look_at(Vector3(0.0, 0.7, 0.5), Vector3.UP)
			cam.current = true
			pool.spawn_explosion_fx(Vector3(0.0, 0.2, 0.5), 2.5)
			pool.spawn_elimination_fx(Vector3(1.2, 0.0, 0.8))
			pool.spawn_bullet_impact(Vector3(-0.8, 0.9, 0.4), Vector3.UP, "metal")
			for _f in range(6):
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			if img != null:
				img.save_png("%s/vfx_impact_dustyard_529.png" % SCRATCH_DIR)
			cam.queue_free()

		map_node.queue_free()
		await get_tree().process_frame


func _test_moments_and_both_modes() -> void:
	for mode_val: int in [NetworkProtocol.GameMode.DEATHMATCH, NetworkProtocol.GameMode.TEAM_DEATHMATCH]:
		var mm := MatchManager.new()
		add_child(mm)
		mm.configure(mode_val, 180.0, 25, false)
		mm.register_participant(1, "Vanguard", 1 if mode_val == NetworkProtocol.GameMode.TEAM_DEATHMATCH else 0)
		mm.register_participant(2, "Ghost", 2 if mode_val == NetworkProtocol.GameMode.TEAM_DEATHMATCH else 0)
		mm.start_match()

		var tracker := MatchMomentTrackerScript.new()
		add_child(tracker)
		tracker.bind_match_manager(mm)
		var fired: Array[String] = []
		tracker.moment_triggered.connect(func(mid: String, _t: String, _s: String, _c: Color, _l: bool): fired.append(mid))

		if mode_val == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
			mm.record_kill(2, 1)
			mm.record_kill(2, 1)
			mm.record_kill(1, 2)
			mm.record_kill(1, 2)
			mm.record_kill(1, 2)
			_assert(fired.has("double_elimination"), "TDM missing double_elimination")
			_assert(fired.has("triple_elimination"), "TDM missing triple_elimination")
			_assert(fired.has("comeback"), "TDM missing comeback")
		else:
			mm.record_kill(1, 2)
			mm.record_kill(1, 2)
			_assert(fired.has("double_elimination"), "FFA missing double_elimination")

		tracker.notify_objective_captured(1, "ALPHA RELAY")
		_assert(fired.has("objective_captured"), "Missing objective_captured moment")

		mm.end_match()
		_assert(fired.has("team_mvp"), "Missing team_mvp on POST_MATCH")

		tracker.queue_free()
		mm.queue_free()
		await get_tree().process_frame

	# Visual test of TouchHUD MatchMomentBanner
	if DisplayServer.get_name() != "headless":
		var hud := TouchHudScene.instantiate() as TouchHUD
		add_child(hud)
		await get_tree().process_frame
		hud._on_moment_triggered("triple_elimination", "TRIPLE ELIMINATION", "VANGUARD x3", Color(1.0, 0.36, 0.22), true)
		for _f in range(16):
			await get_tree().process_frame
		var b_img := get_viewport().get_texture().get_image()
		if b_img != null:
			b_img.save_png("%s/moment_banner_529.png" % SCRATCH_DIR)
		hud.queue_free()
		await get_tree().process_frame


func _test_progression_and_career_ui() -> void:
	ProgressionManager.xp = 0
	ProgressionManager.level = 1
	ProgressionManager.stats["matches_played"] = 0
	ProgressionManager.stats["eliminations"] = 0
	ProgressionManager.unlocked_achievements.clear()

	_assert(not ProgressionManager.is_cosmetic_unlocked("outfit", "outfit_crimson_elite"), "Crimson Elite should start locked at Level 1")
	var res := ProgressionManager.award_match_result({
		"kills": 6,
		"deaths": 1,
		"won": true,
		"is_mvp": true,
		"is_tdm": true,
		"double_kills": 1,
		"triple_kills": 1,
	})
	_assert(int(res.get("xp_gained", 0)) >= 250, "Expected >= 250 XP for MVP win + achievements")
	_assert(ProgressionManager.level >= 2, "Expected level up to >= 2")
	_assert(ProgressionManager.is_cosmetic_unlocked("outfit", "outfit_crimson_elite"), "Crimson Elite should unlock at Level 2")
	_assert(ProgressionManager.unlocked_achievements.has("sharpshooter"), "Expected Sharpshooter achievement")
	_assert(ProgressionManager.unlocked_achievements.has("hat_trick"), "Expected Hat Trick achievement")
	_assert(ProgressionManager.is_cosmetic_unlocked("head", "helmet_heavy"), "Ballistic Helmet should unlock with Sharpshooter")

	var menu := ProgressionMenuScene.instantiate()
	add_child(menu)
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await get_tree().process_frame
		var c_img := get_viewport().get_texture().get_image()
		if c_img != null:
			c_img.save_png("%s/career_menu_529.png" % SCRATCH_DIR)
	menu.queue_free()
	await get_tree().process_frame
