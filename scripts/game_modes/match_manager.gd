class_name MatchManager
extends Node
## Server-authoritative match lifecycle controller (supports DM, TDM, and offline).

signal phase_changed(new_phase: NetworkProtocol.MatchPhase)
signal match_timer_updated(seconds_remaining: float)
signal scoreboard_updated(entries: Array)
signal kill_recorded(killer_id: int, victim_id: int, killer_name: String, victim_name: String)

@export var game_mode: NetworkProtocol.GameMode = NetworkProtocol.GameMode.DEATHMATCH
@export var match_duration_seconds: float = 180.0
@export var countdown_seconds: float = 5.0

var current_phase: NetworkProtocol.MatchPhase = NetworkProtocol.MatchPhase.WAITING_FOR_PLAYERS
var time_remaining: float = 0.0
var scores: Dictionary = {} # peer_id -> { "peer_id": int, "name": String, "kills": int, "deaths": int, "score": int }


func register_participant(pid: int, display_name: String) -> void:
	if not scores.has(pid):
		scores[pid] = {
			"peer_id": pid,
			"name": display_name,
			"kills": 0,
			"deaths": 0,
			"score": 0,
		}
	else:
		scores[pid]["name"] = display_name
	scoreboard_updated.emit(get_sorted_scoreboard())


func record_kill(killer_peer_id: int, victim_peer_id: int) -> void:
	if not _has_authority():
		return
	if not scores.has(victim_peer_id):
		register_participant(victim_peer_id, "Player %d" % victim_peer_id)
	scores[victim_peer_id]["deaths"] = int(scores[victim_peer_id]["deaths"]) + 1

	var killer_name := "Environment"
	if killer_peer_id != 0 and killer_peer_id != victim_peer_id:
		if not scores.has(killer_peer_id):
			register_participant(killer_peer_id, "Player %d" % killer_peer_id)
		scores[killer_peer_id]["kills"] = int(scores[killer_peer_id]["kills"]) + 1
		scores[killer_peer_id]["score"] = int(scores[killer_peer_id]["score"]) + 100
		killer_name = str(scores[killer_peer_id]["name"])

	var victim_name := str(scores[victim_peer_id]["name"])
	kill_recorded.emit(killer_peer_id, victim_peer_id, killer_name, victim_name)
	scoreboard_updated.emit(get_sorted_scoreboard())
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_scoreboard.rpc(scores)
		client_notify_kill.rpc(killer_peer_id, victim_peer_id, killer_name, victim_name)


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
	current_phase = NetworkProtocol.MatchPhase.IN_PROGRESS
	time_remaining = match_duration_seconds
	phase_changed.emit(current_phase)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_match_phase.rpc(int(current_phase), time_remaining)


func end_match() -> void:
	if not _has_authority():
		return
	current_phase = NetworkProtocol.MatchPhase.POST_MATCH
	time_remaining = 0.0
	phase_changed.emit(current_phase)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_scoreboard.rpc(scores)
		client_sync_match_phase.rpc(int(current_phase), 0.0)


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
