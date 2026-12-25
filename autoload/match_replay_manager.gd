extends Node
## Lightweight match replay recorder, compact storage manager, and playback interpolator.
## Records authoritative 5 Hz player snapshots and match events with minimal CPU/memory overhead.

signal recording_started(match_id: String)
signal recording_finished(match_id: String, replay_path: String)
signal replay_received(match_id: String)
signal replay_list_changed

const REPLAY_DIR := "user://replays"
const REPLAY_EXT := ".vsrep"
const FORMAT_VERSION := 1
const SNAPSHOT_INTERVAL_SEC := 0.20 # 5 Hz: smooth interpolation with minimal mobile overhead
const DEFAULT_MAX_REPLAYS := 12
const MAX_SNAPSHOTS_PER_MATCH := 6000 # 20 min @ 5 Hz safety cap
const MAX_NETWORK_REPLAY_BYTES := 524288 # 512 KB cap for reliable RPC transfer

var is_recording: bool = false
var last_completed_match_id: String = ""
var return_scene_path: String = "res://scenes/ui/main_menu.tscn"

var _active_replay: Dictionary = {}
var _sample_accum: float = 0.0
var _elapsed_sec: float = 0.0
var _last_team_scores: Dictionary = {1: 0, 2: 0}
var _replay_dir_override: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ensure_replay_dir()


func _physics_process(delta: float) -> void:
	if not is_recording:
		return
	_elapsed_sec += delta
	_sample_accum += delta
	if _sample_accum >= SNAPSHOT_INTERVAL_SEC:
		_sample_accum = fmod(_sample_accum, SNAPSHOT_INTERVAL_SEC)
		_capture_snapshot()


func is_replay_enabled() -> bool:
	return bool(ConfigManager.get_value("replay", "enabled", true))


func get_max_replays() -> int:
	return clampi(int(ConfigManager.get_value("replay", "max_replays", DEFAULT_MAX_REPLAYS)), 1, 50)


func get_replay_dir() -> String:
	return _replay_dir_override if not _replay_dir_override.is_empty() else REPLAY_DIR


func set_replay_dir_override(dir_path: String) -> void:
	_replay_dir_override = dir_path
	_ensure_replay_dir()


func begin_recording(map_id: String, map_name: String, game_mode: int, is_online: bool) -> String:
	if not is_replay_enabled():
		is_recording = false
		return ""
	var unix_now := int(Time.get_unix_time_from_system())
	var mid := "vs_%d_%04d" % [unix_now, randi() % 10000]
	_elapsed_sec = 0.0
	_sample_accum = 0.0
	_last_team_scores = {1: 0, 2: 0}
	_active_replay = {
		"version": FORMAT_VERSION,
		"match_id": mid,
		"map_id": map_id,
		"map_name": map_name,
		"game_mode": game_mode,
		"is_online": is_online,
		"started_at_unix": unix_now,
		"duration_sec": 0.0,
		"winner_title": "",
		"players": {},
		"snapshots": [],
		"events": [
			{
				"t": 0.0,
				"type": "match_start",
				"actor_id": 0,
				"target_id": 0,
				"label": "Match Started (%s)" % ("TDM" if game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH else "FFA"),
				"pos": [0.0, 0.0, 0.0],
				"team_scores": [0, 0],
			}
		],
	}
	is_recording = true
	for p_node: Node in PlayerManager.get_all_players():
		if p_node is PlayerController:
			register_player_actor(p_node as PlayerController)
	_capture_snapshot()
	recording_started.emit(mid)
	return mid


func register_player_actor(actor: PlayerController, display_name: String = "") -> void:
	if not is_recording or actor == null:
		return
	var key := str(actor.peer_id)
	var op_id := str(actor.customization.get("character_id", "op_vanguard_m"))
	var resolved_name := display_name
	if resolved_name.is_empty():
		resolved_name = ("BOT-%d" % actor.peer_id) if actor.is_bot else str(PlayerManager.local_profile.get("display_name", "Pilot %d" % actor.peer_id))
	var players: Dictionary = _active_replay["players"]
	if not players.has(key):
		players[key] = {
			"peer_id": actor.peer_id,
			"name": resolved_name,
			"operator_id": op_id,
			"team_id": actor.team_id,
			"is_bot": actor.is_bot,
			"kills": 0,
			"deaths": 0,
			"score": 0,
			"disconnected_at": -1.0,
		}
	else:
		players[key]["operator_id"] = op_id
		players[key]["team_id"] = actor.team_id
		if not display_name.is_empty():
			players[key]["name"] = display_name


