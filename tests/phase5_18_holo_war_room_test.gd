extends Node
## Phase 5.18 automated test suite for HOLO WAR ROOM & MatchReplayManager.

const HoloBattlefieldViewScript := preload("res://scripts/replay/holo_battlefield_view.gd")

var _passed: int = 0
var _failed: int = 0
var _test_dir := "user://replays_test_518"


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_18Test] FAIL: %s" % label)


func _ready() -> void:
	GameStateManager.is_dedicated_server = false
	MatchReplayManager.set_replay_dir_override(_test_dir)
	_clean_test_dir()

	await _test_recording_and_interpolation()
	await _test_corruption_and_retention()
	await _test_all_four_maps_and_trails()
	await _test_offline_match_recording()
	await _test_ui_integration()

	_clean_test_dir()
	MatchReplayManager.set_replay_dir_override("")
	print("[Phase5_18Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _clean_test_dir() -> void:
	var d := DirAccess.open(_test_dir)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while not f.is_empty():
		if not d.current_is_dir():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_test_dir.path_join(f)))
		f = d.get_next()
	d.list_dir_end()


func _test_recording_and_interpolation() -> void:
	var mid := MatchReplayManager.begin_recording("arena_01", "DUSTYARD", NetworkProtocol.GameMode.TEAM_DEATHMATCH, false)
	_check(not mid.is_empty() and MatchReplayManager.is_recording, "begin_recording starts active recording")

	# Inject two synthetic snapshots & events
	MatchReplayManager._active_replay["players"]["1"] = {
		"peer_id": 1, "name": "Host", "operator_id": "op_vanguard_m", "team_id": 1,
		"is_bot": false, "kills": 2, "deaths": 0, "score": 200, "disconnected_at": -1.0
	}
	MatchReplayManager._active_replay["players"]["2"] = {
		"peer_id": 2, "name": "Guest", "operator_id": "op_ghost_m", "team_id": 2,
		"is_bot": false, "kills": 0, "deaths": 2, "score": 0, "disconnected_at": -1.0
	}
	MatchReplayManager._active_replay["snapshots"] = [
		{"t": 0.0, "p": {"1": [0.0, 0.0, 0.0, 0.0, 1, 0], "2": [10.0, 0.0, 0.0, 3.14, 1, 0]}},
		{"t": 1.0, "p": {"1": [10.0, 0.0, 0.0, 0.0, 1, 0], "2": [50.0, 0.0, 0.0, 3.14, 1, 0]}},
	]
	MatchReplayManager._elapsed_sec = 1.0
	MatchReplayManager.record_kill_event(1, 2, "Host", "Guest", {1: 1, 2: 0})
	MatchReplayManager.record_respawn_event(2, Vector3(50.0, 0.0, 0.0))
	MatchReplayManager.record_disconnect_event(2)

	var saved := MatchReplayManager.finish_recording("BLUE TEAM WINS (1 - 0)", {
		1: {"peer_id": 1, "name": "Host", "team_id": 1, "kills": 1, "deaths": 0, "score": 100},
		2: {"peer_id": 2, "name": "Guest", "team_id": 2, "kills": 0, "deaths": 1, "score": 0},
	}, {1: 1, 2: 0}, false)
	_check(not saved.is_empty() and FileAccess.file_exists(saved), "finish_recording saves compact .vsrep file")
	_check(not MatchReplayManager.is_recording, "is_recording cleared after finish_recording")

	var loaded := MatchReplayManager.load_replay(mid)
	_check(not loaded.is_empty(), "load_replay decodes saved replay")
	_check(int(loaded["game_mode"]) == NetworkProtocol.GameMode.TEAM_DEATHMATCH, "TDM mode preserved")

	# Interpolation check (p1 moves 0->10 smoothly; p2 jumps 10->50 >8m so snaps on respawn)
	var mid_sample := MatchReplayManager.sample_players_at_time(loaded, 0.5)
	_check(absf(mid_sample["1"]["pos"].x - 5.0) < 0.1, "linear position interpolation at t=0.5")
	_check(absf(mid_sample["2"]["pos"].x - 50.0) < 0.1, "respawn teleport >8m snaps cleanly instead of streaking")

	var ev_types: Array[String] = []
	for ev: Dictionary in loaded["events"]:
		ev_types.append(str(ev["type"]))
	_check("match_start" in ev_types and "kill" in ev_types and "score" in ev_types and "respawn" in ev_types and "disconnect" in ev_types and "match_end" in ev_types, "all core event types recorded")


func _test_corruption_and_retention() -> void:
	# Corruption handling
	var corrupt_path := _test_dir.path_join("corrupt.vsrep")
	var f := FileAccess.open(corrupt_path, FileAccess.WRITE)
	f.store_string("NOT_A_VALID_REPLAY_FILE")
	f.close()
	var bad := MatchReplayManager.load_replay(corrupt_path)
	_check(bad.is_empty(), "corrupted replay returns empty dict safely")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(corrupt_path))

	# Retention limit & deletion
	var prev_max := int(ConfigManager.get_value("replay", "max_replays", 12))
	ConfigManager.set_value("replay", "max_replays", 3, false)
	for i in range(5):
		var d := {
			"version": 1,
			"match_id": "ret_%d" % i,
			"map_id": "arena_01",
			"map_name": "DUSTYARD",
			"game_mode": 0,
			"is_online": false,
			"started_at_unix": 1000 + i,
			"duration_sec": 5.0,
			"winner_title": "TEST",
			"players": {},
			"snapshots": [{"t": 0.0, "p": {}}],
			"events": [],
		}
		MatchReplayManager.save_replay(d)
	var listed := MatchReplayManager.list_replays()
	_check(listed.size() == 3, "replay retention limit prunes oldest replays to max_replays=3")
	_check(MatchReplayManager.delete_replay("ret_4"), "delete_replay removes specified replay")
	_check(MatchReplayManager.list_replays().size() == 2, "list_replays reflects deletion")
	ConfigManager.set_value("replay", "max_replays", prev_max, false)


