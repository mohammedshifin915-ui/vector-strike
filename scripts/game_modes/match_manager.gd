class_name MatchManager
extends Node
## Server-authoritative match lifecycle controller (supports DM, TDM, and offline).

signal phase_changed(new_phase: NetworkProtocol.MatchPhase)
signal match_timer_updated(seconds_remaining: float)

@export var game_mode: NetworkProtocol.GameMode = NetworkProtocol.GameMode.DEATHMATCH
@export var match_duration_seconds: float = 300.0
@export var countdown_seconds: float = 5.0

var current_phase: NetworkProtocol.MatchPhase = NetworkProtocol.MatchPhase.WAITING_FOR_PLAYERS
var time_remaining: float = 0.0
var scores: Dictionary = {} # peer_id -> { "kills": int, "deaths": int, "score": int }


func start_countdown() -> void:
	if not _has_authority():
		return
	current_phase = NetworkProtocol.MatchPhase.COUNTDOWN
	time_remaining = countdown_seconds
	phase_changed.emit(current_phase)


func start_match() -> void:
	if not _has_authority():
		return
	current_phase = NetworkProtocol.MatchPhase.IN_PROGRESS
	time_remaining = match_duration_seconds
	phase_changed.emit(current_phase)


func end_match() -> void:
	if not _has_authority():
		return
	current_phase = NetworkProtocol.MatchPhase.POST_MATCH
	time_remaining = 0.0
	phase_changed.emit(current_phase)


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
