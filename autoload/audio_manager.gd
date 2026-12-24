extends Node
## Lightweight pooled audio manager and menu background music controller for Android.

const POOL_SIZE_2D := 8
const POOL_SIZE_3D := 12
const MAIN_THEME_PATH := "res://assets/audio/music/vector_strike_main_theme.mp3"
const BUS_MASTER := "Master"
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"

var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _music_player: AudioStreamPlayer
var _menu_theme_stream: AudioStream
var _in_gameplay: bool = false


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		return

	_init_buses()
	_init_pools()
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
