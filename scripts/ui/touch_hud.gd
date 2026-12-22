class_name TouchHUD
extends CanvasLayer
## VECTOR STRIKE Android landscape HUD: touch controls, weapon/ammo, HP, and hitmarker.

const HITMARKER_SFX := preload("res://assets/audio/sfx_hitmarker.wav")

@onready var fps_label: Label = $Root/TopBar/FPSLabel
@onready var hp_bar: ProgressBar = $Root/TopLeftStatus/HealthBar
@onready var hp_label: Label = $Root/TopLeftStatus/HealthLabel
@onready var weapon_label: Label = $Root/WeaponPanel/WeaponName
@onready var ammo_label: Label = $Root/WeaponPanel/AmmoLabel
@onready var hitmarker: Label = $Root/Crosshair/Hitmarker

@onready var jump_button: Button = $Root/RightControls/JumpButton
@onready var fire_button: Button = $Root/RightControls/FireButton
@onready var aim_button: Button = $Root/RightControls/AimButton
@onready var reload_button: Button = $Root/RightControls/ReloadButton
@onready var switch_button: Button = $Root/RightControls/SwitchButton
@onready var pause_button: Button = $Root/TopBar/PauseButton

var _bound_player: PlayerController
var _hitmarker_timer: float = 0.0


func _ready() -> void:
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

	if hitmarker != null:
		hitmarker.visible = false

	PlayerManager.player_registered.connect(_on_player_registered)
	var existing := PlayerManager.get_local_player()
	if existing is PlayerController:
		_bind_player(existing as PlayerController)


func _process(delta: float) -> void:
	if not visible:
		return
	if fps_label != null:
		fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0 and hitmarker != null:
			hitmarker.visible = false


func _on_player_registered(_peer_id: int, player_node: Node) -> void:
	if player_node is PlayerController and (player_node as PlayerController).is_local_controlled():
		_bind_player(player_node as PlayerController)


func _bind_player(player: PlayerController) -> void:
	if _bound_player == player:
		return
	_bound_player = player

	if player.health_component != null:
		player.health_component.health_changed.connect(_on_health_changed)
		_on_health_changed(player.health_component.current_health, player.health_component.max_health)

	if player.weapon_controller != null:
		player.weapon_controller.weapon_switched.connect(_on_weapon_switched)
		player.weapon_controller.ammo_changed.connect(_on_ammo_changed)
		player.weapon_controller.reload_started.connect(_on_reload_started)
		player.weapon_controller.shot_fired.connect(_on_shot_fired)
		var w := player.weapon_controller.get_current_weapon()
		if w != null:
			_on_weapon_switched(w, player.weapon_controller.get_current_mag(), player.weapon_controller.get_current_reserve())


func _on_health_changed(current: float, maximum: float) -> void:
	if hp_bar != null:
		hp_bar.max_value = maximum
		hp_bar.value = current
	if hp_label != null:
		hp_label.text = "HP %d" % int(ceilf(current))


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
	var should_pause := GameStateManager.current_state != GameStateManager.State.PAUSED
	GameStateManager.set_paused(should_pause)