func record_kill_event(killer_id: int, victim_id: int, killer_name: String, victim_name: String, team_scores: Dictionary) -> void:
	if not is_recording:
		return
	var t := _round_time(_elapsed_sec)
	var v_pos := _get_actor_pos_arr(victim_id)
	var b_score := int(team_scores.get(1, _last_team_scores.get(1, 0)))
	var r_score := int(team_scores.get(2, _last_team_scores.get(2, 0)))
	var events: Array = _active_replay["events"]
	events.append({
		"t": t,
		"type": "kill",
		"actor_id": killer_id,
		"target_id": victim_id,
		"label": "%s eliminated %s" % [killer_name, victim_name],
		"pos": v_pos,
		"team_scores": [b_score, r_score],
	})
	if b_score != int(_last_team_scores.get(1, 0)) or r_score != int(_last_team_scores.get(2, 0)):
		_last_team_scores = {1: b_score, 2: r_score}
		events.append({
			"t": t,
			"type": "score",
			"actor_id": killer_id,
			"target_id": 0,
			"label": "Score Update: BLUE %d - %d RED" % [b_score, r_score],
			"pos": v_pos,
			"team_scores": [b_score, r_score],
		})


func record_respawn_event(peer_id: int, world_pos: Vector3) -> void:
	if not is_recording:
		return
	var pname := _get_player_name(peer_id)
	var events: Array = _active_replay["events"]
	events.append({
		"t": _round_time(_elapsed_sec),
		"type": "respawn",
		"actor_id": peer_id,
		"target_id": 0,
		"label": "%s deployed" % pname,
		"pos": [_r2(world_pos.x), _r2(world_pos.y), _r2(world_pos.z)],
		"team_scores": [int(_last_team_scores.get(1, 0)), int(_last_team_scores.get(2, 0))],
	})


func record_disconnect_event(peer_id: int) -> void:
	if not is_recording:
		return
	var key := str(peer_id)
	var players: Dictionary = _active_replay.get("players", {})
	if players.has(key):
		players[key]["disconnected_at"] = _round_time(_elapsed_sec)
	var events: Array = _active_replay["events"]
	events.append({
		"t": _round_time(_elapsed_sec),
		"type": "disconnect",
		"actor_id": peer_id,
		"target_id": 0,
		"label": "%s disconnected" % _get_player_name(peer_id),
		"pos": _get_actor_pos_arr(peer_id),
		"team_scores": [int(_last_team_scores.get(1, 0)), int(_last_team_scores.get(2, 0))],
	})


func finish_recording(winner_title: String, final_scores: Dictionary, final_team_scores: Dictionary, broadcast_to_peers: bool = true) -> String:
	if not is_recording:
		return ""
	_capture_snapshot()
	is_recording = false
	var t := _round_time(_elapsed_sec)
	_active_replay["duration_sec"] = maxf(t, 0.2)
	_active_replay["winner_title"] = winner_title

	var players: Dictionary = _active_replay["players"]
	for pid_var: Variant in final_scores.keys():
		var entry: Dictionary = final_scores[pid_var]
		var key := str(pid_var)
		if not players.has(key):
			players[key] = {
				"peer_id": int(pid_var),
				"name": str(entry.get("name", "Pilot %s" % key)),
				"operator_id": "op_vanguard_m",
				"team_id": int(entry.get("team_id", 0)),
				"is_bot": false,
				"kills": 0,
				"deaths": 0,
				"score": 0,
				"disconnected_at": -1.0,
			}
		players[key]["name"] = str(entry.get("name", players[key]["name"]))
		players[key]["team_id"] = int(entry.get("team_id", players[key]["team_id"]))
		players[key]["kills"] = int(entry.get("kills", 0))
		players[key]["deaths"] = int(entry.get("deaths", 0))
		players[key]["score"] = int(entry.get("score", 0))

	var b_score := int(final_team_scores.get(1, _last_team_scores.get(1, 0)))
	var r_score := int(final_team_scores.get(2, _last_team_scores.get(2, 0)))
	var events: Array = _active_replay["events"]
	events.append({
		"t": t,
		"type": "match_end",
		"actor_id": 0,
		"target_id": 0,
		"label": winner_title if not winner_title.is_empty() else "Match Complete",
		"pos": [0.0, 0.0, 0.0],
		"team_scores": [b_score, r_score],
	})

	var mid := str(_active_replay["match_id"])
	var saved_path := save_replay(_active_replay)
	if not saved_path.is_empty():
		last_completed_match_id = mid
		recording_finished.emit(mid, saved_path)

	if broadcast_to_peers and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		var payload := _encode_replay_bytes(_active_replay)
		if not payload.is_empty() and payload.size() <= MAX_NETWORK_REPLAY_BYTES:
			client_receive_match_replay.rpc(mid, payload)

	return saved_path


func abort_recording() -> void:
	if not is_recording:
		return
	if _elapsed_sec >= 1.5 and (_active_replay.get("snapshots", []) as Array).size() >= 2:
		finish_recording("MATCH ENDED EARLY", {}, _last_team_scores, false)
	else:
		is_recording = false
		_active_replay.clear()


