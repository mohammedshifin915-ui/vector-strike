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


static func is_valid_public_endpoint(addr: String) -> bool:
	var clean := addr.strip_edges().to_lower()
	if clean.is_empty() or clean.contains(" "):
		return false
	if clean == "0.0.0.0" or clean == "localhost" or clean == "::1":
		return false
	if clean.begins_with("127.") or clean.begins_with("169.254.") or clean.begins_with("10.") or clean.begins_with("192.168."):
		return false
	if clean.begins_with("172."):
		var parts := clean.split(".")
		if parts.size() >= 2 and parts[1].is_valid_int():
			var second := int(parts[1])
			if second >= 16 and second <= 31:
				return false
	return clean.contains(".")