func _test_all_four_maps_and_trails() -> void:
	var hbv := HoloBattlefieldViewScript.new()
	add_child(hbv)
	await get_tree().process_frame

	for map_id: String in MapRegistry.ORDERED_IDS:
		var rep := {
			"version": 1,
			"match_id": "map_%s" % map_id,
			"map_id": map_id,
			"map_name": str(MapRegistry.get_map_info(map_id).get("name", map_id)),
			"game_mode": NetworkProtocol.GameMode.DEATHMATCH,
			"is_online": false,
			"started_at_unix": 2000,
			"duration_sec": 2.0,
			"winner_title": "FFA WIN",
			"players": {
				"1": {"peer_id": 1, "name": "Pilot", "operator_id": "op_nova_f", "team_id": 0, "is_bot": false, "kills": 1, "deaths": 0, "score": 100},
				"100": {"peer_id": 100, "name": "Bot #1", "operator_id": "op_atlas_m", "team_id": 0, "is_bot": true, "kills": 0, "deaths": 1, "score": 0},
			},
			"snapshots": [
				{"t": 0.0, "p": {"1": [0.0, 0.0, 0.0, 0.0, 1, 0], "100": [5.0, 0.0, 5.0, 1.0, 1, 0]}},
				{"t": 2.0, "p": {"1": [4.0, 0.0, 4.0, 0.5, 1, 0], "100": [8.0, 0.0, 6.0, 1.2, 1, 0]}},
			],
			"events": [],
		}
		hbv.load_replay_battlefield(rep)
		_check(hbv._map_root.get_child_count() > 2, "HoloBattlefieldView builds 3D holo map for %s" % map_id)

	hbv.select_player("1")
	hbv.set_trail_mode(HoloBattlefieldViewScript.TrailMode.SELECTED_ONLY)
	_check(hbv._player_trails["1"]["mesh_inst"].visible and not hbv._player_trails["100"]["mesh_inst"].visible, "SELECTED_ONLY trail mode isolates focused player trail")
	hbv.set_trail_mode(HoloBattlefieldViewScript.TrailMode.OFF)
	_check(not hbv._player_trails["1"]["mesh_inst"].visible, "OFF trail mode hides all trails")
	hbv.set_trail_mode(HoloBattlefieldViewScript.TrailMode.ALL)
	hbv.set_player_trail_visible("100", false)
	_check(not hbv.is_player_trail_visible("100"), "per-player trail visibility toggle works")

	hbv.cleanup_battlefield()
	await get_tree().process_frame
	_check(hbv._player_markers.is_empty() and hbv._player_trails.is_empty(), "cleanup_battlefield releases markers and trails")
	hbv.queue_free()


func _test_offline_match_recording() -> void:
	GameStateManager.set_match_settings({"game_mode": NetworkProtocol.GameMode.DEATHMATCH, "bot_count": 2, "duration_sec": 60.0, "kill_limit": 5})
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	var arena := load("res://scenes/maps/dustyard/dustyard.tscn").instantiate() as ArenaMap
	add_child(arena)
	for _i in range(8):
		await get_tree().physics_frame
	_check(MatchReplayManager.is_recording, "offline ArenaMap starts MatchReplayManager recording")
	_check((MatchReplayManager._active_replay.get("snapshots", []) as Array).size() >= 1, "offline match captures initial snapshots")
	arena.match_manager.end_match()
	_check(not MatchReplayManager.is_recording and not MatchReplayManager.last_completed_match_id.is_empty(), "ending offline match saves replay and sets last_completed_match_id")
	arena.queue_free()
	await get_tree().process_frame


func _test_ui_integration() -> void:
	var hud: Node = (load("res://scenes/ui/touch_hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	await get_tree().process_frame
	_check(hud.get_node_or_null("Root/ScoreboardOverlay/Panel/VBox/ButtonsRow/HoloWarRoomButton") != null, "TouchHUD ScoreboardOverlay has OPEN HOLO WAR ROOM button")
	hud.queue_free()

	var mm: Node = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	add_child(mm)
	await get_tree().process_frame
	_check(mm.get_node_or_null("CenterBox/HoloWarRoomButton") != null, "MainMenu has HOLO WAR ROOM button")
	mm.queue_free()

	var wr: Node = (load("res://scenes/ui/holo_war_room.tscn") as PackedScene).instantiate()
	add_child(wr)
	await get_tree().process_frame
	_check(not wr._current_replay.is_empty(), "HoloWarRoom UI loads latest recorded match automatically")
	wr.queue_free()
	await get_tree().process_frame
