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
var selected_map_id: String = "arena_01"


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


func is_in_match() -> bool:
	return current_state in [State.PLAYING_OFFLINE, State.PLAYING_ONLINE, State.PAUSED]


func _detect_headless_server() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var args := OS.get_cmdline_args()
	var user_args := OS.get_cmdline_user_args()
	return "--server" in args or "--server" in user_args
