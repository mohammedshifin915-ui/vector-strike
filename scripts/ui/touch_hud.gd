class_name TouchHUD
extends CanvasLayer
## VECTOR STRIKE Android landscape HUD: icon-based military controls,
## posture controls (Crouch/Prone/Stand), match timer/score, and custom HUD Layout Editor.

const HITMARKER_SFX := preload("res://assets/audio/sfx_hitmarker.wav")
const KILL_SFX := preload("res://assets/audio/sfx_kill.wav")
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const HOLO_WAR_ROOM_SCENE := "res://scenes/ui/holo_war_room.tscn"
const HudLayoutManagerScript := preload("res://scripts/ui/hud_layout_manager.gd")
const FireJoystickScript := preload("res://scripts/ui/fire_joystick.gd")
const MatchMomentTrackerScript := preload("res://scripts/game_modes/match_moment_tracker.gd")

@onready var fps_label: Label = $Root/TopBar/FPSLabel
@onready var match_timer_label: Label = $Root/TopBar/MatchTimerLabel
@onready var score_label: Label = $Root/TopBar/ScoreLabel
@onready var hp_bar: ProgressBar = $Root/TopLeftStatus/HealthBar
@onready var hp_label: Label = $Root/TopLeftStatus/HealthLabel
@onready var weapon_label: Label = $Root/WeaponPanel/WeaponName
@onready var ammo_label: Label = $Root/WeaponPanel/AmmoLabel
@onready var hitmarker: Label = $Root/Crosshair/Hitmarker
@onready var damage_vignette: ColorRect = $Root/DamageVignette
@onready var kill_feed_label: Label = $Root/KillFeedLabel
@onready var minimap: TacticalMinimap = $Root/TacticalMinimap
@onready var damage_direction: DamageDirectionIndicator = $Root/DamageDirectionIndicator

@onready var joystick: Control = $Root/VirtualJoystick
@onready var look_area: Control = $Root/TouchLookArea
@onready var right_controls: Control = $Root/RightControls
@onready var crosshair: Control = $Root/Crosshair
@onready var reticle: Label = $Root/Crosshair/Reticle

@onready var jump_button: Button = $Root/RightControls/JumpButton
@onready var fire_button: Control = $Root/RightControls/FireButton
@onready var aim_button: Button = $Root/RightControls/AimButton
@onready var reload_button: Button = $Root/RightControls/ReloadButton
@onready var switch_button: Button = $Root/RightControls/SwitchButton
@onready var sprint_button: Button = $Root/RightControls/SprintButton
@onready var crouch_button: Button = $Root/RightControls/CrouchButton
@onready var prone_button: Button = $Root/RightControls/ProneButton
@onready var stand_button: Button = $Root/RightControls/StandButton
@onready var medkit_button: Button = $Root/RightControls/MedkitButton
@onready var medkit_count_label: Label = $Root/RightControls/MedkitButton/MedkitCountLabel
@onready var healing_overlay: Control = $Root/HealingOverlay
@onready var healing_label: Label = $Root/HealingOverlay/HealingLabel
@onready var healing_bar: ProgressBar = $Root/HealingOverlay/HealingBar
@onready var pause_button: Button = $Root/TopBar/PauseButton

@onready var pause_overlay: Control = $Root/PauseOverlay
@onready var resume_button: Button = $Root/PauseOverlay/Panel/VBox/ResumeButton
@onready var customize_hud_button: Button = $Root/PauseOverlay/Panel/VBox/CustomizeHudButton
@onready var restart_button: Button = $Root/PauseOverlay/Panel/VBox/RestartButton
@onready var main_menu_button: Button = $Root/PauseOverlay/Panel/VBox/MainMenuButton

@onready var hud_editor_overlay: Control = $Root/HudEditorOverlay
@onready var editor_handles: Control = $Root/HudEditorOverlay/EditorHandles
@onready var editor_selected_label: Label = $Root/HudEditorOverlay/EditorBar/VBox/SelectedLabel
@onready var scale_slider: HSlider = $Root/HudEditorOverlay/EditorBar/VBox/SlidersRow/ScaleSlider
@onready var opacity_slider: HSlider = $Root/HudEditorOverlay/EditorBar/VBox/SlidersRow/OpacitySlider
@onready var editor_preview_button: Button = $Root/HudEditorOverlay/EditorBar/VBox/ButtonsRow/PreviewButton
@onready var editor_reset_button: Button = $Root/HudEditorOverlay/EditorBar/VBox/ButtonsRow/ResetButton
@onready var editor_save_button: Button = $Root/HudEditorOverlay/EditorBar/VBox/ButtonsRow/SaveButton
@onready var editor_cancel_button: Button = $Root/HudEditorOverlay/EditorBar/VBox/ButtonsRow/CancelButton

@onready var death_overlay: Control = $Root/DeathOverlay
@onready var respawn_label: Label = $Root/DeathOverlay/Panel/VBox/RespawnLabel
@onready var scoreboard_overlay: Control = $Root/ScoreboardOverlay
@onready var scoreboard_list: VBoxContainer = $Root/ScoreboardOverlay/Panel/VBox/ScoreList
@onready var play_again_button: Button = $Root/ScoreboardOverlay/Panel/VBox/ButtonsRow/PlayAgainButton
@onready var holo_war_room_button: Button = $Root/ScoreboardOverlay/Panel/VBox/ButtonsRow/HoloWarRoomButton
@onready var exit_menu_button: Button = $Root/ScoreboardOverlay/Panel/VBox/ButtonsRow/ExitMenuButton

var _bound_player: PlayerController
var _match_manager: MatchManager
var _hitmarker_timer: float = 0.0
var _damage_flash_timer: float = 0.0
var _kill_feed_timer: float = 0.0
var _match_elapsed: float = 0.0
var _score: int = 0
var _target_health: float = 200.0
var _max_health: float = 200.0
var _display_health: float = 200.0
var _hp_fill_style: StyleBoxFlat
var _weapon_switch_flash: float = 0.0

var _layout_data: Dictionary = {}
var _pre_edit_layout: Dictionary = {}
var _selected_control_id: String = "fire"
var _dragging_control_id: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var _is_previewing: bool = false

