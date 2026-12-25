class_name MatchManager
extends Node
## Server-authoritative match lifecycle controller (supports DM, TDM, and offline).

signal phase_changed(new_phase: NetworkProtocol.MatchPhase)
signal match_timer_updated(seconds_remaining: float)
signal scoreboard_updated(entries: Array)
signal team_scores_updated(team_scores: Dictionary)
signal kill_recorded(killer_id: int, victim_id: int, killer_name: String, victim_name: String)

@export var game_mode: NetworkProtocol.GameMode = NetworkProtocol.GameMode.DEATHMATCH
@export var match_duration_seconds: float = 180.0
@export var kill_limit: int = 25
@export var friendly_fire: bool = false
@export var countdown_seconds: float = 5.0

var current_phase: NetworkProtocol.MatchPhase = NetworkProtocol.MatchPhase.WAITING_FOR_PLAYERS
var time_remaining: float = 0.0
var scores: Dictionary = {} # peer_id -> { "peer_id": int, "name": String, "team_id": int, "kills": int, "deaths": int, "score": int }
var team_scores: Dictionary = {1: 0, 2: 0}
var winner_title: String = ""
var is_draw: bool = false


func configure(mode: int, duration_sec: float, k_limit: int, ff: bool = false) -> void:
	game_mode = mode as NetworkProtocol.GameMode
	match_duration_seconds = clampf(duration_sec, 30.0, 900.0)
	kill_limit = clampi(k_limit, 5, 100)
	friendly_fire = ff
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_match_config.rpc(int(game_mode), match_duration_seconds, kill_limit, friendly_fire)


func register_participant(pid: int, display_name: String, tid: int = 0) -> void:
	if not scores.has(pid):
		scores[pid] = {
			"peer_id": pid,
			"name": display_name,
			"team_id": tid,
			"kills": 0,
			"deaths": 0,
			"score": 0,
		}
	else:
		scores[pid]["name"] = display_name
		scores[pid]["team_id"] = tid
	scoreboard_updated.emit(get_sorted_scoreboard())


func record_kill(killer_peer_id: int, victim_peer_id: int) -> void:
	if not _has_authority() or current_phase == NetworkProtocol.MatchPhase.POST_MATCH:
		return
	if not scores.has(victim_peer_id):
		register_participant(victim_peer_id, "Player %d" % victim_peer_id, 0)
	scores[victim_peer_id]["deaths"] = int(scores[victim_peer_id]["deaths"]) + 1
	var victim_team := int(scores[victim_peer_id].get("team_id", 0))

	var killer_name := "Environment"
	var reached_limit := false
	if killer_peer_id != 0 and killer_peer_id != victim_peer_id:
		if not scores.has(killer_peer_id):
			register_participant(killer_peer_id, "Player %d" % killer_peer_id, 0)
		var killer_team := int(scores[killer_peer_id].get("team_id", 0))
		var same_team := game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH and killer_team > 0 and killer_team == victim_team
		if not same_team:
			scores[killer_peer_id]["kills"] = int(scores[killer_peer_id]["kills"]) + 1
			scores[killer_peer_id]["score"] = int(scores[killer_peer_id]["score"]) + 100
			if game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH and killer_team in [1, 2]:
				team_scores[killer_team] = int(team_scores.get(killer_team, 0)) + 1
				team_scores_updated.emit(team_scores)
				if int(team_scores[killer_team]) >= kill_limit:
					reached_limit = true
			elif int(scores[killer_peer_id]["kills"]) >= kill_limit:
				reached_limit = true
		killer_name = str(scores[killer_peer_id]["name"])

	var victim_name := str(scores[victim_peer_id]["name"])
	kill_recorded.emit(killer_peer_id, victim_peer_id, killer_name, victim_name)
	MatchReplayManager.record_kill_event(killer_peer_id, victim_peer_id, killer_name, victim_name, team_scores)
	scoreboard_updated.emit(get_sorted_scoreboard())
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_scoreboard.rpc(scores)
		client_sync_team_scores.rpc(team_scores)
		client_notify_kill.rpc(killer_peer_id, victim_peer_id, killer_name, victim_name)
	if reached_limit:
		end_match()


func get_team_score(tid: int) -> int:
	return int(team_scores.get(tid, 0))


func get_sorted_scoreboard() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for pid: Variant in scores.keys():
		list.append((scores[pid] as Dictionary).duplicate())
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)
	return list


func reset_scores() -> void:
	scores.clear()
	team_scores = {1: 0, 2: 0}
	winner_title = ""
	is_draw = false
	team_scores_updated.emit(team_scores)
	scoreboard_updated.emit([])


func start_countdown() -> void:
	if not _has_authority():
		return
	current_phase = NetworkProtocol.MatchPhase.COUNTDOWN
	time_remaining = countdown_seconds
	phase_changed.emit(current_phase)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_match_phase.rpc(int(current_phase), time_remaining)


