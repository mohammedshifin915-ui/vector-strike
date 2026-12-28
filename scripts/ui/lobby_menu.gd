extends Control
## Online & LAN Multiplayer Lobby UI: listen-server hosting, manual LAN join,
## Supabase Room ID lookup, and Online Room Browser.

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const MatchmakingServiceScript := preload("res://scripts/matchmaking/matchmaking_service.gd")
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")
const LanDiscoveryScript := preload("res://scripts/networking/lan_discovery.gd")

@onready var status_label: Label = $RootPanel/VBox/StatusLabel
@onready var room_id_label: Label = $RootPanel/VBox/RoomBannerRow/RoomInfoLabel
@onready var copy_room_id_button: Button = $RootPanel/VBox/RoomBannerRow/CopyRoomIdButton
@onready var guide_label: Label = $RootPanel/VBox/GuideLabel
@onready var player_name_input: LineEdit = $RootPanel/VBox/NameRow/PlayerNameInput
@onready var host_ip_input: LineEdit = $RootPanel/VBox/JoinRow/HostInput
@onready var port_input: LineEdit = $RootPanel/VBox/JoinRow/PortInput
@onready var room_code_input: LineEdit = $RootPanel/VBox/JoinRow/RoomCodeInput
@onready var capacity_option: OptionButton = $RootPanel/VBox/HostRow/CapacityOption
@onready var map_option: OptionButton = $RootPanel/VBox/HostRow/MapOption
@onready var mode_option: OptionButton = $RootPanel/VBox/HostRow/ModeOption
@onready var duration_option: OptionButton = $RootPanel/VBox/HostRow/DurationOption
@onready var kill_limit_option: OptionButton = $RootPanel/VBox/HostRow/KillLimitOption
@onready var create_button: Button = $RootPanel/VBox/HostRow/CreateButton
@onready var join_button: Button = $RootPanel/VBox/JoinRow/JoinButton
@onready var find_join_button: Button = $RootPanel/VBox/JoinRow/FindJoinButton
@onready var player_list: ItemList = $RootPanel/VBox/ListsScroll/ListsVBox/PlayerList
@onready var refresh_lan_button: Button = get_node_or_null("RootPanel/VBox/ListsScroll/ListsVBox/LanBrowserHeader/RefreshLanButton")
@onready var join_lan_button: Button = get_node_or_null("RootPanel/VBox/ListsScroll/ListsVBox/LanBrowserHeader/JoinLanButton")
@onready var lan_rooms_list: ItemList = get_node_or_null("RootPanel/VBox/ListsScroll/ListsVBox/LanRoomsList")
@onready var refresh_rooms_button: Button = $RootPanel/VBox/ListsScroll/ListsVBox/BrowserHeader/RefreshRoomsButton
@onready var join_selected_button: Button = $RootPanel/VBox/ListsScroll/ListsVBox/BrowserHeader/JoinSelectedButton
@onready var online_rooms_list: ItemList = $RootPanel/VBox/ListsScroll/ListsVBox/OnlineRoomsList
@onready var ready_button: Button = $RootPanel/VBox/ActionRow/ReadyButton
@onready var start_button: Button = $RootPanel/VBox/ActionRow/StartButton
@onready var back_button: Button = $RootPanel/VBox/ActionRow/BackButton

