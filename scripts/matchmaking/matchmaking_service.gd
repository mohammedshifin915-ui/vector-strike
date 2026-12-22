class_name MatchmakingService
extends Node
## Coordinates matchmaking queue tickets and lobby discovery via Supabase.

signal queue_joined(ticket_id: String)
signal queue_cancelled
signal match_found(lobby_info: Dictionary)
signal matchmaking_error(reason: String)

var _active_ticket_id: String = ""
var _is_queued: bool = false


func is_queued() -> bool:
	return _is_queued


func get_active_ticket_id() -> String:
	return _active_ticket_id


func request_match(game_mode: String, region: String) -> Error:
	if _is_queued:
		return ERR_ALREADY_IN_USE
	if game_mode not in ["deathmatch", "team_deathmatch"]:
		matchmaking_error.emit("Unsupported game mode: %s" % game_mode)
		return ERR_INVALID_PARAMETER

	# Phase 1 interface: actual live REST/Realtime dispatch requires configured Supabase project.
	_is_queued = true
	_active_ticket_id = "pending-%s-%s" % [game_mode, region]
	queue_joined.emit(_active_ticket_id)
	return OK


func cancel_match() -> void:
	_is_queued = false
	_active_ticket_id = ""
	queue_cancelled.emit()