const BASE_SIZES := {
	"joystick": Vector2(180, 180),
	"fire": Vector2(116, 116),
	"aim": Vector2(78, 78),
	"reload": Vector2(78, 78),
	"jump": Vector2(78, 78),
	"crouch": Vector2(78, 78),
	"prone": Vector2(78, 78),
	"stand": Vector2(78, 78),
	"switch": Vector2(78, 78),
	"medkit": Vector2(78, 78),
	"sprint": Vector2(78, 78),
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if GameStateManager.is_dedicated_server:
		visible = false
		return
	visible = true

	_apply_tactical_button_styles()

	if jump_button != null:
		jump_button.button_down.connect(func(): InputManager.set_touch_jump(true))
		jump_button.button_up.connect(func(): InputManager.set_touch_jump(false))
	if aim_button != null:
		aim_button.button_down.connect(func(): InputManager.set_touch_aim(true))
		aim_button.button_up.connect(func(): InputManager.set_touch_aim(false))
	if reload_button != null:
		reload_button.pressed.connect(func(): InputManager.trigger_touch_reload())
	if switch_button != null:
		switch_button.pressed.connect(func(): InputManager.trigger_touch_weapon_switch())
	if sprint_button != null:
		sprint_button.button_down.connect(_on_sprint_button_down)
		sprint_button.button_up.connect(_on_sprint_button_up)
		sprint_button.visibility_changed.connect(func():
			if not sprint_button.visible:
				InputManager.set_touch_sprint(false)
		)
	if crouch_button != null:
		crouch_button.pressed.connect(func(): InputManager.trigger_touch_crouch())
	if prone_button != null:
		prone_button.pressed.connect(func(): InputManager.trigger_touch_prone())
	if stand_button != null:
		stand_button.pressed.connect(func(): InputManager.trigger_touch_stand())
	if medkit_button != null:
		medkit_button.pressed.connect(func(): InputManager.trigger_touch_medkit())
	if pause_button != null:
		pause_button.pressed.connect(_on_pause_pressed)

	if resume_button != null:
		resume_button.pressed.connect(_on_resume_pressed)
	if customize_hud_button != null:
		customize_hud_button.pressed.connect(_on_customize_hud_pressed)
	if restart_button != null:
		restart_button.pressed.connect(_on_restart_pressed)
	if main_menu_button != null:
		main_menu_button.pressed.connect(_on_main_menu_pressed)

	if scale_slider != null:
		scale_slider.value_changed.connect(_on_scale_slider_changed)
	if opacity_slider != null:
		opacity_slider.value_changed.connect(_on_opacity_slider_changed)
	if editor_preview_button != null:
		editor_preview_button.pressed.connect(_on_editor_preview_pressed)
	if editor_reset_button != null:
		editor_reset_button.pressed.connect(_on_editor_reset_pressed)
	if editor_save_button != null:
		editor_save_button.pressed.connect(_on_editor_save_pressed)
	if editor_cancel_button != null:
		editor_cancel_button.pressed.connect(_on_editor_cancel_pressed)

	if pause_overlay != null:
		pause_overlay.visible = false
	if hud_editor_overlay != null:
		hud_editor_overlay.visible = false
	if death_overlay != null:
		death_overlay.visible = false
	if scoreboard_overlay != null:
		scoreboard_overlay.visible = false
		scoreboard_overlay.gui_input.connect(_on_scoreboard_gui_input)
	if play_again_button != null:
		play_again_button.pressed.connect(_on_restart_pressed)
	if holo_war_room_button != null:
		holo_war_room_button.pressed.connect(_on_holo_war_room_pressed)
	if exit_menu_button != null:
		exit_menu_button.pressed.connect(_on_main_menu_pressed)
	if hitmarker != null:
		hitmarker.visible = false

	_build_weapon_icon()
	_build_loot_panel()
	_build_moment_banner()
	call_deferred("_bind_loot_manager")

	_layout_data = HudLayoutManagerScript.load_layout()
	get_viewport().size_changed.connect(_apply_hud_layout)
	call_deferred("_apply_hud_layout")
	call_deferred("_bind_match_manager")

	GameStateManager.pause_toggled.connect(_on_pause_toggled)
	PlayerManager.player_registered.connect(_on_player_registered)
	if GraphicsSettings != null and not GraphicsSettings.thermal_warning_changed.is_connected(_on_thermal_warning_changed):
		GraphicsSettings.thermal_warning_changed.connect(_on_thermal_warning_changed)
	var existing := PlayerManager.get_local_player()
	if existing is PlayerController:
		_bind_player(existing as PlayerController)


func _exit_tree() -> void:
	if GameStateManager.pause_toggled.is_connected(_on_pause_toggled):
		GameStateManager.pause_toggled.disconnect(_on_pause_toggled)
	if PlayerManager.player_registered.is_connected(_on_player_registered):
		PlayerManager.player_registered.disconnect(_on_player_registered)
	if GraphicsSettings != null and GraphicsSettings.thermal_warning_changed.is_connected(_on_thermal_warning_changed):
		GraphicsSettings.thermal_warning_changed.disconnect(_on_thermal_warning_changed)
	if _match_manager != null and is_instance_valid(_match_manager):
		if _match_manager.phase_changed.is_connected(_on_match_phase_changed):
			_match_manager.phase_changed.disconnect(_on_match_phase_changed)
	if _loot_manager != null and is_instance_valid(_loot_manager):
		if _loot_manager.nearby_loot_changed.is_connected(_on_nearby_loot_changed):
			_loot_manager.nearby_loot_changed.disconnect(_on_nearby_loot_changed)
	if get_viewport() != null and get_viewport().size_changed.is_connected(_apply_hud_layout):
		get_viewport().size_changed.disconnect(_apply_hud_layout)
	InputManager.reset_inputs()


func _on_fire_button_gui_input(event: InputEvent) -> void:
	if fire_button != null:
		fire_button._gui_input(event)


func _apply_tactical_button_styles() -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.075, 0.095, 0.13, 0.72)
	normal.border_color = Color(0.46, 0.55, 0.66, 0.72)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(18)

	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(0.84, 0.16, 0.20, 0.85)
	pressed.border_color = Color(1.0, 0.36, 0.38, 0.98)
	pressed.set_border_width_all(2)
	pressed.set_corner_radius_all(18)

	var buttons := [jump_button, aim_button, reload_button, switch_button, sprint_button, crouch_button, prone_button, stand_button, medkit_button, pause_button]
	for b in buttons:
		if b == null:
			continue
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", normal)
		b.add_theme_stylebox_override("pressed", pressed)

	# Gunmetal + crimson tactical health bar
	if hp_bar != null:
		var hp_bg := StyleBoxFlat.new()
		hp_bg.bg_color = Color(0.055, 0.075, 0.105, 0.86)
		hp_bg.border_color = Color(0.32, 0.40, 0.50, 0.85)
		hp_bg.set_border_width_all(2)
		hp_bg.set_corner_radius_all(4)
		_hp_fill_style = StyleBoxFlat.new()
		_hp_fill_style.bg_color = Color(0.20, 0.82, 0.58, 0.95)
		_hp_fill_style.set_corner_radius_all(3)
		hp_bar.add_theme_stylebox_override("background", hp_bg)
		hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)

	if healing_bar != null:
		var heal_bg := StyleBoxFlat.new()
		heal_bg.bg_color = Color(0.055, 0.075, 0.105, 0.88)
		heal_bg.border_color = Color(0.32, 0.40, 0.50, 0.85)
		heal_bg.set_border_width_all(1)
		heal_bg.set_corner_radius_all(4)
		var heal_fill := StyleBoxFlat.new()
		heal_fill.bg_color = Color(0.24, 0.86, 0.52, 0.95)
		heal_fill.set_corner_radius_all(3)
		healing_bar.add_theme_stylebox_override("background", heal_bg)
		healing_bar.add_theme_stylebox_override("fill", heal_fill)

	# Gunmetal + brushed steel + crimson overlay panels
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.065, 0.085, 0.115, 0.92)
	panel_sb.border_color = Color(0.86, 0.18, 0.22, 0.85)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(8)
	panel_sb.set_content_margin_all(14)
	for p_path: String in ["Root/PauseOverlay/Panel", "Root/DeathOverlay/Panel", "Root/ScoreboardOverlay/Panel"]:
		var pnl := get_node_or_null(p_path) as PanelContainer
		if pnl != null:
			pnl.add_theme_stylebox_override("panel", panel_sb)

	if kill_feed_label != null:
		var kf_sb := StyleBoxFlat.new()
		kf_sb.bg_color = Color(0.06, 0.08, 0.11, 0.78)
		kf_sb.border_color = Color(0.86, 0.18, 0.22, 0.85)
		kf_sb.border_width_left = 3
		kf_sb.set_corner_radius_all(4)
		kf_sb.set_content_margin_all(6)
		kill_feed_label.add_theme_stylebox_override("normal", kf_sb)