var _is_ready: bool = false
var _matchmaking: Node
var _discovered_rooms: Array = []
var _lan_discovery: Node
var _lan_rooms: Array = []


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	_matchmaking = MatchmakingServiceScript.new()
	_matchmaking.name = "MatchmakingService"
	add_child(_matchmaking)
	_matchmaking.room_lookup_succeeded.connect(_on_room_lookup_succeeded)
	_matchmaking.room_lookup_failed.connect(_on_room_lookup_failed)
	_matchmaking.rooms_listed.connect(_on_rooms_listed)

	_lan_discovery = LanDiscoveryScript.new()
	_lan_discovery.name = "LanDiscovery"
	add_child(_lan_discovery)
	_lan_discovery.lan_rooms_updated.connect(_on_lan_rooms_updated)
	var listen_err: int = _lan_discovery.call("start_listening")
	if listen_err != OK and lan_rooms_list != null:
		lan_rooms_list.clear()
		lan_rooms_list.add_item("LAN auto-discovery port busy; use Refresh or manual IP.")
	elif lan_rooms_list != null:
		lan_rooms_list.clear()
		lan_rooms_list.add_item("Scanning local network for LAN rooms...")
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			if is_instance_valid(self) and _lan_rooms.is_empty() and _lan_discovery != null:
				_lan_discovery.call("refresh_rooms")
		)

	if capacity_option != null:
		capacity_option.clear()
		capacity_option.add_item("2 Players", 2)
		capacity_option.add_item("4 Players", 4)
		capacity_option.add_item("8 Players", 8)
		capacity_option.select(0)

	if map_option != null:
		map_option.clear()
		var maps := MapRegistryScript.get_all_maps()
		for i in range(maps.size()):
			map_option.add_item(str(maps[i]["name"]), i)
			map_option.set_item_metadata(i, str(maps[i]["id"]))
		map_option.select(0)
		map_option.item_selected.connect(_on_map_option_selected)

	if mode_option != null:
		mode_option.clear()
		mode_option.add_item("TDM", NetworkProtocol.GameMode.TEAM_DEATHMATCH)
		mode_option.add_item("FFA", NetworkProtocol.GameMode.DEATHMATCH)
		mode_option.select(0)
		mode_option.item_selected.connect(_on_mode_option_selected)

	if duration_option != null:
		duration_option.clear()
		duration_option.add_item("2m", 120)
		duration_option.add_item("3m", 180)
		duration_option.add_item("5m", 300)
		duration_option.add_item("8m", 480)
		duration_option.select(1)
		duration_option.item_selected.connect(_on_mode_option_selected)

	if kill_limit_option != null:
		kill_limit_option.clear()
		kill_limit_option.add_item("10K", 10)
		kill_limit_option.add_item("15K", 15)
		kill_limit_option.add_item("25K", 25)
		kill_limit_option.add_item("40K", 40)
		kill_limit_option.select(2)
		kill_limit_option.item_selected.connect(_on_mode_option_selected)

	if player_name_input != null:
		player_name_input.text = str(PlayerManager.local_profile.get("display_name", "Guest Pilot"))
		player_name_input.text_changed.connect(_on_player_name_changed)

	if create_button != null:
		create_button.text = "CREATE LAN ROOM"
		create_button.pressed.connect(_on_create_pressed)
	if join_button != null:
		join_button.pressed.connect(_on_join_pressed)
	if find_join_button != null:
		find_join_button.pressed.connect(_on_find_join_pressed)
	if refresh_rooms_button != null:
		refresh_rooms_button.pressed.connect(_on_refresh_rooms_pressed)
	if join_selected_button != null:
		join_selected_button.pressed.connect(_on_join_selected_pressed)
	if online_rooms_list != null:
		online_rooms_list.item_selected.connect(_on_online_room_selected)
	if refresh_lan_button != null:
		refresh_lan_button.pressed.connect(_on_refresh_lan_pressed)
	if join_lan_button != null:
		join_lan_button.pressed.connect(_on_join_lan_pressed)
	if lan_rooms_list != null:
		lan_rooms_list.item_selected.connect(_on_lan_room_selected)
		lan_rooms_list.item_activated.connect(_on_lan_room_activated)
	if copy_room_id_button != null:
		copy_room_id_button.pressed.connect(_on_copy_room_id_pressed)
	if ready_button != null:
		ready_button.pressed.connect(_on_ready_pressed)
	if start_button != null:
		start_button.pressed.connect(_on_start_pressed)
	if back_button != null:
		back_button.pressed.connect(_on_back_pressed)

	NetworkManager.connection_state_changed.connect(_on_connection_state_changed)
	NetworkManager.room_updated.connect(_on_room_updated)
	if NetworkManager.has_signal("room_start_blocked"):
		NetworkManager.room_start_blocked.connect(_on_room_start_blocked)
	_refresh_ui()
	if not NetworkManager.last_error.is_empty():
		_show_validation_error(NetworkManager.last_error)
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _exit_tree() -> void:
	if _lan_discovery != null:
		_lan_discovery.stop_listening()
	if NetworkManager.connection_state_changed.is_connected(_on_connection_state_changed):
		NetworkManager.connection_state_changed.disconnect(_on_connection_state_changed)
	if NetworkManager.room_updated.is_connected(_on_room_updated):
		NetworkManager.room_updated.disconnect(_on_room_updated)
	if NetworkManager.has_signal("room_start_blocked") and NetworkManager.room_start_blocked.is_connected(_on_room_start_blocked):
		NetworkManager.room_start_blocked.disconnect(_on_room_start_blocked)


