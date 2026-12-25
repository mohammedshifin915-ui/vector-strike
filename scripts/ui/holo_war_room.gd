extends Control
## HOLO WAR ROOM — Interactive 3D Match Replay & Battlefield Memory System.

const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const HoloBattlefieldViewScript := preload("res://scripts/replay/holo_battlefield_view.gd")
const SPEED_PRESETS := [0.5, 1.0, 2.0, 4.0]

@onready var _subtitle_label: Label = $Margin/MainVBox/TopBar/HBox/TitleBox/SubtitleLabel
@onready var _replay_select: OptionButton = $Margin/MainVBox/TopBar/HBox/ReplaySelect
@onready var _delete_button: Button = $Margin/MainVBox/TopBar/HBox/DeleteButton
@onready var _trails_button: Button = $Margin/MainVBox/TopBar/HBox/TrailsButton
@onready var _cinematic_button: Button = $Margin/MainVBox/TopBar/HBox/CinematicButton
@onready var _skip_event_button: Button = $Margin/MainVBox/TopBar/HBox/SkipEventButton
@onready var _reset_cam_button: Button = $Margin/MainVBox/TopBar/HBox/ResetCamButton
@onready var _close_button: Button = $Margin/MainVBox/TopBar/HBox/CloseButton

@onready var _player_list: VBoxContainer = $Margin/MainVBox/CenterRow/LeftPanel/VBox/PlayerScroll/PlayerList
@onready var _focus_label: Label = $Margin/MainVBox/CenterRow/LeftPanel/VBox/FocusPanel/FocusLabel
@onready var _viewport_container: SubViewportContainer = $Margin/MainVBox/CenterRow/ViewportPanel/ViewportContainer
@onready var _subviewport: SubViewport = $Margin/MainVBox/CenterRow/ViewportPanel/ViewportContainer/SubViewport
@onready var _zoom_in_button: Button = $Margin/MainVBox/CenterRow/ViewportPanel/ZoomOverlay/ZoomInButton
@onready var _zoom_out_button: Button = $Margin/MainVBox/CenterRow/ViewportPanel/ZoomOverlay/ZoomOutButton
@onready var _event_list: VBoxContainer = $Margin/MainVBox/CenterRow/RightPanel/VBox/EventScroll/EventList

@onready var _time_label: Label = $Margin/MainVBox/BottomBar/VBox/ScrubRow/TimeLabel
@onready var _timeline_slider: HSlider = $Margin/MainVBox/BottomBar/VBox/ScrubRow/TimelineSlider
@onready var _play_pause_button: Button = $Margin/MainVBox/BottomBar/VBox/ControlsRow/PlayPauseButton
@onready var _restart_button: Button = $Margin/MainVBox/BottomBar/VBox/ControlsRow/RestartButton
@onready var _prev_event_button: Button = $Margin/MainVBox/BottomBar/VBox/ControlsRow/PrevEventButton
@onready var _next_event_button: Button = $Margin/MainVBox/BottomBar/VBox/ControlsRow/NextEventButton
@onready var _speed_button: Button = $Margin/MainVBox/BottomBar/VBox/ControlsRow/SpeedButton
@onready var _status_label: Label = $Margin/MainVBox/BottomBar/VBox/ControlsRow/StatusLabel

var _battlefield: HoloBattlefieldView
var _replays_meta: Array[Dictionary] = []
var _current_replay: Dictionary = {}
var _playback_time: float = 0.0
var _duration_sec: float = 0.0
var _is_playing: bool = true
var _speed_idx: int = 1
var _dragging_cam: bool = false
var _scrubbing: bool = false
var _selected_peer_key: String = ""
var _active_touches: Dictionary = {}
var _last_pinch_dist: float = 0.0


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	AudioManager.ensure_menu_music(true)
	_setup_3d_stage()
	_connect_signals()
	_refresh_replay_list()
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _exit_tree() -> void:
	if _battlefield != null and is_instance_valid(_battlefield):
		_battlefield.cleanup_battlefield()


func _process(delta: float) -> void:
	if _current_replay.is_empty() or _battlefield == null:
		return
	if _is_playing and not _scrubbing:
		var spd := float(SPEED_PRESETS[_speed_idx])
		_playback_time += delta * spd
		if _playback_time >= _duration_sec:
			_playback_time = _duration_sec
			_is_playing = false
			_play_pause_button.text = "PLAY"
	_timeline_slider.set_value_no_signal(_playback_time)
	_update_time_label()
	_battlefield.update_playback(_playback_time, delta)