func _get_control_map() -> Dictionary:
	return {
		"joystick": joystick,
		"fire": fire_button,
		"aim": aim_button,
		"reload": reload_button,
		"jump": jump_button,
		"crouch": crouch_button,
		"prone": prone_button,
		"stand": stand_button,
		"switch": switch_button,
		"medkit": medkit_button,
		"sprint": sprint_button,
	}


func _apply_hud_layout() -> void:
	if get_viewport() == null:
		return
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return
	var controls := _get_control_map()
	for cid: String in HudLayoutManagerScript.CONTROL_IDS:
		var ctrl := controls.get(cid, null) as Control
		var entry: Dictionary = _layout_data.get(cid, {})
		HudLayoutManagerScript.apply_to_control(ctrl, BASE_SIZES.get(cid, Vector2(78, 78)), entry, vp_size)


func _process(delta: float) -> void:
	if not visible:
		return
	if fps_label != null:
		fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	if not get_tree().paused:
		if _match_manager != null and _match_manager.current_phase == NetworkProtocol.MatchPhase.IN_PROGRESS:
			var rem := int(ceilf(_match_manager.time_remaining))
			if match_timer_label != null:
				match_timer_label.text = "%02d:%02d" % [rem / 60, rem % 60]
				match_timer_label.modulate = Color(1.0, 0.42, 0.30) if rem <= 10 else Color.WHITE
		else:
			_match_elapsed += delta
			if match_timer_label != null:
				var mins := int(_match_elapsed) / 60
				var secs := int(_match_elapsed) % 60
				match_timer_label.text = "%02d:%02d" % [mins, secs]
				match_timer_label.modulate = Color.WHITE
	if _reticle_bloom > 0.0 and reticle != null:
		_reticle_bloom = maxf(0.0, _reticle_bloom - delta * 2.8)
		reticle.scale = Vector2.ONE * (1.0 + _reticle_bloom)
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if hitmarker != null:
			var peak := 0.65 if _hitmarker_killed else 0.38
			var hm_s := 1.0 + clampf(_hitmarker_timer * 2.6, 0.0, peak)
			hitmarker.scale = Vector2(hm_s, hm_s)
			if _hitmarker_timer <= 0.0:
				hitmarker.visible = false
				hitmarker.scale = Vector2.ONE
	if _weapon_switch_flash > 0.0:
		_weapon_switch_flash = maxf(0.0, _weapon_switch_flash - delta * 3.5)
		var wp := get_node_or_null("Root/WeaponPanel") as Control
		if wp != null:
			wp.modulate = Color(1.0, 1.0 - _weapon_switch_flash * 0.25, 1.0 - _weapon_switch_flash * 0.25, 1.0)
	if hp_bar != null:
		_display_health = lerpf(_display_health, _target_health, clampf(12.0 * delta, 0.0, 1.0))
		hp_bar.value = _display_health
		if _hp_fill_style != null:
			var ratio := _display_health / maxf(1.0, _max_health)
			if ratio <= 0.30:
				_hp_fill_style.bg_color = Color(0.92, 0.20, 0.22, 0.96)
			elif ratio <= 0.60:
				_hp_fill_style.bg_color = Color(0.94, 0.68, 0.20, 0.95)
			else:
				_hp_fill_style.bg_color = Color(0.20, 0.82, 0.58, 0.95)
	if _damage_flash_timer > 0.0:
		_damage_flash_timer -= delta
		if damage_vignette != null:
			damage_vignette.color.a = clampf(_damage_flash_timer * 1.4, 0.0, 0.35)
			if _damage_flash_timer <= 0.0:
				damage_vignette.visible = false
	if _kill_feed_timer > 0.0:
		_kill_feed_timer -= delta
		if _kill_feed_timer <= 0.0 and kill_feed_label != null:
			kill_feed_label.visible = false
	if death_overlay != null and death_overlay.visible and _bound_player != null and respawn_label != null:
		var rem := _bound_player.get_respawn_remaining()
		respawn_label.text = "Respawning in %.1fs..." % rem
	if sprint_button != null and _bound_player != null:
		var is_dead := _bound_player.health_component != null and _bound_player.health_component.is_dead
		var can_sprint := _bound_player.current_posture == PlayerController.Posture.STANDING and not _bound_player.is_healing and not is_dead
		var sprint_mode := str(ConfigManager.get_value("controls", "sprint_mode", "toggle")).to_lower()
		sprint_button.disabled = not can_sprint
		if not can_sprint:
			InputManager.set_touch_sprint(false)
			sprint_button.modulate = Color(0.55, 0.58, 0.62, 0.55)
		else:
			var sprint_active := _bound_player.is_sprinting or (sprint_mode == "toggle" and InputManager.is_sprint_held())
			if sprint_active:
				sprint_button.modulate = Color(1.0, 0.34, 0.34, 1.0)
			else:
				var sp_op := float((_layout_data.get("sprint", {}) as Dictionary).get("opacity", 0.82))
				sprint_button.modulate = Color(1.0, 1.0, 1.0, sp_op)