func save_replay(replay_data: Dictionary) -> String:
	if not _validate_replay_dict(replay_data):
		return ""
	_ensure_replay_dir()
	var mid := str(replay_data["match_id"])
	var path := get_replay_dir().path_join("%s%s" % [mid, REPLAY_EXT])
	var bytes := _encode_replay_bytes(replay_data)
	if bytes.is_empty():
		return ""
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	_prune_old_replays()
	replay_list_changed.emit()
	return path


func load_replay(match_id_or_path: String) -> Dictionary:
	var path := match_id_or_path
	if not path.ends_with(REPLAY_EXT):
		path = get_replay_dir().path_join("%s%s" % [match_id_or_path, REPLAY_EXT])
	if not FileAccess.file_exists(path):
		return {}
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.is_empty():
		return {}
	return _decode_replay_bytes(raw)


func list_replays() -> Array[Dictionary]:
	_ensure_replay_dir()
	var out: Array[Dictionary] = []
	var d := DirAccess.open(get_replay_dir())
	if d == null:
		return out
	d.list_dir_begin()
	var fname := d.get_next()
	while not fname.is_empty():
		if not d.current_is_dir() and fname.ends_with(REPLAY_EXT):
			var data := load_replay(get_replay_dir().path_join(fname))
			if not data.is_empty():
				out.append({
					"match_id": str(data["match_id"]),
					"map_id": str(data["map_id"]),
					"map_name": str(data.get("map_name", data["map_id"])),
					"game_mode": int(data.get("game_mode", 0)),
					"is_online": bool(data.get("is_online", false)),
					"started_at_unix": int(data.get("started_at_unix", 0)),
					"duration_sec": float(data.get("duration_sec", 0.0)),
					"winner_title": str(data.get("winner_title", "")),
					"player_count": (data.get("players", {}) as Dictionary).size(),
					"path": get_replay_dir().path_join(fname),
				})
		fname = d.get_next()
	d.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["started_at_unix"]) > int(b["started_at_unix"])
	)
	return out


func delete_replay(match_id: String) -> bool:
	var path := get_replay_dir().path_join("%s%s" % [match_id, REPLAY_EXT])
	if not FileAccess.file_exists(path):
		return false
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if err == OK:
		if last_completed_match_id == match_id:
			last_completed_match_id = ""
		replay_list_changed.emit()
		return true
	return false


static func sample_players_at_time(replay_data: Dictionary, t: float) -> Dictionary:
	## Interpolates all recorded player transforms at playback timestamp `t`.
	var snaps: Array = replay_data.get("snapshots", [])
	if snaps.is_empty():
		return {}
	var clamped_t := clampf(t, 0.0, float(replay_data.get("duration_sec", 0.0)))
	if snaps.size() == 1 or clamped_t <= float(snaps[0].get("t", 0.0)):
		return _unpack_snapshot(snaps[0])
	var last_idx := snaps.size() - 1
	if clamped_t >= float(snaps[last_idx].get("t", 0.0)):
		return _unpack_snapshot(snaps[last_idx])

	# Binary search for bracketing frames
	var lo := 0
	var hi := last_idx
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if float(snaps[mid].get("t", 0.0)) <= clamped_t:
			lo = mid
		else:
			hi = mid

	var f0: Dictionary = snaps[lo]
	var f1: Dictionary = snaps[hi]
	var t0 := float(f0.get("t", 0.0))
	var t1 := float(f1.get("t", t0 + 0.001))
	var alpha := clampf((clamped_t - t0) / maxf(0.0001, t1 - t0), 0.0, 1.0)

	var p0: Dictionary = f0.get("p", {})
	var p1: Dictionary = f1.get("p", {})
	var result := {}
	for key: String in p0.keys():
		var a0: Array = p0[key]
		if a0.size() < 6:
			continue
		var pos0 := Vector3(float(a0[0]), float(a0[1]), float(a0[2]))
		var yaw0 := float(a0[3])
		var alive0 := int(a0[4]) == 1
		var posture0 := int(a0[5])
		if p1.has(key):
			var a1: Array = p1[key]
			if a1.size() >= 6:
				var pos1 := Vector3(float(a1[0]), float(a1[1]), float(a1[2]))
				# Snap across respawn teleports (>35 m/s jump) instead of streaking across map
				var dt_seg := maxf(0.05, t1 - t0)
				var is_teleport := (pos0.distance_to(pos1) / dt_seg) > 35.0
				var pos := pos1 if is_teleport else pos0.lerp(pos1, alpha)
				var yaw := lerp_angle(yaw0, float(a1[3]), alpha)
				result[key] = {
					"pos": pos,
					"yaw": yaw,
					"alive": alive0 if alpha < 0.5 else (int(a1[4]) == 1),
					"posture": posture0 if alpha < 0.5 else int(a1[5]),
				}
				continue
		result[key] = {"pos": pos0, "yaw": yaw0, "alive": alive0, "posture": posture0}
	return result