func _on_player_name_changed(new_text: String) -> void:
	PlayerManager.set_display_name(new_text, true)


func _sync_local_name_before_connect() -> void:
	if player_name_input == null:
		return
	var saved := PlayerManager.set_display_name(player_name_input.text, true)
	player_name_input.text = saved


func _parse_port_input() -> int:
	if port_input == null:
		return NetworkProtocol.DEFAULT_PORT
	var raw := port_input.text.strip_edges()
	if not raw.is_valid_int():
		return -1
	return int(raw)


func _show_validation_error(msg: String) -> void:
	AudioManager.play_ui_sfx("error")
	if status_label != null:
		status_label.text = "Status: %s" % msg
		status_label.modulate = Color(1.0, 0.42, 0.38)


func _get_selected_map_id() -> String:
	if map_option != null and map_option.selected >= 0:
		var meta: Variant = map_option.get_item_metadata(map_option.selected)
		if meta is String and MapRegistryScript.is_valid_map(meta):
			return meta
	return "arena_01"


func _on_map_option_selected(_idx: int) -> void:
	if NetworkManager.is_online_match() and multiplayer.is_server():
		NetworkManager.set_host_map(_get_selected_map_id())


func _get_selected_game_mode() -> int:
	if mode_option != null and mode_option.selected >= 0:
		return mode_option.get_item_id(mode_option.selected)
	return NetworkProtocol.GameMode.TEAM_DEATHMATCH


func _get_selected_duration() -> float:
	if duration_option != null and duration_option.selected >= 0:
		return float(duration_option.get_item_id(duration_option.selected))
	return 180.0


func _get_selected_kill_limit() -> int:
	if kill_limit_option != null and kill_limit_option.selected >= 0:
		return kill_limit_option.get_item_id(kill_limit_option.selected)
	return 25


func _on_mode_option_selected(_idx: int) -> void:
	if NetworkManager.is_online_match() and multiplayer.is_server():
		NetworkManager.set_host_match_settings(_get_selected_game_mode(), _get_selected_duration(), _get_selected_kill_limit())


func _on_create_pressed() -> void:
	_sync_local_name_before_connect()
	var cap := 2
	if capacity_option != null and capacity_option.selected >= 0:
		cap = capacity_option.get_item_id(capacity_option.selected)
	var port := _parse_port_input()
	if port < 1 or port > 65535:
		_show_validation_error("UDP port must be between 1 and 65535.")
		return
	var code := room_code_input.text.strip_edges() if room_code_input != null else ""
	if code.contains(" "):
		_show_validation_error("Room ID cannot contain spaces.")
		return
	_is_ready = true
	GameStateManager.set_match_settings({
		"game_mode": _get_selected_game_mode(),
		"duration_sec": _get_selected_duration(),
		"kill_limit": _get_selected_kill_limit(),
	})
	var err := NetworkManager.host_room(port, cap, code, "VECTOR STRIKE ARENA", "127.0.0.1", _get_selected_map_id())
	if err == OK and room_code_input != null:
		room_code_input.text = str(NetworkManager.room_info.get("room_id", ""))


func _on_join_pressed() -> void:
	_sync_local_name_before_connect()
	var host := host_ip_input.text.strip_edges() if host_ip_input != null else ""
	if host.is_empty():
		_show_validation_error("Enter the Host phone's LAN IP before joining.")
		return
	if host.contains(" "):
		_show_validation_error("Server IP cannot contain spaces.")
		return
	if OS.has_feature("android") and (host == "127.0.0.1" or host.to_lower() == "localhost"):
		_show_validation_error("Cannot use 127.0.0.1 on Android — enter the Host phone's LAN IP.")
		return
	var port := _parse_port_input()
	if port < 1 or port > 65535:
		_show_validation_error("UDP port must be between 1 and 65535.")
		return
	var code := room_code_input.text.strip_edges() if room_code_input != null else ""
	if code.contains(" "):
		_show_validation_error("Room ID cannot contain spaces.")
		return
	_is_ready = false
	NetworkManager.join_room(host, port, code)


func _on_find_join_pressed() -> void:
	_sync_local_name_before_connect()
	var code := room_code_input.text.strip_edges() if room_code_input != null else ""
	if code.is_empty():
		_show_validation_error("Enter a Room ID to look up.")
		return
	if find_join_button != null:
		find_join_button.disabled = true
	if status_label != null:
		status_label.text = "Status: Looking up Room ID '%s'..." % code
		status_label.modulate = Color.WHITE
	_matchmaking.call("lookup_room_by_id", code)


