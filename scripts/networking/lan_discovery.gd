class_name LanDiscovery
extends Node
## Lightweight UDP LAN room discovery (broadcast + listener) separate from ENet gameplay traffic.

signal lan_rooms_updated(rooms: Array)

const DISCOVERY_PORT := 7778
const MAGIC := "VS_LAN_V1"
const BROADCAST_INTERVAL_SEC := 0.9
const STALE_TIMEOUT_SEC := 3.5
const POLL_INTERVAL_SEC := 0.25

var discovery_port: int = DISCOVERY_PORT
var _broadcast_peer: PacketPeerUDP
var _listen_peer: PacketPeerUDP
var _is_broadcasting: bool = false
var _is_listening: bool = false
var _host_uid: String = ""
var _broadcast_payload: Dictionary = {}
var _broadcast_timer: float = 0.0
var _poll_timer: float = 0.0
var _rooms: Dictionary = {} # key (String) -> Dictionary


func _ready() -> void:
	_host_uid = "%d_%d" % [OS.get_process_id(), randi() % 900000 + 100000]


func _exit_tree() -> void:
	stop_hosting_broadcast()
	stop_listening()


func start_hosting_broadcast(room_info: Dictionary, current_players: int, port_override: int = -1) -> void:
	if port_override > 0:
		discovery_port = port_override
	update_broadcast_payload(room_info, current_players)
	if _broadcast_peer == null:
		_broadcast_peer = PacketPeerUDP.new()
		_broadcast_peer.set_broadcast_enabled(true)
	_is_broadcasting = true
	_broadcast_timer = 0.0
	_send_broadcast_packet(false)


func update_broadcast_payload(room_info: Dictionary, current_players: int) -> void:
	var map_id := str(room_info.get("map_id", "arena_01"))
	_broadcast_payload = {
		"magic": MAGIC,
		"host_uid": _host_uid,
		"room_id": str(room_info.get("room_id", "VS-LAN")),
		"server_name": str(room_info.get("server_name", "VECTOR STRIKE LAN")).substr(0, 28),
		"port": int(room_info.get("port", NetworkProtocol.DEFAULT_PORT)),
		"map_id": map_id,
		"map_name": str(room_info.get("map_name", map_id.to_upper())),
		"game_mode": int(room_info.get("game_mode", NetworkProtocol.GameMode.TEAM_DEATHMATCH)),
		"current_players": maxi(1, current_players),
		"max_players": clampi(int(room_info.get("max_players", 4)), 2, 16),
		"in_match": bool(room_info.get("in_match", false)),
		"closing": false,
	}


func stop_hosting_broadcast() -> void:
	if _is_broadcasting and _broadcast_peer != null:
		_send_broadcast_packet(true)
	_is_broadcasting = false
	if _broadcast_peer != null:
		_broadcast_peer.close()
		_broadcast_peer = null


func start_listening(port_override: int = -1) -> Error:
	if port_override > 0:
		discovery_port = port_override
	if _is_listening and _listen_peer != null:
		return OK
	_listen_peer = PacketPeerUDP.new()
	var err := _listen_peer.bind(discovery_port, "0.0.0.0")
	if err != OK:
		_listen_peer = null
		_is_listening = false
		return err
	_is_listening = true
	_poll_timer = 0.0
	return OK


func stop_listening() -> void:
	_is_listening = false
	if _listen_peer != null:
		_listen_peer.close()
		_listen_peer = null
	_rooms.clear()


func get_discovered_rooms() -> Array:
	var out: Array = []
	for key: Variant in _rooms.keys():
		var r := _rooms[key] as Dictionary
		out.append(r.duplicate())
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("room_id", "")) < str(b.get("room_id", ""))
	)
	return out


func refresh_rooms() -> void:
	_prune_stale_rooms(Time.get_unix_time_from_system())
	lan_rooms_updated.emit(get_discovered_rooms())


func _process(delta: float) -> void:
	if _is_broadcasting:
		_broadcast_timer += delta
		if _broadcast_timer >= BROADCAST_INTERVAL_SEC:
			_broadcast_timer = 0.0
			_send_broadcast_packet(false)

	if _is_listening:
		_poll_timer += delta
		if _poll_timer >= POLL_INTERVAL_SEC:
			_poll_timer = 0.0
			_poll_incoming_packets()


func _send_broadcast_packet(closing: bool) -> void:
	if _broadcast_peer == null or _broadcast_payload.is_empty():
		return
	var packet_dict := _broadcast_payload.duplicate()
	packet_dict["closing"] = closing
	var raw := JSON.stringify(packet_dict).to_utf8_buffer()
	_broadcast_peer.set_dest_address("255.255.255.255", discovery_port)
	_broadcast_peer.put_packet(raw)
	# Also send to localhost so local multi-instance tests can discover without external LAN router.
	_broadcast_peer.set_dest_address("127.0.0.1", discovery_port)
	_broadcast_peer.put_packet(raw)


func _poll_incoming_packets() -> void:
	if _listen_peer == null:
		return
	var changed := false
	var now := Time.get_unix_time_from_system()
	var max_packets := 24
	while _listen_peer.get_available_packet_count() > 0 and max_packets > 0:
		max_packets -= 1
		var pkt := _listen_peer.get_packet()
		var sender_ip := _listen_peer.get_packet_ip()
		if sender_ip.is_empty():
			sender_ip = "127.0.0.1"
		var text := pkt.get_string_from_utf8()
		if process_raw_packet(text, sender_ip, now):
			changed = true
	if _prune_stale_rooms(now):
		changed = true
	if changed:
		lan_rooms_updated.emit(get_discovered_rooms())


func process_raw_packet(json_text: String, sender_ip: String, now_sec: float = -1.0) -> bool:
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		return false
	var d := parsed as Dictionary
	if str(d.get("magic", "")) != MAGIC:
		return false
	var port := int(d.get("port", 0))
	if port < 1 or port > 65535:
		return false
	var host_uid := str(d.get("host_uid", ""))
	if host_uid == _host_uid and _is_broadcasting:
		return false
	var key := host_uid if not host_uid.is_empty() else ("%s:%d" % [sender_ip, port])
	if bool(d.get("closing", false)):
		return _rooms.erase(key)

	var ts := now_sec if now_sec >= 0.0 else Time.get_unix_time_from_system()
	var room_entry := {
		"key": key,
		"host_uid": host_uid,
		"host_ip": sender_ip,
		"port": port,
		"room_id": str(d.get("room_id", "VS-LAN")).strip_edges().substr(0, 24),
		"server_name": str(d.get("server_name", "VECTOR STRIKE LAN")).strip_edges().substr(0, 28),
		"map_id": str(d.get("map_id", "arena_01")),
		"map_name": str(d.get("map_name", "DUSTYARD")).substr(0, 24),
		"game_mode": int(d.get("game_mode", NetworkProtocol.GameMode.TEAM_DEATHMATCH)),
		"current_players": maxi(1, int(d.get("current_players", 1))),
		"max_players": clampi(int(d.get("max_players", 4)), 2, 16),
		"in_match": bool(d.get("in_match", false)),
		"last_seen": ts,
	}
	_rooms[key] = room_entry
	return true


func _prune_stale_rooms(now_sec: float) -> bool:
	var expired_keys: Array[String] = []
	for key: Variant in _rooms.keys():
		var r := _rooms[key] as Dictionary
		if now_sec - float(r.get("last_seen", 0.0)) > STALE_TIMEOUT_SEC:
			expired_keys.append(str(key))
	for k: String in expired_keys:
		_rooms.erase(k)
	return not expired_keys.is_empty()