@rpc("authority", "call_remote", "reliable")
func client_receive_match_replay(match_id: String, compressed_bytes: PackedByteArray) -> void:
	if multiplayer.is_server():
		return
	var decoded := _decode_replay_bytes(compressed_bytes)
	if decoded.is_empty():
		return
	var saved := save_replay(decoded)
	if not saved.is_empty():
		last_completed_match_id = match_id
		replay_received.emit(match_id)


func _capture_snapshot() -> void:
	var snaps: Array = _active_replay.get("snapshots", [])
	if snaps.size() >= MAX_SNAPSHOTS_PER_MATCH:
		return
	var frame_players := {}
	for p_node: Node in PlayerManager.get_all_players():
		if not (p_node is PlayerController):
			continue
		var pc := p_node as PlayerController
		var alive := 1 if (pc.health_component == null or not pc.health_component.is_dead) else 0
		var pos := pc.global_position
		var yaw := pc.visual_root.rotation.y if pc.visual_root != null else pc.rotation.y
		frame_players[str(pc.peer_id)] = [
			_r2(pos.x), _r2(pos.y), _r2(pos.z),
			_r3(yaw), alive, pc.current_posture
		]
	snaps.append({"t": _round_time(_elapsed_sec), "p": frame_players})


func _encode_replay_bytes(data: Dictionary) -> PackedByteArray:
	var json_str := JSON.stringify(data)
	var raw := json_str.to_utf8_buffer()
	var comp := raw.compress(FileAccess.COMPRESSION_GZIP)
	var out := PackedByteArray()
	out.append_array("VSRP".to_ascii_buffer())
	out.resize(8)
	out.encode_u32(4, raw.size())
	out.append_array(comp)
	return out


func _decode_replay_bytes(raw: PackedByteArray) -> Dictionary:
	if raw.size() < 12:
		return {}
	if raw.slice(0, 4).get_string_from_ascii() != "VSRP":
		return {}
	var orig_size := raw.decode_u32(4)
	if orig_size <= 0 or orig_size > 16 * 1024 * 1024:
		return {}
	var decompressed := raw.slice(8).decompress(orig_size, FileAccess.COMPRESSION_GZIP)
	if decompressed.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(decompressed.get_string_from_utf8())
	if not (parsed is Dictionary):
		return {}
	var dict := parsed as Dictionary
	return dict if _validate_replay_dict(dict) else {}


func _validate_replay_dict(d: Dictionary) -> bool:
	if int(d.get("version", 0)) != FORMAT_VERSION:
		return false
	for req_key: String in ["match_id", "map_id", "players", "snapshots", "events"]:
		if not d.has(req_key):
			return false
	if not (d["players"] is Dictionary) or not (d["snapshots"] is Array) or not (d["events"] is Array):
		return false
	return not str(d["match_id"]).is_empty() and MapRegistry.is_valid_map(str(d["map_id"]))


func _prune_old_replays() -> void:
	var all_replays := list_replays()
	var limit := get_max_replays()
	while all_replays.size() > limit:
		var oldest: Dictionary = all_replays.pop_back()
		var p := str(oldest.get("path", ""))
		if not p.is_empty() and FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _ensure_replay_dir() -> void:
	var dir_path := get_replay_dir()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir_path)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))


func _get_actor_pos_arr(peer_id: int) -> Array:
	var p := PlayerManager.get_player(peer_id)
	if p is Node3D:
		var v := (p as Node3D).global_position
		return [_r2(v.x), _r2(v.y), _r2(v.z)]
	return [0.0, 0.0, 0.0]


func _get_player_name(peer_id: int) -> String:
	var players: Dictionary = _active_replay.get("players", {})
	var key := str(peer_id)
	if players.has(key):
		return str(players[key].get("name", "Pilot %d" % peer_id))
	return "Pilot %d" % peer_id


static func _unpack_snapshot(frame: Dictionary) -> Dictionary:
	var p: Dictionary = frame.get("p", {})
	var out := {}
	for key: String in p.keys():
		var a: Array = p[key]
		if a.size() >= 6:
			out[key] = {
				"pos": Vector3(float(a[0]), float(a[1]), float(a[2])),
				"yaw": float(a[3]),
				"alive": int(a[4]) == 1,
				"posture": int(a[5]),
			}
	return out


static func _round_time(t: float) -> float:
	return snappedf(t, 0.01)


static func _r2(v: float) -> float:
	return snappedf(v, 0.01)


static func _r3(v: float) -> float:
	return snappedf(v, 0.001)