func _on_sprint_button_down() -> void:
	var sprint_mode := str(ConfigManager.get_value("controls", "sprint_mode", "toggle")).to_lower()
	if sprint_mode == "toggle":
		InputManager.set_touch_sprint(not InputManager.is_sprint_held())
	else:
		InputManager.set_touch_sprint(true)


func _on_sprint_button_up() -> void:
	var sprint_mode := str(ConfigManager.get_value("controls", "sprint_mode", "toggle")).to_lower()
	if sprint_mode != "toggle":
		InputManager.set_touch_sprint(false)


func _on_thermal_warning_changed(active: bool, msg: String) -> void:
	if active and kill_feed_label != null and not msg.is_empty():
		kill_feed_label.text = msg
		kill_feed_label.visible = true
		_kill_feed_timer = 3.5


func _on_player_registered(_peer_id: int, player_node: Node) -> void:
	if player_node is PlayerController and (player_node as PlayerController).is_local_controlled():
		_bind_player(player_node as PlayerController)


func _bind_player(player: PlayerController) -> void:
	if _bound_player == player:
		return
	_bound_player = player
	if minimap != null:
		minimap.bind_player(player)
	if damage_direction != null:
		damage_direction.bind_player(player)
	player.posture_changed.connect(_on_posture_changed)
	player.crosshair_target_changed.connect(_on_crosshair_target_changed)
	player.medkit_count_changed.connect(_on_medkit_count_changed)
	player.healing_started.connect(_on_healing_started)
	player.healing_progress.connect(_on_healing_progress)
	player.healing_completed.connect(_on_healing_ended)
	player.healing_cancelled.connect(_on_healing_ended)
	_on_posture_changed(player.current_posture)
	_on_crosshair_target_changed(player.is_crosshair_on_enemy(), null)
	_on_medkit_count_changed(player.medkit_count)

	if player.health_component != null:
		player.health_component.health_changed.connect(_on_health_changed)
		player.health_component.damaged.connect(_on_player_damaged)
		player.health_component.died.connect(_on_player_died)
		player.health_component.respawned.connect(_on_player_respawned)
		_on_health_changed(player.health_component.current_health, player.health_component.max_health)

	if player.weapon_controller != null:
		player.weapon_controller.weapon_switched.connect(_on_weapon_switched)
		player.weapon_controller.ammo_changed.connect(_on_ammo_changed)
		player.weapon_controller.reload_started.connect(_on_reload_started)
		player.weapon_controller.shot_confirmed.connect(_on_shot_confirmed)
		player.weapon_controller.shot_fired.connect(func(_h: bool): _reticle_bloom = 0.22)
		var w := player.weapon_controller.get_current_weapon()
		if w != null:
			_on_weapon_switched(w, player.weapon_controller.get_current_mag(), player.weapon_controller.get_current_reserve())


func _on_crosshair_target_changed(is_enemy: bool, _target_node: Node3D) -> void:
	if reticle != null:
		reticle.modulate = Color(1.0, 0.2, 0.2, 1.0) if is_enemy else Color(1.0, 1.0, 1.0, 0.92)


func _on_medkit_count_changed(count: int) -> void:
	if medkit_count_label != null:
		medkit_count_label.text = str(count)
	if medkit_button != null:
		medkit_button.disabled = count <= 0


func _on_healing_started(duration: float) -> void:
	if healing_overlay != null:
		healing_overlay.visible = true
	if healing_bar != null:
		healing_bar.max_value = maxf(0.1, duration)
		healing_bar.value = 0.0
	if healing_label != null:
		healing_label.text = "HEALING %.1fs" % duration


func _on_healing_progress(remaining: float, duration: float) -> void:
	if healing_bar != null:
		healing_bar.max_value = maxf(0.1, duration)
		healing_bar.value = clampf(duration - remaining, 0.0, duration)
	if healing_label != null:
		healing_label.text = "HEALING %.1fs" % maxf(0.0, remaining)


func _on_healing_ended(_amount: float = 0.0) -> void:
	if healing_overlay != null:
		healing_overlay.visible = false


func _on_posture_changed(new_posture: int) -> void:
	if stand_button != null and (hud_editor_overlay == null or not hud_editor_overlay.visible):
		stand_button.visible = new_posture != PlayerController.Posture.STANDING
	if crouch_button != null:
		crouch_button.modulate = Color(1.0, 0.82, 0.35, crouch_button.modulate.a) if new_posture == PlayerController.Posture.CROUCHING else Color(1, 1, 1, crouch_button.modulate.a)
	if prone_button != null:
		prone_button.modulate = Color(1.0, 0.82, 0.35, prone_button.modulate.a) if new_posture == PlayerController.Posture.PRONE else Color(1, 1, 1, prone_button.modulate.a)


func _set_gameplay_controls_visible(show_controls: bool) -> void:
	if joystick != null:
		joystick.visible = show_controls
	if look_area != null:
		look_area.visible = show_controls
	if right_controls != null:
		right_controls.visible = show_controls
	if crosshair != null:
		crosshair.visible = show_controls


func _on_health_changed(current: float, maximum: float) -> void:
	_target_health = current
	_max_health = maxf(1.0, maximum)
	if hp_bar != null:
		hp_bar.max_value = _max_health
		if current >= _max_health and _display_health <= 0.0:
			_display_health = current
		hp_bar.value = _display_health
	if hp_label != null:
		hp_label.text = "HP %d / %d" % [int(ceilf(current)), int(ceilf(_max_health))]
		hp_label.modulate = Color(1.0, 0.36, 0.36) if current <= _max_health * 0.30 else Color(0.92, 0.96, 0.99)


func _on_player_died(_victim_id: int, _attacker_id: int) -> void:
	if fire_button != null:
		fire_button.reset_stick()
	InputManager.reset_inputs()
	_set_gameplay_controls_visible(false)
	if _loot_panel != null:
		_loot_panel.visible = false
	if death_overlay != null:
		death_overlay.visible = true


func _on_player_respawned() -> void:
	if death_overlay != null:
		death_overlay.visible = false
	if GameStateManager.current_state != GameStateManager.State.PAUSED:
		_set_gameplay_controls_visible(true)