func _on_refresh_lan_pressed() -> void:
	if _lan_discovery != null:
		_lan_discovery.refresh_rooms()
	if status_label != null:
		status_label.text = "Status: Scanning local network for LAN rooms..."
		status_label.modulate = Color.WHITE


func _on_lan_room_selected(index: int) -> void:
	if join_lan_button != null:
		join_lan_button.disabled = index < 0 or index >= _lan_rooms.size()


func _on_lan_room_activated(index: int) -> void:
	if index >= 0 and index < _lan_rooms.size():
		_join_lan_room(_lan_rooms[index] as Dictionary)


func _on_join_lan_pressed() -> void:
	if lan_rooms_list == null:
		return
	var selected := lan_rooms_list.get_selected_items()
	if selected.is_empty():
		return
	var idx := selected[0]
	if idx < 0 or idx >= _lan_rooms.size():
		return
	_join_lan_room(_lan_rooms[idx] as Dictionary)


func _join_lan_room(room: Dictionary) -> void:
	_sync_local_name_before_connect()
	var host := str(room.get("host_ip", "")).strip_edges()
	var port := int(room.get("port", NetworkProtocol.DEFAULT_PORT))
	var rid := str(room.get("room_id", "")).strip_edges()
	var cur_p := int(room.get("current_players", 0))
	var max_p := int(room.get("max_players", 2))
	if host.is_empty() or port < 1 or port > 65535:
		_show_validation_error("Invalid LAN room address.")
		return
	if cur_p >= max_p:
		_show_validation_error("LAN room '%s' is full (%d/%d)." % [str(room.get("server_name", rid)), cur_p, max_p])
		return
	if bool(room.get("in_match", false)):
		_show_validation_error("LAN room '%s' is already in a match." % str(room.get("server_name", rid)))
		return
	if host_ip_input != null:
		host_ip_input.text = host
	if port_input != null:
		port_input.text = str(port)
	if room_code_input != null:
		room_code_input.text = rid
	_is_ready = false
	NetworkManager.join_room(host, port, rid)