func start_match() -> void:
	if not _has_authority():
		return
	team_scores = {1: 0, 2: 0}
	winner_title = ""
	is_draw = false
	current_phase = NetworkProtocol.MatchPhase.IN_PROGRESS
	time_remaining = match_duration_seconds
	team_scores_updated.emit(team_scores)
	phase_changed.emit(current_phase)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_match_config.rpc(int(game_mode), match_duration_seconds, kill_limit, friendly_fire)
		client_sync_team_scores.rpc(team_scores)
		client_sync_match_phase.rpc(int(current_phase), time_remaining)


func end_match() -> void:
	if not _has_authority() or current_phase == NetworkProtocol.MatchPhase.POST_MATCH:
		return
	_compute_winner()
	current_phase = NetworkProtocol.MatchPhase.POST_MATCH
	time_remaining = 0.0
	MatchReplayManager.finish_recording(winner_title, scores, team_scores, true)
	phase_changed.emit(current_phase)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_scoreboard.rpc(scores)
		client_sync_team_scores.rpc(team_scores)
		client_sync_winner.rpc(winner_title, is_draw)
		client_sync_match_phase.rpc(int(current_phase), 0.0)


func _compute_winner() -> void:
	is_draw = false
	if game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
		var blue := get_team_score(1)
		var red := get_team_score(2)
		if blue == red:
			is_draw = true
			winner_title = "DRAW — TIED MATCH (%d - %d)" % [blue, red]
		elif blue > red:
			winner_title = "BLUE TEAM WINS (%d - %d)" % [blue, red]
		else:
			winner_title = "RED TEAM WINS (%d - %d)" % [red, blue]
	else:
		var sorted := get_sorted_scoreboard()
		if sorted.is_empty():
			is_draw = true
			winner_title = "MATCH COMPLETE"
		elif sorted.size() >= 2 and int(sorted[0]["kills"]) == int(sorted[1]["kills"]) and int(sorted[0]["score"]) == int(sorted[1]["score"]):
			is_draw = true
			winner_title = "DRAW — TIED AT %d KILLS" % int(sorted[0]["kills"])
		else:
			winner_title = "%s WINS (%d KILLS)" % [str(sorted[0]["name"]).to_upper(), int(sorted[0]["kills"])]


func sync_state_to_peer(target_peer_id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	client_sync_match_config.rpc_id(target_peer_id, int(game_mode), match_duration_seconds, kill_limit, friendly_fire)
	client_sync_scoreboard.rpc_id(target_peer_id, scores)
	client_sync_team_scores.rpc_id(target_peer_id, team_scores)
	client_sync_winner.rpc_id(target_peer_id, winner_title, is_draw)
	client_sync_match_phase.rpc_id(target_peer_id, int(current_phase), time_remaining)


@rpc("authority", "call_remote", "reliable")
func client_sync_match_config(mode_val: int, dur_sec: float, k_limit: int, ff: bool) -> void:
	game_mode = mode_val as NetworkProtocol.GameMode
	match_duration_seconds = dur_sec
	kill_limit = k_limit
	friendly_fire = ff


@rpc("authority", "call_remote", "reliable")
func client_sync_team_scores(synced_teams: Dictionary) -> void:
	team_scores = synced_teams.duplicate()
	team_scores_updated.emit(team_scores)


@rpc("authority", "call_remote", "reliable")
func client_sync_winner(title: String, draw_flag: bool) -> void:
	winner_title = title
	is_draw = draw_flag


@rpc("authority", "call_remote", "reliable")
func client_sync_match_phase(phase_val: int, remaining: float) -> void:
	current_phase = phase_val as NetworkProtocol.MatchPhase
	time_remaining = remaining
	phase_changed.emit(current_phase)


@rpc("authority", "call_remote", "reliable")
func client_sync_scoreboard(synced_scores: Dictionary) -> void:
	scores = synced_scores.duplicate(true)
	scoreboard_updated.emit(get_sorted_scoreboard())


@rpc("authority", "call_remote", "reliable")
func client_notify_kill(killer_id: int, victim_id: int, killer_name: String, victim_name: String) -> void:
	kill_recorded.emit(killer_id, victim_id, killer_name, victim_name)


func _process(delta: float) -> void:
	if not _has_authority():
		return
	if current_phase == NetworkProtocol.MatchPhase.COUNTDOWN:
		time_remaining = maxf(0.0, time_remaining - delta)
		match_timer_updated.emit(time_remaining)
		if time_remaining <= 0.0:
			start_match()
	elif current_phase == NetworkProtocol.MatchPhase.IN_PROGRESS:
		time_remaining = maxf(0.0, time_remaining - delta)
		match_timer_updated.emit(time_remaining)
		if time_remaining <= 0.0:
			end_match()


func _has_authority() -> bool:
	return GameStateManager.is_dedicated_server \
		or not multiplayer.has_multiplayer_peer() \
		or multiplayer.is_server()