func _on_weapon_switched(weapon_data: WeaponData, mag: int, reserve: int) -> void:
	if weapon_label != null and weapon_data != null:
		var slot_tag := ""
		if _bound_player != null and _bound_player.weapon_controller != null and _bound_player.weapon_controller.weapon_loadout.size() > 1:
			slot_tag = "[%d/%d] " % [_bound_player.weapon_controller._current_index + 1, _bound_player.weapon_controller.weapon_loadout.size()]
		weapon_label.text = slot_tag + weapon_data.display_name
	if _weapon_icon != null and weapon_data != null:
		_weapon_icon.texture = weapon_data.hud_icon
		_weapon_icon.visible = weapon_data.hud_icon != null
	_weapon_switch_flash = 1.0
	_on_ammo_changed(mag, reserve)


func _on_ammo_changed(mag: int, reserve: int) -> void:
	if ammo_label != null:
		ammo_label.text = "%d  |  %d" % [mag, reserve]
		var low_ammo := mag <= 5
		ammo_label.modulate = Color(1.0, 0.34, 0.34) if low_ammo else Color(0.94, 0.97, 1.0)


func _on_reload_started(_duration: float) -> void:
	if ammo_label != null:
		ammo_label.text = "RELOADING..."
		ammo_label.modulate = Color(0.96, 0.72, 0.24)


func _bind_match_manager() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mm := scene.get_node_or_null("MatchManager") as MatchManager
	if mm == null or _match_manager == mm:
		return
	_match_manager = mm
	_progression_awarded = false
	mm.phase_changed.connect(_on_match_phase_changed)
	mm.scoreboard_updated.connect(_on_scoreboard_updated)
	mm.team_scores_updated.connect(_on_team_scores_updated)
	mm.kill_recorded.connect(_on_match_kill_recorded)
	if _moment_tracker == null:
		_moment_tracker = MatchMomentTrackerScript.new()
		_moment_tracker.name = "MatchMomentTracker"
		add_child(_moment_tracker)
		_moment_tracker.moment_triggered.connect(_on_moment_triggered)
	_moment_tracker.bind_match_manager(mm)
	_refresh_score_display()
	if mm.current_phase == NetworkProtocol.MatchPhase.POST_MATCH:
		_on_match_phase_changed(mm.current_phase)
	elif mm.current_phase == NetworkProtocol.MatchPhase.IN_PROGRESS and not _match_intro_shown:
		_show_match_intro(mm)


func _on_team_scores_updated(_teams: Dictionary = {}) -> void:
	_refresh_score_display()


func _refresh_score_display() -> void:
	if score_label == null:
		return
	if _match_manager != null and _match_manager.game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
		var blue_s := int(_match_manager.team_scores.get(1, 0))
		var red_s := int(_match_manager.team_scores.get(2, 0))
		score_label.text = "BLUE %d - %d RED" % [blue_s, red_s]
	else:
		score_label.text = "SCORE %d" % _score


func _on_match_kill_recorded(killer_id: int, _victim_id: int, killer_name: String, victim_name: String) -> void:
	if kill_feed_label != null and killer_id != 0:
		kill_feed_label.text = "%s eliminated %s" % [killer_name, victim_name]
		kill_feed_label.visible = true
		_kill_feed_timer = 2.0


func _on_scoreboard_updated(entries: Array) -> void:
	if _bound_player != null:
		for e: Dictionary in entries:
			if int(e.get("peer_id", -1)) == _bound_player.peer_id:
				_score = int(e.get("score", _score))
				break
	_refresh_score_display()
	if scoreboard_overlay != null and scoreboard_overlay.visible:
		_populate_scoreboard(entries)


func _on_match_phase_changed(new_phase: NetworkProtocol.MatchPhase) -> void:
	if new_phase == NetworkProtocol.MatchPhase.IN_PROGRESS and _match_manager != null and not _match_intro_shown:
		_show_match_intro(_match_manager)
		return
	if new_phase == NetworkProtocol.MatchPhase.POST_MATCH:
		if _moment_banner != null:
			_moment_banner.visible = false
		_moment_queue.clear()
		InputManager.reset_inputs()
		_set_gameplay_controls_visible(false)
		if _match_manager != null:
			var sorted := _match_manager.get_sorted_scoreboard()
			var local_id := _bound_player.peer_id if _bound_player != null else 1
			var local_team := _bound_player.team_id if _bound_player != null else 0
			var is_tdm := _match_manager.game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH
			var won := false
			if not _match_manager.is_draw:
				if is_tdm:
					var b := _match_manager.get_team_score(1)
					var r := _match_manager.get_team_score(2)
					won = (local_team == 1 and b > r) or (local_team == 2 and r > b)
				elif not sorted.is_empty():
					won = (int(sorted[0].get("peer_id", -1)) == local_id)
			var title_lbl := get_node_or_null("Root/ScoreboardOverlay/Panel/VBox/TitleLabel") as Label
			if title_lbl != null:
				var prefix := "DRAW" if _match_manager.is_draw else ("VICTORY" if won else "DEFEAT")
				title_lbl.text = "%s — %s" % [prefix, _match_manager.winner_title] if not _match_manager.winner_title.is_empty() else prefix
				title_lbl.modulate = Color(0.95, 0.85, 0.35) if _match_manager.is_draw else (Color(0.32, 0.94, 0.56) if won else Color(0.96, 0.36, 0.34))
			_show_mvp_spotlight(sorted)
			_populate_scoreboard(sorted)
			_award_and_show_progression(sorted, won, is_tdm, local_id)
		_animate_scoreboard_in()
		if not NetworkManager.is_online_match():
			get_tree().paused = true


func _populate_scoreboard(entries: Array) -> void:
	if scoreboard_list == null:
		return
	for c in scoreboard_list.get_children():
		c.queue_free()
	var is_tdm := _match_manager != null and _match_manager.game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	var shown := 0
	for e: Dictionary in entries:
		if shown >= 8:
			break
		var lbl := Label.new()
		var tid := int(e.get("team_id", 0))
		var team_prefix := ""
		if is_tdm:
			if tid == 1:
				team_prefix = "[BLUE] "
				lbl.modulate = Color(0.55, 0.80, 1.0, 1.0)
			elif tid == 2:
				team_prefix = "[RED]  "
				lbl.modulate = Color(1.0, 0.52, 0.48, 1.0)
		var pname := (team_prefix + str(e.get("name", "Pilot"))).substr(0, 24)
		lbl.text = "%-24s  %2d  %2d   %4d" % [pname, int(e.get("kills", 0)), int(e.get("deaths", 0)), int(e.get("score", 0))]
		scoreboard_list.add_child(lbl)
		shown += 1