func _on_lan_rooms_updated(rooms: Array) -> void:
	var filtered: Array = []
	var self_rid := str(NetworkManager.room_info.get("room_id", ""))
	var is_hosting_now := NetworkManager.state == NetworkManager.ConnectionState.HOSTING
	for r: Variant in rooms:
		if r is Dictionary:
			var d := r as Dictionary
			if is_hosting_now and not self_rid.is_empty() and str(d.get("room_id", "")) == self_rid:
				continue
			filtered.append(d)
	_lan_rooms = filtered
	if lan_rooms_list != null:
		lan_rooms_list.clear()
		if _lan_rooms.is_empty():
			lan_rooms_list.add_item("No LAN rooms found. Tap CREATE LAN ROOM or REFRESH LAN.")
		else:
			for r: Variant in _lan_rooms:
				if r is Dictionary:
					var d := r as Dictionary
					var gm_str := "TDM" if int(d.get("game_mode", 1)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH else "FFA"
					var st_str := "IN MATCH" if bool(d.get("in_match", false)) else ("FULL" if int(d.get("current_players", 1)) >= int(d.get("max_players", 4)) else "OPEN")
					lan_rooms_list.add_item("[%s] %s | %s (%s) | %d/%d | %s" % [
						str(d.get("room_id", "VS-LAN")),
						str(d.get("server_name", "VECTOR STRIKE LAN")),
						str(d.get("map_name", "DUSTYARD")),
						gm_str,
						int(d.get("current_players", 1)),
						int(d.get("max_players", 4)),
						st_str,
					])
	if join_lan_button != null:
		join_lan_button.disabled = true


func _on_refresh_rooms_pressed() -> void:
	if refresh_rooms_button != null:
		refresh_rooms_button.disabled = true
		refresh_rooms_button.text = "LOADING..."
	if join_selected_button != null:
		join_selected_button.disabled = true
	if online_rooms_list != null:
		online_rooms_list.clear()
		online_rooms_list.add_item("Loading online rooms...")
	if status_label != null:
		status_label.text = "Status: Fetching available online rooms..."
		status_label.modulate = Color.WHITE
	_matchmaking.call("fetch_available_rooms")


func _on_online_room_selected(index: int) -> void:
	if join_selected_button != null:
		join_selected_button.disabled = index < 0 or index >= _discovered_rooms.size()


func _on_join_selected_pressed() -> void:
	if online_rooms_list == null:
		return
	var selected := online_rooms_list.get_selected_items()
	if selected.is_empty():
		return
	var idx := selected[0]
	if idx < 0 or idx >= _discovered_rooms.size():
		return
	var room: Dictionary = _discovered_rooms[idx]
	_on_room_lookup_succeeded(room)


func _on_room_lookup_succeeded(room_data: Dictionary) -> void:
	if find_join_button != null:
		find_join_button.disabled = false
	if refresh_rooms_button != null:
		refresh_rooms_button.disabled = false
		refresh_rooms_button.text = "REFRESH"
	var endpoint := str(room_data.get("server_endpoint", ""))
	var port := int(room_data.get("udp_port", NetworkProtocol.DEFAULT_PORT))
	var code := str(room_data.get("join_code", ""))
	if host_ip_input != null:
		host_ip_input.text = endpoint
	if port_input != null:
		port_input.text = str(port)
	if room_code_input != null:
		room_code_input.text = code
	_is_ready = false
	NetworkManager.join_room(endpoint, port, code)


func _on_room_lookup_failed(reason: String) -> void:
	if find_join_button != null:
		find_join_button.disabled = false
	if refresh_rooms_button != null:
		refresh_rooms_button.disabled = false
		refresh_rooms_button.text = "RETRY"
	if online_rooms_list != null and _discovered_rooms.is_empty():
		online_rooms_list.clear()
		online_rooms_list.add_item("Online discovery unavailable. Use LAN IP above or tap RETRY.")
	_show_validation_error("%s (LAN IP join still available)" % reason)


func _on_rooms_listed(rooms: Array) -> void:
	_discovered_rooms = rooms
	if refresh_rooms_button != null:
		refresh_rooms_button.disabled = false
		refresh_rooms_button.text = "REFRESH"
	if online_rooms_list != null:
		online_rooms_list.clear()
		if rooms.is_empty():
			online_rooms_list.add_item("No active online servers found. Host or join via LAN IP.")
		else:
			for r: Variant in rooms:
				if r is Dictionary:
					var d := r as Dictionary
					online_rooms_list.add_item("[%s] %s — %d/%d (%s)" % [
						str(d.get("join_code", "-")),
						str(d.get("server_name", "VECTOR STRIKE")),
						int(d.get("current_players", 0)),
						int(d.get("max_players", 8)),
						str(d.get("status", "waiting")),
					])
	if join_selected_button != null:
		join_selected_button.disabled = true
	if status_label != null:
		status_label.text = "Status: Found %d joinable online room(s)." % rooms.size()
		status_label.modulate = Color.WHITE


func _on_copy_room_id_pressed() -> void:
	var rid := str(NetworkManager.room_info.get("room_id", ""))
	if rid.is_empty():
		return
	DisplayServer.clipboard_set(rid)
	if status_label != null:
		status_label.text = "Status: Copied Room ID '%s' to clipboard." % rid
		status_label.modulate = Color(0.55, 0.95, 0.65)


func _on_ready_pressed() -> void:
	_is_ready = not _is_ready
	NetworkManager.set_local_ready(_is_ready)
	_refresh_ui()


func _on_start_pressed() -> void:
	NetworkManager.host_start_match()


func _on_back_pressed() -> void:
	await NetworkManager.leave_match()
	await SceneManager.change_scene(MAIN_MENU_SCENE)


func _on_connection_state_changed(new_state: NetworkManager.ConnectionState, detail: String) -> void:
	if new_state == NetworkManager.ConnectionState.ERROR:
		if find_join_button != null:
			find_join_button.disabled = false
		if refresh_rooms_button != null:
			refresh_rooms_button.disabled = false
			refresh_rooms_button.text = "RETRY"
	if status_label != null:
		var msg := detail if NetworkManager.last_error.is_empty() else NetworkManager.last_error
		status_label.text = "Status: %s" % msg
		status_label.modulate = Color(1.0, 0.42, 0.38) if new_state == NetworkManager.ConnectionState.ERROR else Color.WHITE
	_refresh_ui()


func _on_room_start_blocked(reason: String) -> void:
	_show_validation_error(reason)


func _on_room_updated(_info: Dictionary, _players: Dictionary) -> void:
	_refresh_ui()


func _refresh_ui() -> void:
	var in_room := NetworkManager.is_online_match()
	var is_host := in_room and multiplayer.is_server()
	var all_ready := in_room and NetworkManager.are_all_players_ready()

	var map_id := str(NetworkManager.room_info.get("map_id", "arena_01"))
	var map_info := MapRegistryScript.get_map_info(map_id)
	var map_name := str(map_info.get("name", "DUSTYARD"))
	var gm := int(NetworkManager.room_info.get("game_mode", NetworkProtocol.GameMode.TEAM_DEATHMATCH))
	var mode_str := "TDM" if gm == NetworkProtocol.GameMode.TEAM_DEATHMATCH else "FFA"
	var dur_sec := int(NetworkManager.room_info.get("duration_sec", 180.0))
	var kill_lim := int(NetworkManager.room_info.get("kill_limit", 25))

	if map_option != null:
		map_option.disabled = in_room and not is_host
		if in_room:
			for i in range(map_option.item_count):
				if str(map_option.get_item_metadata(i)) == map_id:
					map_option.select(i)
					break
	if mode_option != null:
		mode_option.disabled = in_room and not is_host
		if in_room:
			for i in range(mode_option.item_count):
				if mode_option.get_item_id(i) == gm:
					mode_option.select(i)
					break
	if duration_option != null:
		duration_option.disabled = in_room and not is_host
		if in_room:
			for i in range(duration_option.item_count):
				if duration_option.get_item_id(i) == dur_sec:
					duration_option.select(i)
					break
	if kill_limit_option != null:
		kill_limit_option.disabled = in_room and not is_host
		if in_room:
			for i in range(kill_limit_option.item_count):
				if kill_limit_option.get_item_id(i) == kill_lim:
					kill_limit_option.select(i)
					break

	if room_id_label != null:
		if in_room:
			var rid := str(NetworkManager.room_info.get("room_id", "-"))
			var lan_ip := str(NetworkManager.room_info.get("lan_ip", NetworkManager.room_info.get("host_ip", "127.0.0.1")))
			var port := int(NetworkManager.room_info.get("port", NetworkProtocol.DEFAULT_PORT))
			room_id_label.text = "Room ID: %s  |  %s (%s, %ds/%dK)  |  LAN: %s:%d  |  %d/%d" % [
				rid,
				map_name,
				mode_str,
				dur_sec,
				kill_lim,
				lan_ip,
				port,
				NetworkManager.room_players.size(),
				int(NetworkManager.room_info.get("max_players", 2)),
			]
		else:
			room_id_label.text = "Room: Not connected"

	if copy_room_id_button != null:
		copy_room_id_button.disabled = not in_room or str(NetworkManager.room_info.get("room_id", "")).is_empty()

	if guide_label != null:
		if is_host:
			var lan_ip := str(NetworkManager.room_info.get("lan_ip", "127.0.0.1"))
			var port := int(NetworkManager.room_info.get("port", NetworkProtocol.DEFAULT_PORT))
			var rid := str(NetworkManager.room_info.get("room_id", ""))
			guide_label.text = "Map: %s | Mode: %s | Share -> IP: %s | Port: %d | Room ID: %s" % [map_name, mode_str, lan_ip, port, rid]
		elif in_room:
			guide_label.text = "Connected! Map: %s (%s) — Tap READY and wait for the host to start." % [map_name, mode_str]
		else:
			guide_label.text = "Select an AVAILABLE LAN ROOM above and tap JOIN LAN, or enter the Host phone's LAN IP manually."

	if player_list != null:
		player_list.clear()
		for pid: int in NetworkManager.room_players.keys():
			var p: Dictionary = NetworkManager.room_players[pid]
			var ready_str := "READY" if bool(p.get("ready", false)) else "WAITING"
			var role_str := " [HOST]" if pid == 1 else ""
			var team_tag := ""
			if gm == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
				var tid := int(p.get("team_id", 0))
				if tid == 1:
					team_tag = " [BLUE]"
				elif tid == 2:
					team_tag = " [RED]"
			player_list.add_item("%s%s%s — %s" % [str(p.get("name", "Pilot")), role_str, team_tag, ready_str])

	if ready_button != null:
		ready_button.disabled = not in_room
		ready_button.text = "UNREADY" if _is_ready else "READY"
	if start_button != null:
		start_button.disabled = not is_host or not all_ready
		if is_host and not all_ready:
			start_button.text = "WAIT FOR READY"
		else:
			start_button.text = "START MATCH"
