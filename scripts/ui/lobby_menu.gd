extends Control
## Online Multiplayer Lobby UI for creating, joining, readying, and starting rooms.

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

@onready var status_label: Label = $RootPanel/VBox/StatusLabel
@onready var room_id_label: Label = $RootPanel/VBox/RoomInfoLabel
@onready var host_ip_input: LineEdit = $RootPanel/VBox/JoinRow/HostInput
@onready var port_input: LineEdit = $RootPanel/VBox/JoinRow/PortInput
@onready var room_code_input: LineEdit = $RootPanel/VBox/JoinRow/RoomCodeInput
@onready var capacity_option: OptionButton = $RootPanel/VBox/HostRow/CapacityOption
@onready var create_button: Button = $RootPanel/VBox/HostRow/CreateButton
@onready var join_button: Button = $RootPanel/VBox/JoinRow/JoinButton
@onready var player_list: ItemList = $RootPanel/VBox/PlayerList
@onready var ready_button: Button = $RootPanel/VBox/ActionRow/ReadyButton
@onready var start_button: Button = $RootPanel/VBox/ActionRow/StartButton
@onready var back_button: Button = $RootPanel/VBox/ActionRow/BackButton

var _is_ready: bool = false


func _ready() -> void:
	if capacity_option != null:
		capacity_option.clear()
		capacity_option.add_item("2 Players", 2)
		capacity_option.add_item("4 Players", 4)
		capacity_option.add_item("8 Players", 8)
		capacity_option.select(0)

	if create_button != null:
		create_button.pressed.connect(_on_create_pressed)
	if join_button != null:
		join_button.pressed.connect(_on_join_pressed)
	if ready_button != null:
		ready_button.pressed.connect(_on_ready_pressed)
	if start_button != null:
		start_button.pressed.connect(_on_start_pressed)
	if back_button != null:
		back_button.pressed.connect(_on_back_pressed)

	NetworkManager.connection_state_changed.connect(_on_connection_state_changed)
	NetworkManager.room_updated.connect(_on_room_updated)
	_refresh_ui()


func _exit_tree() -> void:
	if NetworkManager.connection_state_changed.is_connected(_on_connection_state_changed):
		NetworkManager.connection_state_changed.disconnect(_on_connection_state_changed)
	if NetworkManager.room_updated.is_connected(_on_room_updated):
		NetworkManager.room_updated.disconnect(_on_room_updated)


func _on_create_pressed() -> void:
	var cap := 2
	if capacity_option != null and capacity_option.selected >= 0:
		cap = capacity_option.get_item_id(capacity_option.selected)
	var port := int(port_input.text) if port_input != null and port_input.text.is_valid_int() else NetworkProtocol.DEFAULT_PORT
	var code := room_code_input.text.strip_edges() if room_code_input != null else ""
	_is_ready = true
	NetworkManager.host_room(port, cap, code)


func _on_join_pressed() -> void:
	var host := host_ip_input.text.strip_edges() if host_ip_input != null else "127.0.0.1"
	if host.is_empty():
		host = "127.0.0.1"
	var port := int(port_input.text) if port_input != null and port_input.text.is_valid_int() else NetworkProtocol.DEFAULT_PORT
	var code := room_code_input.text.strip_edges() if room_code_input != null else ""
	_is_ready = false
	NetworkManager.join_room(host, port, code)


func _on_ready_pressed() -> void:
	_is_ready = not _is_ready
	NetworkManager.set_local_ready(_is_ready)
	_refresh_ui()


func _on_start_pressed() -> void:
	NetworkManager.host_start_match()


func _on_back_pressed() -> void:
	NetworkManager.disconnect_from_match()
	await SceneManager.change_scene(MAIN_MENU_SCENE)


func _on_connection_state_changed(new_state: NetworkManager.ConnectionState, detail: String) -> void:
	if status_label != null:
		var msg := detail if NetworkManager.last_error.is_empty() else NetworkManager.last_error
		status_label.text = "Status: %s" % msg
		status_label.modulate = Color(1.0, 0.42, 0.38) if new_state == NetworkManager.ConnectionState.ERROR else Color.WHITE
	_refresh_ui()


func _on_room_updated(_info: Dictionary, _players: Dictionary) -> void:
	_refresh_ui()


func _refresh_ui() -> void:
	var in_room := NetworkManager.is_online_match()
	var is_host := in_room and multiplayer.is_server()

	if room_id_label != null:
		if in_room:
			var sname := str(NetworkManager.room_info.get("server_name", "VECTOR STRIKE ARENA"))
			room_id_label.text = "%s  |  Room: %s  (%d / %d)" % [
				sname,
				str(NetworkManager.room_info.get("room_id", "-")),
				NetworkManager.room_players.size(),
				int(NetworkManager.room_info.get("max_players", 2)),
			]
		else:
			room_id_label.text = "Room: Not connected"

	if player_list != null:
		player_list.clear()
		for pid: int in NetworkManager.room_players.keys():
			var p: Dictionary = NetworkManager.room_players[pid]
			var ready_str := "READY" if bool(p.get("ready", false)) else "WAITING"
			var role_str := " [HOST]" if pid == 1 else ""
			player_list.add_item("%s%s — %s" % [str(p.get("name", "Pilot")), role_str, ready_str])

	if ready_button != null:
		ready_button.disabled = not in_room
		ready_button.text = "UNREADY" if _is_ready else "READY"
	if start_button != null:
		start_button.disabled = not is_host