func _on_player_damaged(_amount: float, attacker_id: int) -> void:
	if damage_vignette != null:
		damage_vignette.visible = true
		damage_vignette.color.a = 0.35
		_damage_flash_timer = 0.25
	if damage_direction != null and attacker_id > 0:
		var atk := PlayerManager.get_player(attacker_id)
		if atk is Node3D:
			damage_direction.add_damage_source((atk as Node3D).global_position)


func _on_shot_confirmed(hit_actor: bool, killed_actor: bool) -> void:
	if hit_actor:
		_score += 100 if killed_actor else 10
		_refresh_score_display()
		_hitmarker_killed = killed_actor
		if hitmarker != null:
			hitmarker.modulate = Color(1.0, 0.22, 0.15, 1.0) if killed_actor else Color(1.0, 0.85, 0.35, 1.0)
			hitmarker.visible = true
			_hitmarker_timer = 0.24 if killed_actor else 0.14
		if killed_actor:
			if kill_feed_label != null:
				kill_feed_label.text = "ELIMINATION +100"
				kill_feed_label.visible = true
				_kill_feed_timer = 1.6
			AudioManager.play_sfx_2d(KILL_SFX, -1.5)
		else:
			AudioManager.play_sfx_2d(HITMARKER_SFX, -3.0)


func _on_shot_fired(hit_actor: bool) -> void:
	_on_shot_confirmed(hit_actor, false)


func _on_pause_pressed() -> void:
	if GameStateManager.current_state == GameStateManager.State.PAUSED:
		_on_resume_pressed()
	else:
		InputManager.reset_inputs()
		GameStateManager.set_paused(true)


func _on_pause_toggled(is_paused: bool) -> void:
	var editing := hud_editor_overlay != null and hud_editor_overlay.visible
	if pause_overlay != null:
		pause_overlay.visible = is_paused and not editing
	var is_dead := _bound_player != null and _bound_player.health_component != null and _bound_player.health_component.is_dead
	_set_gameplay_controls_visible((not is_paused or editing) and not is_dead)


func _on_resume_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.set_paused(false)


func _on_customize_hud_pressed() -> void:
	open_hud_editor()


func open_hud_editor() -> void:
	_pre_edit_layout = _layout_data.duplicate(true)
	_is_previewing = false
	if pause_overlay != null:
		pause_overlay.visible = false
	if hud_editor_overlay != null:
		hud_editor_overlay.visible = true
	if stand_button != null:
		stand_button.visible = true
	_set_gameplay_controls_visible(true)
	_rebuild_editor_handles()
	_select_editor_control("fire")


func _rebuild_editor_handles() -> void:
	if editor_handles == null:
		return
	for c in editor_handles.get_children():
		c.queue_free()
	var controls := _get_control_map()
	for cid: String in HudLayoutManagerScript.CONTROL_IDS:
		var ctrl := controls.get(cid, null) as Control
		if ctrl == null:
			continue
		var handle := Button.new()
		handle.name = "Handle_" + cid
		handle.text = cid.to_upper()
		handle.position = ctrl.position
		handle.size = ctrl.size
		handle.modulate = Color(0.25, 0.85, 1.0, 0.55)
		handle.focus_mode = Control.FOCUS_NONE
		handle.gui_input.connect(_on_handle_gui_input.bind(cid, handle))
		editor_handles.add_child(handle)


func _select_editor_control(cid: String) -> void:
	_selected_control_id = cid
	var entry: Dictionary = _layout_data.get(cid, {"scale": 1.0, "opacity": 0.85})
	if editor_selected_label != null:
		editor_selected_label.text = "HUD EDITOR — Drag any control. Selected: %s" % cid.to_upper()
	if scale_slider != null:
		scale_slider.set_value_no_signal(float(entry.get("scale", 1.0)))
	if opacity_slider != null:
		opacity_slider.set_value_no_signal(float(entry.get("opacity", 0.85)))


func _on_handle_gui_input(event: InputEvent, cid: String, handle: Control) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_select_editor_control(cid)
				_dragging_control_id = cid
				_drag_offset = handle.size * 0.5 - mb.position
			else:
				_dragging_control_id = ""
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_select_editor_control(cid)
			_dragging_control_id = cid
			_drag_offset = handle.size * 0.5 - st.position
		else:
			_dragging_control_id = ""
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and _dragging_control_id == cid:
		var vp_size := get_viewport().get_visible_rect().size
		var global_pos: Vector2 = event.position + handle.position + _drag_offset
		var nx := global_pos.x / maxf(1.0, vp_size.x)
		var ny := global_pos.y / maxf(1.0, vp_size.y)
		var entry: Dictionary = _layout_data.get(cid, {}).duplicate()
		var norm := HudLayoutManagerScript.clamp_normalized_pos(nx, ny, handle.size, vp_size)
		entry["nx"] = norm.x
		entry["ny"] = norm.y
		_layout_data[cid] = entry
		_apply_hud_layout()
		var ctrl := _get_control_map().get(cid, null) as Control
		if ctrl != null:
			handle.position = ctrl.position
			handle.size = ctrl.size


func _on_scale_slider_changed(val: float) -> void:
	var entry: Dictionary = _layout_data.get(_selected_control_id, {}).duplicate()
	entry["scale"] = val
	_layout_data[_selected_control_id] = entry
	_apply_hud_layout()
	_rebuild_editor_handles()


func _on_opacity_slider_changed(val: float) -> void:
	var entry: Dictionary = _layout_data.get(_selected_control_id, {}).duplicate()
	entry["opacity"] = val
	_layout_data[_selected_control_id] = entry
	_apply_hud_layout()


func _on_editor_preview_pressed() -> void:
	_is_previewing = not _is_previewing
	if editor_handles != null:
		editor_handles.visible = not _is_previewing
	if editor_preview_button != null:
		editor_preview_button.text = "EDIT" if _is_previewing else "PREVIEW"


func _on_editor_reset_pressed() -> void:
	_layout_data = HudLayoutManagerScript.reset_layout()
	_apply_hud_layout()
	_rebuild_editor_handles()
	_select_editor_control(_selected_control_id)


func _on_editor_save_pressed() -> void:
	HudLayoutManagerScript.save_layout(_layout_data)
	_close_hud_editor()


func _on_editor_cancel_pressed() -> void:
	_layout_data = _pre_edit_layout.duplicate(true)
	_apply_hud_layout()
	_close_hud_editor()


func _close_hud_editor() -> void:
	_dragging_control_id = ""
	if hud_editor_overlay != null:
		hud_editor_overlay.visible = false
	if pause_overlay != null:
		pause_overlay.visible = true
	if _bound_player != null:
		_on_posture_changed(_bound_player.current_posture)


