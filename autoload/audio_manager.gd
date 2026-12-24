extends Node
## Lightweight pooled audio manager and menu background music controller for Android.

const POOL_SIZE_2D := 8
const POOL_SIZE_3D := 12
const MAIN_THEME_PATH := "res://assets/audio/music/vector_strike_main_theme.mp3"
const BUS_MASTER := "Master"
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"

const UI_SFX_PATHS := {
	"tap": "res://assets/audio/ui/ui_tap.wav",
	"nav": "res://assets/audio/ui/ui_nav.wav",
	"back": "res://assets/audio/ui/ui_back.wav",
	"toggle_on": "res://assets/audio/ui/ui_toggle_on.wav",
	"toggle_off": "res://assets/audio/ui/ui_toggle_off.wav",
	"slider": "res://assets/audio/ui/ui_slider.wav",
	"map_select": "res://assets/audio/ui/ui_map_select.wav",
	"char_select": "res://assets/audio/ui/ui_char_select.wav",
	"confirm": "res://assets/audio/ui/ui_confirm.wav",
	"error": "res://assets/audio/ui/ui_error.wav",
}

var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _music_player: AudioStreamPlayer
var _menu_theme_stream: AudioStream
var _in_gameplay: bool = false
var _ui_streams: Dictionary = {}
var _ui_last_play_ms: Dictionary = {}
var _ui_bound_ids: Dictionary = {}


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		return

	_init_buses()
	_init_pools()
	_init_ui_sfx()
	ConfigManager.config_changed.connect(_on_config_changed)
	ConfigManager.config_loaded.connect(_apply_audio_settings)
	SceneManager.scene_changing.connect(_on_scene_changing)
	SceneManager.scene_changed.connect(_on_scene_changed)
	_apply_audio_settings()


func _init_buses() -> void:
	for bus_name: String in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, BUS_MASTER)


func _init_pools() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = BUS_MUSIC
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music_player)

	for i in range(POOL_SIZE_2D):
		var p := AudioStreamPlayer.new()
		p.name = "SFX2D_%d" % i
		p.bus = BUS_SFX
		add_child(p)
		_players_2d.append(p)

	for i in range(POOL_SIZE_3D):
		var p3d := AudioStreamPlayer3D.new()
		p3d.name = "SFX3D_%d" % i
		p3d.bus = BUS_SFX
		p3d.max_distance = 45.0
		add_child(p3d)
		_players_3d.append(p3d)


