extends Node
## Lightweight pooled audio manager foundation optimized for mobile devices.

const POOL_SIZE_2D := 8
const POOL_SIZE_3D := 12

var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _music_player: AudioStreamPlayer


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		return

	_init_pools()
	ConfigManager.config_changed.connect(_on_config_changed)
	_apply_audio_settings()


func _init_pools() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	add_child(_music_player)

	for i in range(POOL_SIZE_2D):
		var p := AudioStreamPlayer.new()
		p.name = "SFX2D_%d" % i
		add_child(p)
		_players_2d.append(p)

	for i in range(POOL_SIZE_3D):
		var p3d := AudioStreamPlayer3D.new()
		p3d.name = "SFX3D_%d" % i
		p3d.max_distance = 45.0
		add_child(p3d)
		_players_3d.append(p3d)


func play_sfx_2d(stream: AudioStream, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if stream == null or GameStateManager.is_dedicated_server:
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


func play_music(stream: AudioStream, fade_in: bool = false) -> void:
	if stream == null or _music_player == null:
		return
	_music_player.stream = stream
	if fade_in:
		_music_player.volume_db = -30.0
		_music_player.play()
		var tween := create_tween()
		tween.tween_property(_music_player, "volume_db", _linear_to_db_safe(_get_music_linear()), 0.8)
	else:
		_music_player.volume_db = _linear_to_db_safe(_get_music_linear())
		_music_player.play()


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "audio":
		_apply_audio_settings()


func _apply_audio_settings() -> void:
	var master_linear := float(ConfigManager.get_value("audio", "master_volume", 0.85))
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, _linear_to_db_safe(master_linear))


func _get_music_linear() -> float:
	return float(ConfigManager.get_value("audio", "music_volume", 0.65))


func _linear_to_db_safe(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(linear)
