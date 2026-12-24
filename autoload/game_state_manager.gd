extends Node
## Controls top-level application and match lifecycle states.

enum State {
	BOOT,
	MAIN_MENU,
	LOBBY,
	LOADING,
	PLAYING_OFFLINE,
	PLAYING_ONLINE,
	PAUSED,
	MATCH_END,
}

signal state_changed(previous_state: State, new_state: State)
signal pause_toggled(is_paused: bool)

var current_state: State = State.BOOT
var previous_state: State = State.BOOT
var is_dedicated_server: bool = false
var splash_shown: bool = false
var selected_map_id: String = "arena_01"
var match_settings: Dictionary = {
	"game_mode": NetworkProtocol.GameMode.DEATHMATCH,
	"duration_sec": 180.0,
	"kill_limit": 25,
	"bot_count": 12,
	"bot_difficulty": "medium",
	"friendly_fire": false,
}


func _ready() -> void:
	is_dedicated_server = _detect_headless_server()
	if is_dedicated_server:
		print("[GameStateManager] Running in dedicated server mode.")


func transition_to(new_state: State) -> void:
	if new_state == current_state:
		return
	previous_state = current_state
	current_state = new_state
	state_changed.emit(previous_state, current_state)


func set_paused(paused: bool) -> void:
	if is_dedicated_server:
		return
	if paused and (current_state == State.PLAYING_OFFLINE or current_state == State.PLAYING_ONLINE):
		transition_to(State.PAUSED)
		if current_state == State.PAUSED and previous_state == State.PLAYING_OFFLINE:
			get_tree().paused = true
		pause_toggled.emit(true)
	elif not paused and current_state == State.PAUSED:
		get_tree().paused = false
		transition_to(previous_state)
		pause_toggled.emit(false)


func set_selected_map(map_id: String) -> bool:
	if not MapRegistry.is_valid_map(map_id):
		return false
	selected_map_id = map_id
	return true


func set_match_settings(cfg: Dictionary) -> Dictionary:
	var mode_val := int(cfg.get("game_mode", match_settings["game_mode"]))
	if mode_val != NetworkProtocol.GameMode.DEATHMATCH and mode_val != NetworkProtocol.GameMode.TEAM_DEATHMATCH:
		mode_val = NetworkProtocol.GameMode.DEATHMATCH
	var dur := clampf(float(cfg.get("duration_sec", match_settings["duration_sec"])), 30.0, 900.0)
	var klimit := clampi(int(cfg.get("kill_limit", match_settings["kill_limit"])), 5, 100)
	var bcount := clampi(int(cfg.get("bot_count", match_settings["bot_count"])), 0, 16)
	var bdiff := str(cfg.get("bot_difficulty", match_settings["bot_difficulty"])).to_lower().strip_edges()
	if not (bdiff in ["easy", "medium", "hard"]):
		bdiff = "medium"
	var ff := bool(cfg.get("friendly_fire", match_settings["friendly_fire"]))
	match_settings = {
		"game_mode": mode_val,
		"duration_sec": dur,
		"kill_limit": klimit,
		"bot_count": bcount,
		"bot_difficulty": bdiff,
		"friendly_fire": ff,
	}
	return match_settings.duplicate()


func is_in_match() -> bool:
	return current_state in [State.PLAYING_OFFLINE, State.PLAYING_ONLINE, State.PAUSED]


func _detect_headless_server() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var args := OS.get_cmdline_args()
	var user_args := OS.get_cmdline_user_args()
	return "--server" in args or "--server" in user_args