func play_sfx_2d(stream: AudioStream, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if stream == null or GameStateManager.is_dedicated_server:
		return
	if not bool(ConfigManager.get_value("audio", "sfx_enabled", true)):
		return
	for p in _players_2d:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.pitch_scale = pitch_scale
			p.play()
			return


func play_sfx_3d(stream: AudioStream, world_position: Vector3, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if stream == null or GameStateManager.is_dedicated_server:
		return
	if not bool(ConfigManager.get_value("audio", "sfx_enabled", true)):
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null and cam.global_position.distance_squared_to(world_position) > 45.0 * 45.0:
		return
	for p in _players_3d:
		if not p.playing:
			p.stream = stream
			p.global_position = world_position
			p.volume_db = volume_db
			p.pitch_scale = pitch_scale
			p.play()
			return


func ensure_menu_music(fade_in: bool = true) -> void:
	if GameStateManager.is_dedicated_server or _music_player == null or _in_gameplay:
		return
	if _menu_theme_stream == null and ResourceLoader.exists(MAIN_THEME_PATH):
		_menu_theme_stream = ResourceLoader.load(MAIN_THEME_PATH) as AudioStream
	if _menu_theme_stream == null:
		return
	if _music_player.stream == _menu_theme_stream and _music_player.playing:
		return
	play_music(_menu_theme_stream, fade_in)


func play_music(stream: AudioStream, fade_in: bool = false) -> void:
	if stream == null or _music_player == null or GameStateManager.is_dedicated_server:
		return
	if _music_player.stream == stream and _music_player.playing:
		return
	_music_player.stream = stream
	if fade_in:
		_music_player.volume_db = -24.0
		_music_player.play()
		var tween := create_tween()
		tween.tween_property(_music_player, "volume_db", 0.0, 0.6)
	else:
		_music_player.volume_db = 0.0
		_music_player.play()


func stop_music() -> void:
	if _music_player != null and _music_player.playing:
		_music_player.stop()


func is_music_playing() -> bool:
	return _music_player != null and _music_player.playing


func get_music_player() -> AudioStreamPlayer:
	return _music_player


func _init_ui_sfx() -> void:
	for k: String in UI_SFX_PATHS.keys():
		var p := str(UI_SFX_PATHS[k])
		if ResourceLoader.exists(p):
			_ui_streams[k] = ResourceLoader.load(p) as AudioStream


func play_ui_sfx(sfx_id: String = "tap") -> void:
	if GameStateManager.is_dedicated_server:
		return
	if not bool(ConfigManager.get_value("audio", "sfx_enabled", true)):
		return
	var stream := _ui_streams.get(sfx_id, _ui_streams.get("tap", null)) as AudioStream
	if stream == null:
		return
	var now_ms := Time.get_ticks_msec()
	var cooldown_ms := 90 if sfx_id == "slider" else 55
	var prev_ms := int(_ui_last_play_ms.get(sfx_id, -1000))
	if now_ms - prev_ms < cooldown_ms:
		return
	_ui_last_play_ms[sfx_id] = now_ms
	var vol_db := -12.0 if sfx_id == "slider" else -4.0
	play_sfx_2d(stream, vol_db, 1.0)


func bind_menu_ui_sounds(root: Node) -> void:
	if root == null or GameStateManager.is_dedicated_server or _in_gameplay:
		return
	if root is TouchHUD:
		return
	_bind_menu_node_recursive(root)


func _bind_menu_node_recursive(node: Node) -> void:
	if node == null or node is TouchHUD:
		return
	var iid := node.get_instance_id()
	if not _ui_bound_ids.has(iid):
		_ui_bound_ids[iid] = true
		if node is CheckButton:
			var cb := node as CheckButton
			cb.toggled.connect(func(on: bool): play_ui_sfx("toggle_on" if on else "toggle_off"))
		elif node is OptionButton:
			var ob := node as OptionButton
			ob.pressed.connect(func(): play_ui_sfx("tap"))
			ob.item_selected.connect(func(_idx: int): play_ui_sfx("confirm"))
		elif node is HSlider:
			var sl := node as HSlider
			sl.value_changed.connect(func(_v: float): play_ui_sfx("slider"))
		elif node is ItemList:
			var il := node as ItemList
			il.item_selected.connect(func(_idx: int): play_ui_sfx("tap"))
		elif node is Button:
			var btn := node as Button
			var tag := _classify_menu_button(btn)
			btn.pressed.connect(func(): play_ui_sfx(tag))

	for child in node.get_children():
		_bind_menu_node_recursive(child)


func _classify_menu_button(btn: Button) -> String:
	var n := btn.name.to_lower()
	var t := btn.text.to_lower()
	var p := btn.get_parent()
	var pname := p.name.to_lower() if p != null else ""
	if n.contains("back") or n.contains("cancel") or n.contains("quit") or n.contains("exit") or t.contains("back") or t.contains("cancel") or t.contains("quit"):
		return "back"
	if pname == "charbuttonsrow":
		return "char_select"
	if n.contains("select") and btn.get_parent() != null and btn.get_parent().get_parent() != null and btn.get_parent().get_parent().name.to_lower().contains("card"):
		var card_name := btn.get_parent().get_parent().name.to_lower()
		if not card_name.contains("tdm") and not card_name.contains("ffa"):
			return "map_select"
	if n.contains("save") or n.contains("apply") or n.contains("start") or n.contains("create") or n.contains("join") or n.contains("play") or n.contains("confirm") or t.contains("save") or t.contains("apply") or t.contains("start") or t.contains("ready"):
		return "confirm"
	if n.contains("character") or n.contains("lobby") or n.contains("settings"):
		return "nav"
	return "tap"


func _on_scene_changing(target_path: String) -> void:
	if target_path.begins_with("res://scenes/maps/"):
		_in_gameplay = true
		stop_music()
	elif target_path.begins_with("res://scenes/ui/"):
		_in_gameplay = false


func _on_scene_changed(scene_root: Node) -> void:
	if scene_root == null or GameStateManager.is_dedicated_server:
		return
	var path := scene_root.scene_file_path
	if path.begins_with("res://scenes/maps/"):
		_in_gameplay = true
		stop_music()
	elif path == "res://scenes/ui/splash_screen.tscn":
		_in_gameplay = false
		stop_music()
	elif path.begins_with("res://scenes/ui/"):
		_in_gameplay = false
		ensure_menu_music(true)
		call_deferred("bind_menu_ui_sounds", scene_root)


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "audio":
		_apply_audio_settings()


func _apply_audio_settings() -> void:
	var master_linear := float(ConfigManager.get_value("audio", "master_volume", 0.85))
	var music_linear := float(ConfigManager.get_value("audio", "music_volume", 0.65))
	var sfx_linear := float(ConfigManager.get_value("audio", "sfx_volume", 1.0))
	var music_enabled := bool(ConfigManager.get_value("audio", "music_enabled", true))
	var sfx_enabled := bool(ConfigManager.get_value("audio", "sfx_enabled", true))

	var master_idx := AudioServer.get_bus_index(BUS_MASTER)
	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, _linear_to_db_safe(master_linear))

	var music_idx := AudioServer.get_bus_index(BUS_MUSIC)
	if music_idx >= 0:
		AudioServer.set_bus_volume_db(music_idx, _linear_to_db_safe(music_linear if music_enabled else 0.0))
		AudioServer.set_bus_mute(music_idx, not music_enabled)

	var sfx_idx := AudioServer.get_bus_index(BUS_SFX)
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, _linear_to_db_safe(sfx_linear if sfx_enabled else 0.0))
		AudioServer.set_bus_mute(sfx_idx, not sfx_enabled)


func _linear_to_db_safe(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(linear)
