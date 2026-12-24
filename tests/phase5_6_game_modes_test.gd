extends Node

const MatchManagerScript = preload("res://scripts/game_modes/match_manager.gd")
const CombatResolverScript = preload("res://scripts/combat/combat_resolver.gd")
const BotPerceptionScript = preload("res://scripts/bots/bot_perception.gd")
const MapRegistryScript = preload("res://scripts/maps/map_registry.gd")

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
	await _test_match_settings_validation()
	await _test_match_manager_tdm()
	await _test_match_manager_ffa()
	await _test_combat_resolver_friendly_fire()
	await _test_bot_perception_tdm_vs_ffa()
	await _test_mode_settings_menu_and_lobby()
	await _test_all_map_mode_combinations()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_6_GAME_MODES_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_6_GAME_MODES_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_match_settings_validation() -> void:
	GameStateManager.set_match_settings({
		"game_mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH,
		"duration_sec": 9999.0,
		"kill_limit": 0,
		"bot_count": 99,
		"bot_difficulty": "hard",
		"friendly_fire": true,
	})
	var ms := GameStateManager.match_settings
	_assert(int(ms["game_mode"]) == NetworkProtocol.GameMode.TEAM_DEATHMATCH, "Mode should be TDM")
	_assert(is_equal_approx(float(ms["duration_sec"]), 900.0), "Duration should clamp to 900s")
	_assert(int(ms["kill_limit"]) == 5, "Kill limit should clamp to >= 5")
	_assert(int(ms["bot_count"]) == 16, "Bot count should clamp to <= 16")
	_assert(str(ms["bot_difficulty"]) == "hard", "Difficulty should normalize lowercase")
	_assert(bool(ms["friendly_fire"]) == true, "Friendly fire should be true in TDM")

	GameStateManager.set_match_settings({
		"game_mode": NetworkProtocol.GameMode.DEATHMATCH,
		"duration_sec": 180.0,
		"kill_limit": 25,
		"bot_count": 5,
		"bot_difficulty": "MEDIUM",
		"friendly_fire": false,
	})
	_assert(bool(GameStateManager.match_settings["friendly_fire"]) == false, "Friendly fire can be disabled")


func _test_match_manager_tdm() -> void:
	var mm := MatchManagerScript.new()
	add_child(mm)
	mm.configure(NetworkProtocol.GameMode.TEAM_DEATHMATCH, 180.0, 5, false)
	mm.start_match()
	mm.register_participant(1, "Alpha", 1)
	mm.register_participant(2, "Bravo", 1)
	mm.register_participant(3, "Charlie", 2)

	# Friendly fire should be ignored
	mm.record_kill(1, 2)
	_assert(int(mm.team_scores[1]) == 0, "Friendly kill must not increment team score")
	_assert(int(mm.scores[1]["kills"]) == 0, "Friendly kill must not increment killer kills")

	# Valid enemy kills up to kill_limit = 5
	mm.record_kill(1, 3)
	_assert(int(mm.team_scores[1]) == 1, "Blue team score should be 1")
	_assert(mm.current_phase == NetworkProtocol.MatchPhase.IN_PROGRESS, "Match should continue before kill limit")

	mm.record_kill(2, 3)
	mm.record_kill(1, 3)
	mm.record_kill(2, 3)
	mm.record_kill(1, 3)
	_assert(int(mm.team_scores[1]) == 5, "Blue team score should be 5")
	_assert(mm.current_phase == NetworkProtocol.MatchPhase.POST_MATCH, "Match should end at kill limit 5")
	_assert(mm.winner_title == "BLUE TEAM WINS (5 - 0)", "Winner title mismatch: %s" % mm.winner_title)
	_assert(not mm.is_draw, "Should not be a draw")
	mm.queue_free()

	# Tie / Draw test on timer expiry
	var mm_draw := MatchManagerScript.new()
	add_child(mm_draw)
	mm_draw.configure(NetworkProtocol.GameMode.TEAM_DEATHMATCH, 30.0, 25, false)
	mm_draw.start_match()
	mm_draw.register_participant(1, "Alpha", 1)
	mm_draw.register_participant(2, "Charlie", 2)
	mm_draw.record_kill(1, 2)
	mm_draw.record_kill(2, 1)
	mm_draw.time_remaining = 0.01
	mm_draw._process(0.05)
	_assert(mm_draw.current_phase == NetworkProtocol.MatchPhase.POST_MATCH, "Timer expiry must end match")
	_assert(mm_draw.is_draw and mm_draw.winner_title.begins_with("DRAW"), "Equal team scores must produce DRAW, got %s" % mm_draw.winner_title)
	mm_draw.queue_free()