func _on_restart_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.set_paused(false)
	if NetworkManager.is_online_match():
		if multiplayer.is_server():
			if play_again_button != null:
				play_again_button.disabled = true
			if not NetworkManager.host_restart_match():
				if play_again_button != null:
					play_again_button.disabled = false
				if not NetworkManager.last_error.is_empty():
					push_warning("TouchHUD: %s" % NetworkManager.last_error)
		return
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	SceneManager.reload_current_scene()


func _on_main_menu_pressed() -> void:
	InputManager.reset_inputs()
	get_tree().paused = false
	GameStateManager.set_paused(false)
	if NetworkManager.is_online_match():
		await NetworkManager.leave_match()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	SceneManager.change_scene(MAIN_MENU_SCENE)


func _on_holo_war_room_pressed() -> void:
	InputManager.reset_inputs()
	get_tree().paused = false
	GameStateManager.set_paused(false)
	if NetworkManager.is_online_match():
		await NetworkManager.leave_match()
	MatchReplayManager.return_scene_path = MAIN_MENU_SCENE
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	SceneManager.change_scene(HOLO_WAR_ROOM_SCENE)


var _weapon_icon: TextureRect
var _loot_panel: PanelContainer
var _loot_list: VBoxContainer
var _loot_manager: LootManager
var _active_loot: LootDrop
var _moment_tracker: Node
var _moment_banner: PanelContainer
var _moment_title_lbl: Label
var _moment_sub_lbl: Label
var _moment_queue: Array[Dictionary] = []
var _moment_busy: bool = false
var _progression_awarded: bool = false
var _progression_label: Label
var _mvp_label: Label
var _reticle_bloom: float = 0.0
var _hitmarker_killed: bool = false
var _match_intro_shown: bool = false
var _scoreboard_tween: Tween


func _show_match_intro(mm: MatchManager) -> void:
	_match_intro_shown = true
	var mode_str := "TEAM DEATHMATCH" if mm.game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH else "FREE FOR ALL"
	_on_moment_triggered("match_start", mode_str, "First to %d Eliminations — Good Luck" % mm.kill_limit, Color(0.28, 0.85, 1.0), false)


func _show_mvp_spotlight(sorted: Array) -> void:
	var vbox := get_node_or_null("Root/ScoreboardOverlay/Panel/VBox") as VBoxContainer
	if vbox == null or sorted.is_empty():
		return
	if _mvp_label == null:
		_mvp_label = Label.new()
		_mvp_label.name = "MvpSpotlightLabel"
		_mvp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_mvp_label.modulate = Color(1.0, 0.84, 0.28)
		vbox.add_child(_mvp_label)
		vbox.move_child(_mvp_label, 1)
	var mvp: Dictionary = sorted[0]
	_mvp_label.text = "★ MATCH MVP: %s  (%d KILLS • %d PTS) ★" % [str(mvp.get("name", "Pilot")).to_upper(), int(mvp.get("kills", 0)), int(mvp.get("score", 0))]


func _animate_scoreboard_in() -> void:
	if scoreboard_overlay == null:
		return
	scoreboard_overlay.visible = true
	scoreboard_overlay.modulate = Color(1, 1, 1, 0)
	var panel := get_node_or_null("Root/ScoreboardOverlay/Panel") as Control
	if panel != null:
		panel.scale = Vector2(0.94, 0.94)
	if _scoreboard_tween != null and _scoreboard_tween.is_valid():
		_scoreboard_tween.kill()
	_scoreboard_tween = create_tween()
	_scoreboard_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_scoreboard_tween.set_parallel(true)
	_scoreboard_tween.tween_property(scoreboard_overlay, "modulate:a", 1.0, 0.22)
	if panel != null:
		_scoreboard_tween.tween_property(panel, "scale", Vector2.ONE, 0.22)


func _on_scoreboard_gui_input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.is_pressed():
		if _scoreboard_tween != null and _scoreboard_tween.is_valid():
			_scoreboard_tween.kill()
		if scoreboard_overlay != null:
			scoreboard_overlay.modulate.a = 1.0
		var panel := get_node_or_null("Root/ScoreboardOverlay/Panel") as Control
		if panel != null:
			panel.scale = Vector2.ONE


func _build_moment_banner() -> void:
	var root_ctrl := get_node_or_null("Root") as Control
	if root_ctrl == null:
		return
	_moment_banner = PanelContainer.new()
	_moment_banner.name = "MatchMomentBanner"
	_moment_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moment_banner.anchor_left = 0.32
	_moment_banner.anchor_right = 0.68
	_moment_banner.anchor_top = 0.08
	_moment_banner.anchor_bottom = 0.17
	_moment_banner.modulate = Color(1, 1, 1, 0)
	_moment_banner.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.14, 0.86)
	sb.border_color = Color(0.98, 0.72, 0.22, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	_moment_banner.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_moment_title_lbl = Label.new()
	_moment_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_moment_title_lbl.add_theme_font_size_override("font_size", 18)
	_moment_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moment_sub_lbl = Label.new()
	_moment_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_moment_sub_lbl.add_theme_font_size_override("font_size", 13)
	_moment_sub_lbl.modulate = Color(0.84, 0.90, 0.96)
	_moment_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_moment_title_lbl)
	vbox.add_child(_moment_sub_lbl)
	_moment_banner.add_child(vbox)
	root_ctrl.add_child(_moment_banner)


func _on_moment_triggered(_mid: String, title: String, subtitle: String, accent: Color, is_local: bool) -> void:
	if is_local and _bound_player != null and _bound_player.camera_rig != null:
		_bound_player.camera_rig.add_recoil(0.014, 0.0)
	_moment_queue.append({"title": title, "sub": subtitle, "accent": accent})
	if not _moment_busy:
		_play_next_moment()


