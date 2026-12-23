class_name TouchHUD
extends CanvasLayer
## VECTOR STRIKE Android landscape HUD: touch controls, pause menu, death/respawn UI.

const HITMARKER_SFX := preload("res://assets/audio/sfx_hitmarker.wav")
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

@onready var fps_label: Label = $Root/TopBar/FPSLabel
@onready var hp_bar: ProgressBar = $Root/TopLeftStatus/HealthBar
@onready var hp_label: Label = $Root/TopLeftStatus/HealthLabel
@onready var weapon_label: Label = $Root/WeaponPanel/WeaponName
@onready var ammo_label: Label = $Root/WeaponPanel/AmmoLabel
@onready var hitmarker: Label = $Root/Crosshair/Hitmarker

@onready var joystick: Control = $Root/VirtualJoystick
@onready var look_area: Control = $Root/TouchLookArea
@onready var right_controls: Control = $Root/RightControls
@onready var crosshair: Control = $Root/Crosshair

@onready var jump_button: Button = $Root/RightControls/JumpButton
@onready var fire_button: Button = $Root/RightControls/FireButton
@onready var aim_button: Button = $Root/RightControls/AimButton
@onready var reload_button: Button = $Root/RightControls/ReloadButton
@onready var switch_button: Button = $Root/RightControls/SwitchButton
@onready var pause_button: Button = $Root/TopBar/PauseButton

@onready var pause_overlay: Control = $Root/PauseOverlay
@onready var resume_button: Button = $Root/PauseOverlay/Panel/VBox/ResumeButton
@onready var restart_button: Button = $Root/PauseOverlay/Panel/VBox/RestartButton
@onready var main_menu_button: Button = $Root/PauseOverlay/Panel/VBox/MainMenuButton

@onready var death_overlay: Control = $Root/DeathOverlay
@onready var respawn_label: Label = $Root/DeathOverlay/Panel/VBox/RespawnLabel

var _bound_player: PlayerController
var _hitmarker_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if GameStateManager.is_dedicated_server:
		visible = false
		return

	if jump_button != null:
		jump_button.button_down.connect(func(): InputManager.set_touch_jump(true))
		jump_button.button_up.connect(func(): InputManager.set_touch_jump(false))
	if fire_button != null:
		fire_button.button_down.connect(func(): InputManager.set_touch_fire(true))
		fire_button.button_up.connect(func(): InputManager.set_touch_fire(false))
	if aim_button != null:
		aim_button.button_down.connect(func(): InputManager.set_touch_aim(true))
		aim_button.button_up.connect(func(): InputManager.set_touch_aim(false))
	if reload_button != null:
		reload_button.pressed.connect(func(): InputManager.trigger_touch_reload())
	if switch_button != null:
		switch_button.pressed.connect(func(): InputManager.trigger_touch_weapon_switch())
	if pause_button != null:
		pause_button.pressed.connect(_on_pause_pressed)

	if resume_button != null:
		resume_button.pressed.connect(_on_resume_pressed)
	if restart_button != null:
		restart_button.pressed.connect(_on_restart_pressed)
	if main_menu_button != null:
		main_menu_button.pressed.connect(_on_main_menu_pressed)

	if pause_overlay != null:
		pause_overlay.visible = false
	if death_overlay != null:
		death_overlay.visible = false
	if hitmarker != null:
		hitmarker.visible = false

	GameStateManager.pause_toggled.connect(_on_pause_toggled)
	PlayerManager.player_registered.connect(_on_player_registered)
	var existing := PlayerManager.get_local_player()
	if existing is PlayerController:
		_bind_player(existing as PlayerController)


func _exit_tree() -> void:
	if GameStateManager.pause_toggled.is_connected(_on_pause_toggled):
		GameStateManager.pause_toggled.disconnect(_on_pause_toggled)
	if PlayerManager.player_registered.is_connected(_on_player_registered):
		PlayerManager.player_registered.disconnect(_on_player_registered)
	InputManager.reset_inputs()