func _test_match_manager_ffa() -> void:
	var mm := MatchManagerScript.new()
	add_child(mm)
	mm.configure(NetworkProtocol.GameMode.DEATHMATCH, 180.0, 5, false)
	mm.start_match()
	mm.register_participant(1, "PilotOne", 0)
	mm.register_participant(2, "PilotTwo", 0)
	for i in range(5):
		mm.record_kill(2, 1)
	_assert(mm.current_phase == NetworkProtocol.MatchPhase.POST_MATCH, "FFA should end on kill limit")
	_assert(mm.winner_title == "PILOTTWO WINS (5 KILLS)", "FFA winner mismatch: %s" % mm.winner_title)
	mm.queue_free()


func _test_combat_resolver_friendly_fire() -> void:
	var root := Node3D.new()
	add_child(root)
	var shooter := PlayerController.new()
	shooter.peer_id = 1
	shooter.team_id = 1
	var target := PlayerController.new()
	target.peer_id = 2
	target.team_id = 1
	target.collision_layer = 2
	target.position = Vector3(0, 0, -5)
	var hc := HealthComponent.new()
	hc.name = "HealthComponent"
	target.add_child(hc)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 2, 2)
	cs.shape = box
	target.add_child(cs)
	root.add_child(shooter)
	root.add_child(target)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var world := root.get_world_3d()
	var res_ff_off := CombatResolverScript.resolve_shot(world, shooter, 1, shooter.global_position, Vector3.FORWARD, 50.0, 25.0, 1, 0.0, false)
	_assert(res_ff_off.is_empty() or not bool(res_ff_off[0].get("hit_actor", false)), "Friendly fire OFF must not hit same-team actor")

	target.team_id = 2
	var res_enemy := CombatResolverScript.resolve_shot(world, shooter, 1, shooter.global_position, Vector3.FORWARD, 50.0, 25.0, 1, 0.0, false)
	_assert(not res_enemy.is_empty() and bool(res_enemy[0].get("hit_actor", false)), "Opposite-team actor must be hittable")
	root.queue_free()


func _test_bot_perception_tdm_vs_ffa() -> void:
	var bp := BotPerceptionScript.new()
	var bot_blue := PlayerController.new()
	bot_blue.peer_id = -1001
	bot_blue.team_id = 1
	bot_blue.position = Vector3.ZERO
	var mate_blue := PlayerController.new()
	mate_blue.peer_id = 1
	mate_blue.team_id = 1
	mate_blue.position = Vector3(2, 0, 0)
	var enemy_red := PlayerController.new()
	enemy_red.peer_id = -1002
	enemy_red.team_id = 2
	enemy_red.position = Vector3(12, 0, 0)
	add_child(bot_blue)
	add_child(mate_blue)
	add_child(enemy_red)
	await get_tree().process_frame

	var tdm_target := bp.find_nearest_target(bot_blue, bot_blue.peer_id, 1)
	_assert(tdm_target == enemy_red, "TDM bot must skip teammate and target enemy team")

	mate_blue.team_id = 0
	enemy_red.team_id = 0
	var ffa_target := bp.find_nearest_target(bot_blue, bot_blue.peer_id, 0)
	_assert(ffa_target == mate_blue, "FFA bot must target nearest other actor")

	bot_blue.queue_free()
	mate_blue.queue_free()
	enemy_red.queue_free()