func _setup_3d_stage() -> void:
	if _subviewport == null or GameStateManager.is_dedicated_server:
		return
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.04, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.62, 0.78)
	env.ambient_light_energy = 0.75
	env_node.environment = env
	_subviewport.add_child(env_node)

	var dir_light := DirectionalLight3D.new()
	dir_light.shadow_enabled = false
	dir_light.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	dir_light.light_energy = 1.1
	dir_light.light_color = Color(0.75, 0.92, 1.0)
	_subviewport.add_child(dir_light)

	_battlefield = HoloBattlefieldViewScript.new()
	_subviewport.add_child(_battlefield)
	if _battlefield.camera != null:
		_battlefield.camera.current = true


func _connect_signals() -> void:
	_replay_select.item_selected.connect(_on_replay_selected)
	_delete_button.pressed.connect(_on_delete_pressed)
	_trails_button.pressed.connect(_on_trails_pressed)
	_cinematic_button.pressed.connect(_on_cinematic_pressed)
	_skip_event_button.pressed.connect(_on_skip_event_pressed)
	_reset_cam_button.pressed.connect(_on_reset_cam_pressed)
	_close_button.pressed.connect(_on_close_pressed)

	_zoom_in_button.pressed.connect(func() -> void: _zoom_by(-10.0))
	_zoom_out_button.pressed.connect(func() -> void: _zoom_by(10.0))

	_play_pause_button.pressed.connect(_on_play_pause_pressed)
	_restart_button.pressed.connect(_on_restart_pressed)
	_prev_event_button.pressed.connect(func() -> void: _jump_relative_event(-1))
	_next_event_button.pressed.connect(func() -> void: _jump_relative_event(1))
	_speed_button.pressed.connect(_on_speed_pressed)

	_timeline_slider.drag_started.connect(func() -> void: _scrubbing = true)
	_timeline_slider.drag_ended.connect(func(_changed: bool) -> void: _scrubbing = false)
	_timeline_slider.value_changed.connect(_on_slider_value_changed)
	_viewport_container.gui_input.connect(_on_viewport_gui_input)


func _refresh_replay_list() -> void:
	_replay_select.clear()
	_replays_meta = MatchReplayManager.list_replays()
	if _replays_meta.is_empty():
		_current_replay = {}
		_subtitle_label.text = "NO RECORDED MATCHES YET — PLAY A MATCH TO RECORD"
		_delete_button.disabled = true
		_clear_lists()
		if _battlefield != null:
			_battlefield.cleanup_battlefield()
		return

	_delete_button.disabled = false
	var target_idx := 0
	for i in range(_replays_meta.size()):
		var m: Dictionary = _replays_meta[i]
		var mode_str := "TDM" if int(m["game_mode"]) == NetworkProtocol.GameMode.TEAM_DEATHMATCH else "FFA"
		var net_str := "ONLINE" if bool(m["is_online"]) else "OFFLINE"
		var label := "%s | %s (%s) %s" % [str(m["map_name"]), mode_str, net_str, _fmt_time(float(m["duration_sec"]))]
		_replay_select.add_item(label, i)
		if str(m["match_id"]) == MatchReplayManager.last_completed_match_id:
			target_idx = i
	_replay_select.select(target_idx)
	_load_replay_by_index(target_idx)