func _play_next_moment() -> void:
	if _moment_queue.is_empty() or _moment_banner == null:
		_moment_busy = false
		return
	_moment_busy = true
	var item: Dictionary = _moment_queue.pop_front()
	_moment_title_lbl.text = str(item.get("title", ""))
	_moment_title_lbl.modulate = item.get("accent", Color.WHITE) as Color
	_moment_sub_lbl.text = str(item.get("sub", ""))
	var sb := _moment_banner.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.border_color = item.get("accent", Color.WHITE) as Color
	_moment_banner.visible = true
	if kill_feed_label != null:
		kill_feed_label.visible = false
	_moment_banner.modulate = Color(1, 1, 1, 0)
	_moment_banner.scale = Vector2(0.92, 0.92)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_moment_banner, "modulate:a", 1.0, 0.18)
	tw.tween_property(_moment_banner, "scale", Vector2.ONE, 0.18)
	tw.chain().tween_interval(1.65)
	tw.chain().tween_property(_moment_banner, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(func():
		_moment_banner.visible = false
		_play_next_moment()
	)


func _award_and_show_progression(sorted: Array, won: bool, is_tdm: bool, local_id: int) -> void:
	if _progression_awarded or GameStateManager.is_dedicated_server:
		return
	_progression_awarded = true
	var kills := 0
	var deaths := 0
	var is_mvp := (not sorted.is_empty() and int(sorted[0].get("peer_id", -1)) == local_id)
	for e: Dictionary in sorted:
		if int(e.get("peer_id", -1)) == local_id:
			kills = int(e.get("kills", 0))
			deaths = int(e.get("deaths", 0))
			break
	var m_stats: Dictionary = _moment_tracker.call("get_session_moment_stats") if _moment_tracker != null else {}
	var award := ProgressionManager.award_match_result({
		"kills": kills,
		"deaths": deaths,
		"won": won,
		"is_mvp": is_mvp,
		"is_tdm": is_tdm,
		"double_kills": int(m_stats.get("double_kills", 0)),
		"triple_kills": int(m_stats.get("triple_kills", 0)),
	})
	var vbox := get_node_or_null("Root/ScoreboardOverlay/Panel/VBox") as VBoxContainer
	if vbox == null:
		return
	if _progression_label == null:
		_progression_label = Label.new()
		_progression_label.name = "ProgressionSummaryLabel"
		_progression_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_progression_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_progression_label.modulate = Color(0.76, 0.92, 1.0)
		vbox.add_child(_progression_label)
		var btn_row := vbox.get_node_or_null("ButtonsRow")
		if btn_row != null:
			vbox.move_child(_progression_label, btn_row.get_index())
	var parts: Array[String] = ["+%d XP  |  LVL %d (%d/%d XP)" % [int(award.get("xp_gained", 0)), ProgressionManager.level, ProgressionManager.xp, ProgressionManager.get_xp_for_level(ProgressionManager.level)]]
	if bool(award.get("leveled_up", false)):
		parts.append("LEVEL UP!")
	if is_mvp:
		parts.append("MVP HONORS")
	var ach: Array = award.get("new_achievements", [])
	if not ach.is_empty():
		parts.append("Achievement: %s" % str(ProgressionManager.ACHIEVEMENTS.get(ach[0], {}).get("name", ach[0])))
	var ch: Array = award.get("completed_challenges", [])
	if not ch.is_empty():
		parts.append("Challenge: %s" % str(ch[0]))
	_progression_label.text = "  •  ".join(parts)


func _build_weapon_icon() -> void:
	var wp := get_node_or_null("Root/WeaponPanel") as Control
	if wp == null:
		return
	_weapon_icon = TextureRect.new()
	_weapon_icon.name = "WeaponIcon"
	_weapon_icon.custom_minimum_size = Vector2(44, 44)
	_weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weapon_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weapon_icon.position = Vector2(-52, 4)
	_weapon_icon.size = Vector2(44, 44)
	_weapon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_icon.visible = false
	wp.add_child(_weapon_icon)


func _build_loot_panel() -> void:
	var root_ctrl := get_node_or_null("Root") as Control
	if root_ctrl == null:
		return
	_loot_panel = PanelContainer.new()
	_loot_panel.name = "LootPanel"
	_loot_panel.anchor_left = 0.34
	_loot_panel.anchor_right = 0.66
	_loot_panel.anchor_top = 0.62
	_loot_panel.anchor_bottom = 0.88
	_loot_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.13, 0.88)
	sb.border_color = Color(0.95, 0.68, 0.18, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	_loot_panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	var title := Label.new()
	title.text = "NEARBY LOOT — TAP TO PICK UP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.modulate = Color(0.98, 0.78, 0.28)
	vbox.add_child(title)

	_loot_list = VBoxContainer.new()
	_loot_list.add_theme_constant_override("separation", 4)
	vbox.add_child(_loot_list)
	_loot_panel.add_child(vbox)
	root_ctrl.add_child(_loot_panel)


func _bind_loot_manager() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var lm := scene.get_node_or_null("LootManager") as LootManager
	if lm == null or _loot_manager == lm:
		return
	_loot_manager = lm
	lm.nearby_loot_changed.connect(_on_nearby_loot_changed)


func _on_nearby_loot_changed(drop: LootDrop) -> void:
	_active_loot = drop
	_refresh_loot_panel()


func _refresh_loot_panel() -> void:
	if _loot_panel == null or _loot_list == null:
		return
	for c in _loot_list.get_children():
		c.queue_free()
	if _active_loot == null or not is_instance_valid(_active_loot) or _bound_player == null or (_bound_player.health_component != null and _bound_player.health_component.is_dead):
		_loot_panel.visible = false
		return
	var avail := _active_loot.get_available_items()
	if avail.is_empty():
		_loot_panel.visible = false
		return
	for item: Dictionary in avail:
		var idx := int(item.get("index", 0))
		var item_type := str(item.get("item_type", "weapon"))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 38)
		btn.focus_mode = Control.FOCUS_NONE
		if item_type == "medkit":
			var cnt := maxi(1, int(item.get("count", 1)))
			var max_mk := int(ConfigManager.get_value("gameplay", "medkit_max_count", 4))
			var is_full := _bound_player.medkit_count >= max_mk
			btn.text = "MEDKIT x%d  [%s]" % [cnt, "FULL" if is_full else "TAKE"]
			btn.disabled = is_full
		else:
			var wid := str(item.get("weapon_id", ""))
			var wname := str(item.get("display_name", wid))
			var mag := int(item.get("mag_ammo", 0))
			var res := int(item.get("reserve_ammo", 0))
			var action_tag := "EQUIP"
			if _bound_player.weapon_controller != null:
				if _bound_player.weapon_controller.find_weapon_slot(wid) >= 0:
					action_tag = "+AMMO"
				elif _bound_player.weapon_controller.weapon_loadout.size() >= WeaponController.MAX_SLOTS:
					action_tag = "SWAP"
			btn.text = "%s (%d+%d)  [%s]" % [wname, mag, res, action_tag]
		btn.pressed.connect(_on_loot_item_pressed.bind(_active_loot.loot_id, idx))
		_loot_list.add_child(btn)
	_loot_panel.visible = true


func _on_loot_item_pressed(loot_id: int, item_index: int) -> void:
	if _loot_manager != null and _bound_player != null:
		_loot_manager.request_pickup(_bound_player, loot_id, item_index)
		_refresh_loot_panel()