func _test_mode_settings_menu_and_lobby() -> void:
	var menu_scene := load("res://scenes/ui/mode_settings_menu.tscn") as PackedScene
	_assert(menu_scene != null, "mode_settings_menu.tscn must load")
	if menu_scene != null:
		var menu := menu_scene.instantiate()
		add_child(menu)
		await get_tree().process_frame
		var tdm_tex := menu._tdm_preview.texture as Texture2D
		var ffa_tex := menu._ffa_preview.texture as Texture2D
		_assert(tdm_tex != null, "TDM preview image must load")
		_assert(ffa_tex != null, "FFA preview image must load")
		_assert(tdm_tex != ffa_tex, "TDM and FFA must use distinct preview images")
		_assert(menu._tdm_preview.mouse_filter == Control.MOUSE_FILTER_IGNORE, "TDM preview must not block clicks")
		_assert(menu._ffa_preview.mouse_filter == Control.MOUSE_FILTER_IGNORE, "FFA preview must not block clicks")
		menu._on_select_ffa()
		var cfg: Dictionary = menu.build_selected_settings()
		_assert(int(cfg["game_mode"]) == NetworkProtocol.GameMode.DEATHMATCH, "ModeSettingsMenu FFA selection works")
		_assert(menu._ffa_select_btn.text == "SELECTED", "FFA select button should show SELECTED")
		menu._on_select_tdm()
		cfg = menu.build_selected_settings()
		_assert(int(cfg["game_mode"]) == NetworkProtocol.GameMode.TEAM_DEATHMATCH, "ModeSettingsMenu TDM selection works")
		_assert(menu._tdm_select_btn.text == "SELECTED", "TDM select button should show SELECTED")
		menu.queue_free()

	var err := NetworkManager.host_room(17786, 4, "P56TEST", "P56 SERVER", "127.0.0.1", "arena_02")
	_assert(err == OK, "NetworkManager.host_room should succeed")
	_assert(NetworkManager.set_host_match_settings(NetworkProtocol.GameMode.TEAM_DEATHMATCH, 300.0, 40, false), "Host can set TDM match settings")
	_assert(int(NetworkManager.room_info["kill_limit"]) == 40, "Room info kill_limit updated to 40")
	_assert(int(NetworkManager.room_players[1]["team_id"]) == 1, "Host assigned BLUE team in TDM")
	NetworkManager.disconnect_from_match(false)


func _test_all_map_mode_combinations() -> void:
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	var combos := [
		{"map_id": "arena_01", "mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH, "label": "DUSTYARD + TDM"},
		{"map_id": "arena_01", "mode": NetworkProtocol.GameMode.DEATHMATCH, "label": "DUSTYARD + FFA"},
		{"map_id": "arena_02", "mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH, "label": "SNOW BASE + TDM"},
		{"map_id": "arena_02", "mode": NetworkProtocol.GameMode.DEATHMATCH, "label": "SNOW BASE + FFA"},
	]
	for combo: Dictionary in combos:
		var mid := str(combo["map_id"])
		var gm := int(combo["mode"])
		var label := str(combo["label"])
		GameStateManager.set_selected_map(mid)
		GameStateManager.set_match_settings({
			"game_mode": gm,
			"duration_sec": 180.0,
			"kill_limit": 25,
			"bot_count": 3,
			"bot_difficulty": "MEDIUM",
			"friendly_fire": false,
		})
		GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
		var scene_path := MapRegistryScript.get_map_scene(mid)
		await SceneManager.change_scene(scene_path)
		await get_tree().process_frame
		await get_tree().process_frame

		var cur := get_tree().current_scene
		_assert(cur != null, "%s: current_scene must exist" % label)
		var mm := cur.get_node_or_null("MatchManager") as MatchManager
		_assert(mm != null and mm.game_mode == gm, "%s: MatchManager game_mode mismatch" % label)
		var hud := cur.get_node_or_null("TouchHUD")
		_assert(hud != null and hud.visible, "%s: TouchHUD must be visible" % label)
		if hud != null:
			var sl := hud.get_node_or_null("Root/TopBar/ScoreLabel") as Label
			if gm == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
				_assert(sl != null and sl.text.begins_with("BLUE "), "%s: ScoreLabel should show BLUE vs RED (got '%s')" % [label, sl.text if sl else ""])
			else:
				_assert(sl != null and sl.text.begins_with("SCORE "), "%s: ScoreLabel should show SCORE (got '%s')" % [label, sl.text if sl else ""])

		var players := PlayerManager.get_all_players()
		_assert(players.size() == 4, "%s: Expected 1 player + 3 bots = 4 actors (got %d)" % [label, players.size()])
		if gm == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
			var blue := 0
			var red := 0
			for p in players:
				if p.team_id == 1:
					blue += 1
				elif p.team_id == 2:
					red += 1
			_assert(blue == 2 and red == 2, "%s: Expected 2 BLUE and 2 RED (got %d / %d)" % [label, blue, red])
		else:
			for p in players:
				_assert(p.team_id == 0, "%s: Expected team_id == 0 in FFA (got %d)" % [label, p.team_id])
