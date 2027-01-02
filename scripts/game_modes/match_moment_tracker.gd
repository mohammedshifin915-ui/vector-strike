class_name MatchMomentTracker
extends Node
## Tracks high-impact gameplay moments (multi-kills, comebacks, clutches,
## objectives, MVP, and victory/defeat) from MatchManager events.

signal moment_triggered(moment_id: String, title: String, subtitle: String, accent: Color, is_local: bool)

const MULTI_KILL_WINDOW_SEC := 5.5
const VfxPoolScript := preload("res://scripts/vfx/vfx_pool.gd")

var _match_manager: MatchManager
var _kill_timestamps: Dictionary = {} # peer_id -> Array[float]
var _max_deficit_seen: Dictionary = {} # team_or_peer -> int
var _comeback_awarded: Dictionary = {} # team_or_peer -> bool
var _clutch_count: int = 0
var _double_count: int = 0
var _triple_count: int = 0
var _elapsed: float = 0.0


func bind_match_manager(mm: MatchManager) -> void:
	if _match_manager == mm:
		return
	if _match_manager != null and is_instance_valid(_match_manager):
		if _match_manager.kill_recorded.is_connected(_on_kill_recorded):
			_match_manager.kill_recorded.disconnect(_on_kill_recorded)
		if _match_manager.phase_changed.is_connected(_on_phase_changed):
			_match_manager.phase_changed.disconnect(_on_phase_changed)
	_match_manager = mm
	_reset_state()
	if _match_manager != null:
		_match_manager.kill_recorded.connect(_on_kill_recorded)
		_match_manager.phase_changed.connect(_on_phase_changed)


func _reset_state() -> void:
	_kill_timestamps.clear()
	_max_deficit_seen.clear()
	_comeback_awarded.clear()
	_clutch_count = 0
	_double_count = 0
	_triple_count = 0
	_elapsed = 0.0


func _process(delta: float) -> void:
	_elapsed += delta


func get_session_moment_stats() -> Dictionary:
	return {
		"double_kills": _double_count,
		"triple_kills": _triple_count,
		"clutches": _clutch_count,
	}


func notify_objective_captured(actor_id: int, label: String, world_pos: Vector3 = Vector3.ZERO) -> void:
	var local_player := PlayerManager.get_local_player()
	var is_local: bool = (local_player != null and local_player.get("peer_id") == actor_id)
	moment_triggered.emit("objective_captured", "OBJECTIVE CAPTURED", label, Color(0.22, 0.88, 0.52), is_local)
	if world_pos != Vector3.ZERO and not GameStateManager.is_dedicated_server and is_inside_tree() and get_tree().current_scene != null:
		var pool := VfxPoolScript.get_or_create(get_tree().current_scene)
		if pool != null:
			pool.spawn_objective_fx(world_pos, Color(0.22, 0.88, 0.52))


func _on_kill_recorded(killer_id: int, _victim_id: int, killer_name: String, _victim_name: String) -> void:
	if killer_id == 0:
		return
	var local_player := PlayerManager.get_local_player()
	var local_id := int(local_player.get("peer_id")) if local_player != null else 1
	var is_local := (killer_id == local_id)

	# 1. Multi-kill window tracking
	var times: Array = _kill_timestamps.get(killer_id, [])
	var recent: Array = []
	for t: float in times:
		if _elapsed - t <= MULTI_KILL_WINDOW_SEC:
			recent.append(t)
	recent.append(_elapsed)
	_kill_timestamps[killer_id] = recent

	if recent.size() == 2:
		if is_local:
			_double_count += 1
		moment_triggered.emit("double_elimination", "DOUBLE ELIMINATION", "%s x2" % killer_name, Color(0.98, 0.72, 0.20), is_local)
	elif recent.size() >= 3:
		if is_local:
			_triple_count += 1
		moment_triggered.emit("triple_elimination", "TRIPLE ELIMINATION", "%s x%d" % [killer_name, recent.size()], Color(1.0, 0.36, 0.22), is_local)

	# 2. Clutch check (low HP < 35% or final 20s close match)
	if is_local and local_player != null:
		var hc := local_player.get_node_or_null("HealthComponent") as HealthComponent
		var low_hp := hc != null and not hc.is_dead and hc.current_health > 0.0 and (hc.current_health / maxf(1.0, hc.max_health)) < 0.35
		var late_game := _match_manager != null and _match_manager.time_remaining > 0.0 and _match_manager.time_remaining <= 20.0
		if low_hp or late_game:
			_clutch_count += 1
			moment_triggered.emit("clutch_moment", "CLUTCH MOMENT", "Low-HP / Final-Second Takedown", Color(0.32, 0.86, 1.0), true)

	# 3. Comeback check
	if _match_manager != null and _match_manager.game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
		var b := _match_manager.get_team_score(1)
		var r := _match_manager.get_team_score(2)
		_track_comeback(1, b - r, "BLUE TEAM")
		_track_comeback(2, r - b, "RED TEAM")


func _track_comeback(key: int, diff: int, label: String) -> void:
	if diff < 0:
		var prev_max := int(_max_deficit_seen.get(key, 0))
		if -diff > prev_max:
			_max_deficit_seen[key] = -diff
	elif diff >= 0 and int(_max_deficit_seen.get(key, 0)) >= 2 and not bool(_comeback_awarded.get(key, false)):
		_comeback_awarded[key] = true
		moment_triggered.emit("comeback", "COMEBACK", "%s rallies back!" % label, Color(0.35, 0.92, 0.68), true)


func _on_phase_changed(new_phase: NetworkProtocol.MatchPhase) -> void:
	if new_phase != NetworkProtocol.MatchPhase.POST_MATCH or _match_manager == null:
		return
	var sorted := _match_manager.get_sorted_scoreboard()
	if sorted.is_empty():
		return
	var mvp_entry: Dictionary = sorted[0]
	var mvp_name := str(mvp_entry.get("name", "Pilot"))
	var mvp_id := int(mvp_entry.get("peer_id", 0))
	var local_player := PlayerManager.get_local_player()
	var local_id := int(local_player.get("peer_id")) if local_player != null else 1
	moment_triggered.emit("team_mvp", "MATCH MVP", "%s (%d KILLS)" % [mvp_name.to_upper(), int(mvp_entry.get("kills", 0))], Color(1.0, 0.82, 0.24), mvp_id == local_id)
