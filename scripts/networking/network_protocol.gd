class_name NetworkProtocol
extends RefCounted
## Shared networking constants and server-authoritative validation helpers.

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 16
const SNAPSHOT_RATE_HZ := 20

enum GameMode {
	DEATHMATCH,
	TEAM_DEATHMATCH,
}

enum MatchPhase {
	WAITING_FOR_PLAYERS,
	COUNTDOWN,
	IN_PROGRESS,
	POST_MATCH,
}


static func is_valid_move_input(vec: Vector2) -> bool:
	return vec.is_finite() and vec.length_squared() <= 1.05


static func is_valid_position(pos: Vector3, bounds_radius: float = 250.0) -> bool:
	return pos.is_finite() and pos.length() <= bounds_radius