func _load_replay_by_index(idx: int) -> void:
	if idx < 0 or idx >= _replays_meta.size():
		return
	var meta: Dictionary = _replays_meta[idx]
	var data := MatchReplayManager.load_replay(str(meta["path"]))
	if data.is_empty():
		_status_label.text = "CORRUPTED REPLAY"
		return
	_current_replay = data
	_duration_sec = maxf(0.2, float(_current_replay.get("duration_sec", 0.2)))
	_playback_time = 0.0
	_is_playing = true
	_selected_peer_key = ""
	_play_pause_button.text = "PAUSE"
	_timeline_slider.min_value = 0.0
	_timeline_slider.max_value = _duration_sec
	_timeline_slider.value = 0.0

	var mode_str := "TEAM DEATHMATCH" if int(_current_replay.get("game_mode", 0)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH else "FREE FOR ALL"
	_subtitle_label.text = "%s // %s // %s" % [str(_current_replay.get("map_name", "ARENA")), mode_str, str(_current_replay.get("winner_title", ""))]
	_status_label.text = "%d SNAPSHOTS" % (_current_replay.get("snapshots", []) as Array).size()

	if _battlefield != null:
		_battlefield.load_replay_battlefield(_current_replay)
	_populate_players()
	_populate_events()
	_update_focus_card()
	_update_time_label()


func _clear_lists() -> void:
	for c in _player_list.get_children():
		c.queue_free()
	for c in _event_list.get_children():
		c.queue_free()
	_focus_label.text = "No replay loaded."


func _populate_players() -> void:
	for c in _player_list.get_children():
		c.queue_free()
	var players: Dictionary = _current_replay.get("players", {})
	var is_tdm := int(_current_replay.get("game_mode", 0)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	var keys := players.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		return int(players[a].get("score", 0)) > int(players[b].get("score", 0))
	)
	for key: String in keys:
		var p: Dictionary = players[key]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix := ""
		if is_tdm:
			prefix = "[B] " if int(p.get("team_id", 0)) == 1 else "[R] "
		btn.text = "%s%s (%dK)" % [prefix, str(p.get("name", key)).substr(0, 14), int(p.get("kills", 0))]
		if _battlefield != null:
			btn.modulate = _battlefield.get_player_color(key).lightened(0.35)
		btn.pressed.connect(func() -> void: _select_player(key))
		row.add_child(btn)

		var tbtn := Button.new()
		tbtn.custom_minimum_size = Vector2(36, 0)
		tbtn.text = "T"
		tbtn.tooltip_text = "Toggle trail"
		tbtn.pressed.connect(func() -> void:
			if _battlefield != null:
				var nv := not _battlefield.is_player_trail_visible(key)
				_battlefield.set_player_trail_visible(key, nv)
				tbtn.modulate = Color.WHITE if nv else Color(0.45, 0.45, 0.45)
		)
		row.add_child(tbtn)
		_player_list.add_child(row)


func _populate_events() -> void:
	for c in _event_list.get_children():
		c.queue_free()
	var events: Array = _current_replay.get("events", [])
	for ev: Dictionary in events:
		var t := float(ev.get("t", 0.0))
		var etype := str(ev.get("type", ""))
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "[%s] %s" % [_fmt_time(t), str(ev.get("label", etype))]
		if etype == "kill":
			btn.modulate = Color(1.0, 0.62, 0.58)
		elif etype == "score":
			btn.modulate = Color(0.58, 0.92, 1.0)
		elif etype == "disconnect":
			btn.modulate = Color(0.95, 0.78, 0.42)
		btn.pressed.connect(func() -> void: _seek_to(t))
		_event_list.add_child(btn)


func _select_player(key: String) -> void:
	_selected_peer_key = "" if _selected_peer_key == key else key
	if _battlefield != null:
		_battlefield.select_player(_selected_peer_key)
		if _selected_peer_key.is_empty():
			_battlefield.reset_overview()
	_update_focus_card()


func _update_focus_card() -> void:
	if _selected_peer_key.is_empty() or _current_replay.is_empty():
		_focus_label.text = "Overview Mode\nTap an operator above to lock camera & inspect stats."
		return
	var players: Dictionary = _current_replay.get("players", {})
	if not players.has(_selected_peer_key):
		return
	var p: Dictionary = players[_selected_peer_key]
	var op_info := CharacterRegistryScript.get_character(str(p.get("operator_id", "op_vanguard_m")))
	var op_name := str(op_info.get("name", "OPERATOR"))
	var is_tdm := int(_current_replay.get("game_mode", 0)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	var team_str := "FFA" if not is_tdm else ("BLUE" if int(p.get("team_id", 0)) == 1 else "RED")
	var pid := int(p.get("peer_id", -1))
	var ev_count := 0
	for ev: Dictionary in _current_replay.get("events", []):
		if int(ev.get("actor_id", 0)) == pid or int(ev.get("target_id", 0)) == pid:
			ev_count += 1
	_focus_label.text = "%s (%s)\nTeam: %s | K:%d D:%d S:%d\nRecorded Events: %d" % [
		str(p.get("name", "")), op_name, team_str,
		int(p.get("kills", 0)), int(p.get("deaths", 0)), int(p.get("score", 0)),
		ev_count
	]


func _seek_to(t: float) -> void:
	_playback_time = clampf(t, 0.0, _duration_sec)
	_timeline_slider.set_value_no_signal(_playback_time)
	_update_time_label()
	if _battlefield != null:
		_battlefield.update_playback(_playback_time, 0.016)


func _jump_relative_event(dir: int) -> void:
	var events: Array = _current_replay.get("events", [])
	if events.is_empty():
		return
	if dir > 0:
		for ev: Dictionary in events:
			var t := float(ev.get("t", 0.0))
			if t > _playback_time + 0.15:
				_seek_to(t)
				return
		_seek_to(_duration_sec)
	else:
		for i in range(events.size() - 1, -1, -1):
			var t := float((events[i] as Dictionary).get("t", 0.0))
			if t < _playback_time - 0.35:
				_seek_to(t)
				return
		_seek_to(0.0)


func _on_replay_selected(idx: int) -> void:
	_load_replay_by_index(idx)


func _on_delete_pressed() -> void:
	var idx := _replay_select.selected
	if idx < 0 or idx >= _replays_meta.size():
		return
	var mid := str(_replays_meta[idx]["match_id"])
	MatchReplayManager.delete_replay(mid)
	_refresh_replay_list()


func _on_trails_pressed() -> void:
	if _battlefield == null:
		return
	var next_mode := (int(_battlefield.trail_mode) + 1) % 3
	_battlefield.set_trail_mode(next_mode as HoloBattlefieldView.TrailMode)
	match next_mode:
		HoloBattlefieldView.TrailMode.ALL:
			_trails_button.text = "TRAILS: ALL"
		HoloBattlefieldView.TrailMode.SELECTED_ONLY:
			_trails_button.text = "TRAILS: FOCUS"
		HoloBattlefieldView.TrailMode.OFF:
			_trails_button.text = "TRAILS: OFF"


func _on_cinematic_pressed() -> void:
	if _battlefield == null:
		return
	_battlefield.cinematic_mode = not _battlefield.cinematic_mode
	_cinematic_button.text = "CINEMATIC: ON" if _battlefield.cinematic_mode else "CINEMATIC: OFF"
	_skip_event_button.visible = _battlefield.cinematic_mode


func _on_skip_event_pressed() -> void:
	if _battlefield != null:
		_battlefield.skip_cinematic_event()


func _on_reset_cam_pressed() -> void:
	_selected_peer_key = ""
	if _battlefield != null:
		_battlefield.cinematic_mode = false
		_cinematic_button.text = "CINEMATIC: OFF"
		_skip_event_button.visible = false
		_battlefield.reset_overview()
	_update_focus_card()


func _on_play_pause_pressed() -> void:
	if _current_replay.is_empty():
		return
	if not _is_playing and _playback_time >= _duration_sec - 0.05:
		_playback_time = 0.0
	_is_playing = not _is_playing
	_play_pause_button.text = "PAUSE" if _is_playing else "PLAY"


func _on_restart_pressed() -> void:
	_playback_time = 0.0
	_is_playing = true
	_play_pause_button.text = "PAUSE"
	if _battlefield != null:
		_battlefield.update_playback(0.0, 0.016)


func _on_speed_pressed() -> void:
	_speed_idx = (_speed_idx + 1) % SPEED_PRESETS.size()
	_speed_button.text = "SPEED: %.1fx" % float(SPEED_PRESETS[_speed_idx])


func _on_slider_value_changed(val: float) -> void:
	if _scrubbing:
		_playback_time = val
		_update_time_label()
		if _battlefield != null:
			_battlefield.update_playback(_playback_time, 0.016)


func _zoom_by(delta_dist: float) -> void:
	if _battlefield != null:
		_battlefield.zoom_camera(delta_dist)


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _battlefield == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_cam = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_battlefield.zoom_camera(-7.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_battlefield.zoom_camera(7.0)
	elif event is InputEventMouseMotion and _dragging_cam:
		var mm := event as InputEventMouseMotion
		_battlefield.orbit_camera(-mm.relative.x * 0.008, mm.relative.y * 0.008)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_active_touches[st.index] = st.position
		else:
			_active_touches.erase(st.index)
			_last_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_active_touches[sd.index] = sd.position
		if _active_touches.size() == 1:
			_battlefield.orbit_camera(-sd.relative.x * 0.008, sd.relative.y * 0.008)
		elif _active_touches.size() >= 2:
			var keys := _active_touches.keys()
			var p0: Vector2 = _active_touches[keys[0]]
			var p1: Vector2 = _active_touches[keys[1]]
			var dist := p0.distance_to(p1)
			if _last_pinch_dist > 0.0:
				_battlefield.zoom_camera((_last_pinch_dist - dist) * 0.25)
			_last_pinch_dist = dist


func _on_close_pressed() -> void:
	if _battlefield != null:
		_battlefield.cleanup_battlefield()
	var target := MatchReplayManager.return_scene_path
	if target.is_empty():
		target = "res://scenes/ui/main_menu.tscn"
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(target)


func _update_time_label() -> void:
	_time_label.text = "%s / %s" % [_fmt_time(_playback_time), _fmt_time(_duration_sec)]


static func _fmt_time(sec: float) -> String:
	var s := maxi(0, int(sec))
	return "%02d:%02d" % [s / 60, s % 60]