func _process(delta: float) -> void:
	if not visible:
		return
	if fps_label != null:
		fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0 and hitmarker != null:
			hitmarker.visible = false
	if death_overlay != null and death_overlay.visible and _bound_player != null and respawn_label != null:
		var rem := _bound_player.get_respawn_remaining()
		respawn_label.text = "Respawning in %.1fs..." % rem


func _on_player_registered(_peer_id: int, player_node: Node) -> void:
	if player_node is PlayerController and (player_node as PlayerController).is_local_controlled():
		_bind_player(player_node as PlayerController)


func _bind_player(player: PlayerController) -> void:
	if _bound_player == player:
		return
	_bound_player = player

	if player.health_component != null:
		player.health_component.health_changed.connect(_on_health_changed)
		player.health_component.died.connect(_on_player_died)
		player.health_component.respawned.connect(_on_player_respawned)
		_on_health_changed(player.health_component.current_health, player.health_component.max_health)

	if player.weapon_controller != null:
		player.weapon_controller.weapon_switched.connect(_on_weapon_switched)
		player.weapon_controller.ammo_changed.connect(_on_ammo_changed)
		player.weapon_controller.reload_started.connect(_on_reload_started)
		player.weapon_controller.shot_fired.connect(_on_shot_fired)
		var w := player.weapon_controller.get_current_weapon()
		if w != null:
			_on_weapon_switched(w, player.weapon_controller.get_current_mag(), player.weapon_controller.get_current_reserve())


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
	if hp_bar != null:
		hp_bar.max_value = maximum
		hp_bar.value = current
	if hp_label != null:
		hp_label.text = "HP %d" % int(ceilf(current))


func _on_player_died(_victim_id: int, _attacker_id: int) -> void:
	InputManager.reset_inputs()
	_set_gameplay_controls_visible(false)
	if death_overlay != null:
		death_overlay.visible = true


func _on_player_respawned() -> void:
	if death_overlay != null:
		death_overlay.visible = false
	if GameStateManager.current_state != GameStateManager.State.PAUSED:
		_set_gameplay_controls_visible(true)


func _on_weapon_switched(weapon_data: WeaponData, mag: int, reserve: int) -> void:
	if weapon_label != null and weapon_data != null:
		weapon_label.text = weapon_data.display_name
	_on_ammo_changed(mag, reserve)


func _on_ammo_changed(mag: int, reserve: int) -> void:
	if ammo_label != null:
		ammo_label.text = "%d / %d" % [mag, reserve]


func _on_reload_started(_duration: float) -> void:
	if ammo_label != null:
		ammo_label.text = "RELOADING..."


func _on_shot_fired(hit_actor: bool) -> void:
	if hit_actor:
		if hitmarker != null:
			hitmarker.visible = true
			_hitmarker_timer = 0.14
		AudioManager.play_sfx_2d(HITMARKER_SFX, -3.0)


func _on_pause_pressed() -> void:
	if GameStateManager.current_state == GameStateManager.State.PAUSED:
		_on_resume_pressed()
	else:
		InputManager.reset_inputs()
		GameStateManager.set_paused(true)


func _on_pause_toggled(is_paused: bool) -> void:
	if pause_overlay != null:
		pause_overlay.visible = is_paused
	var is_dead := _bound_player != null and _bound_player.health_component != null and _bound_player.health_component.is_dead
	_set_gameplay_controls_visible(not is_paused and not is_dead)


func _on_resume_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.set_paused(false)


func _on_restart_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.set_paused(false)
	if NetworkManager.is_online_match():
		if multiplayer.is_server():
			NetworkManager.host_restart_match()
		return
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	SceneManager.reload_current_scene()


func _on_main_menu_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.set_paused(false)
	if NetworkManager.is_online_match():
		await NetworkManager.leave_match()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	SceneManager.change_scene(MAIN_MENU_SCENE)
