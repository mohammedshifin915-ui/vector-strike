extends Node3D

const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_9_2Test] FAIL: " + msg)

func _bone_local_y(cv: CharacterVisual, bname: String) -> float:
	if cv._skeleton == null:
		return -999.0
	var idx := cv._skeleton.find_bone(bname)
	if idx == -1:
		return -999.0
	var gp := cv._skeleton.get_bone_global_pose(idx)
	return cv.to_local(cv._skeleton.to_global(gp.origin)).y

func _ready() -> void:
	var prev_state := GameStateManager.current_state
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_map := GameStateManager.selected_map_id
	var prev_mode: int = int(GameStateManager.match_settings.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH))
	GameStateManager.is_dedicated_server = false
	GameStateManager.current_state = GameStateManager.State.PLAYING_OFFLINE

	# 1. Verify all 6 characters across Idle, Walk, Run, Jump, Death -> Respawn
	for c in CharacterRegistryScript.get_all_characters():
		var cid := str(c["id"])
		var cv := CharacterVisual.new()
		add_child(cv)
		cv.apply_customization({
			"character_id": cid,
			"outfit_id": "outfit_default",
			"head": "none", "face": "none", "back": "none", "vest": "none",
		})
		await get_tree().process_frame
		await get_tree().process_frame

		_assert(cv._skeleton != null and cv._skeleton.motion_scale >= 0.80, "%s: motion_scale too low (%s)" % [cid, cv._skeleton.motion_scale if cv._skeleton != null else 0.0])

		cv.update_locomotion(0.05, 0.0, 6.0, true, 0.0, false)
		for _i in range(4): await get_tree().process_frame
		var idle_lf := _bone_local_y(cv, "LeftFoot")
		var idle_lt := _bone_local_y(cv, "LeftToes")
		var idle_hips := _bone_local_y(cv, "Hips")
		_assert(idle_lf >= 0.02 and idle_lf <= 0.16, "%s: Idle LeftFoot Y out of ground range: %.3f" % [cid, idle_lf])
		_assert(idle_lt >= -0.03 and idle_lt <= 0.06, "%s: Idle LeftToes Y out of ground range: %.3f" % [cid, idle_lt])
		_assert(idle_hips >= 0.75 and idle_hips <= 1.05, "%s: Idle Hips Y out of range: %.3f" % [cid, idle_hips])

		for _i in range(6):
			cv.update_locomotion(0.05, 2.5, 6.0, true, 0.0, false)
			await get_tree().process_frame
		var walk_lf := _bone_local_y(cv, "LeftFoot")
		_assert(walk_lf >= -0.02 and walk_lf <= 0.35, "%s: Walk LeftFoot Y out of range: %.3f" % [cid, walk_lf])

		for _i in range(6):
			cv.update_locomotion(0.05, 6.0, 6.0, true, 0.0, false)
			await get_tree().process_frame
		var run_lf := _bone_local_y(cv, "LeftFoot")
		_assert(run_lf >= -0.02 and run_lf <= 0.45, "%s: Run LeftFoot Y out of range: %.3f" % [cid, run_lf])

		cv.update_locomotion(0.05, 1.0, 6.0, false, 4.0, false)
		await get_tree().process_frame
		cv.play_death()
		await get_tree().process_frame
		cv.reset_alive()
		for _i in range(30):
			cv.update_locomotion(0.05, 0.0, 6.0, true, 0.0, false)
			await get_tree().process_frame
		var respawn_lf := _bone_local_y(cv, "LeftFoot")
		_assert(respawn_lf >= 0.02 and respawn_lf <= 0.16, "%s: Respawn LeftFoot Y out of range: %.3f" % [cid, respawn_lf])

		cv.queue_free()
		await get_tree().process_frame

	# 2. Verify Player & Bots on all 4 maps (TDM & FFA)
	var map_checks := [
		["arena_01", NetworkProtocol.GameMode.DEATHMATCH], # Dustyard FFA
		["arena_02", NetworkProtocol.GameMode.TEAM_DEATHMATCH], # Snow Base TDM
		["arena_03", NetworkProtocol.GameMode.DEATHMATCH], # City Arena FFA
		["arena_04", NetworkProtocol.GameMode.TEAM_DEATHMATCH], # Military Base TDM
	]
	for mc in map_checks:
		var mid: String = mc[0]
		var gmode: int = mc[1]
		GameStateManager.selected_map_id = mid
		GameStateManager.match_settings["game_mode"] = gmode
		var scene_path := MapRegistryScript.get_map_scene(mid)
		var mps := ResourceLoader.load(scene_path) as PackedScene
		_assert(mps != null, "Failed to load map %s" % mid)
		if mps != null:
			var inst := mps.instantiate()
			add_child(inst)
			for _i in range(4):
				await get_tree().physics_frame

			var players := PlayerManager.get_all_players()
			_assert(players.size() >= 2, "%s: expected player + bots, got %d" % [mid, players.size()])
			for p in players:
				if p is PlayerController:
					var pc := p as PlayerController
					var vis := pc.get_node_or_null("VisualRoot") as CharacterVisual
					if vis != null:
						var fy := _bone_local_y(vis, "LeftFoot")
						_assert(fy >= -0.02 and fy <= 0.35, "%s peer=%d: foot Y=%.3f" % [mid, pc.peer_id, fy])

			print("[Phase5_9_2Test] Map %s OK (players=%d)" % [mid, players.size()])
			inst.queue_free()
			PlayerManager.clear_active_players()
			await get_tree().process_frame

	GameStateManager.current_state = prev_state
	GameStateManager.is_dedicated_server = prev_ds
	GameStateManager.selected_map_id = prev_map
	GameStateManager.match_settings["game_mode"] = prev_mode
	print("[Phase5_9_2Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
