class_name ThirdPersonCamera
extends Node3D
## Smooth third-person orbit camera with collision avoidance via SpringArm3D.

@export var min_pitch_deg: float = -45.0
@export var max_pitch_deg: float = 65.0
@export var follow_smoothness: float = 18.0
@export var base_fov: float = 72.0
@export var aim_fov: float = 55.0
@export var fov_lerp_speed: float = 12.0

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var _yaw: float = 0.0
var _pitch: float = -0.32
var _is_active: bool = true
var _target_height: float = 1.5
var _current_height: float = 1.5
var _recoil_pitch_offset: float = 0.0
var _recoil_yaw_offset: float = 0.0
var _recoil_recovery: float = 10.0
var _landing_dip: float = 0.0
var _is_sprinting: bool = false


func set_sprinting(sprinting: bool) -> void:
	_is_sprinting = sprinting


func trigger_landing_dip(impact_speed: float) -> void:
	if impact_speed > 3.0:
		_landing_dip = clampf((impact_speed - 3.0) * 0.014, 0.02, 0.11)


func set_target_height(h: float) -> void:
	_target_height = clampf(h, 0.4, 1.8)


func _ready() -> void:
	top_level = true
	snap_to_target()


func set_camera_active(active: bool) -> void:
	_is_active = active
	if camera != null:
		camera.current = active


func get_yaw() -> float:
	return _yaw


func snap_to_target() -> void:
	var parent_node := get_parent() as Node3D
	if parent_node != null:
		global_position = parent_node.global_position + Vector3(0.0, _current_height, 0.0)
		rotation.y = _yaw


func set_yaw_and_snap(yaw: float) -> void:
	_yaw = yaw
	_pitch = -0.32
	if spring_arm != null:
		spring_arm.rotation.x = _pitch
	snap_to_target()


func _process(delta: float) -> void:
	if not _is_active or GameStateManager.is_dedicated_server:
		return

	_landing_dip = lerpf(_landing_dip, 0.0, clampf(14.0 * delta, 0.0, 1.0))
	_current_height = lerpf(_current_height, _target_height, clampf(10.0 * delta, 0.0, 1.0))
	var parent_node := get_parent() as Node3D
	if parent_node != null:
		var target_pos := parent_node.global_position + Vector3(0.0, _current_height - _landing_dip, 0.0)
		global_position = global_position.lerp(target_pos, clampf(follow_smoothness * delta, 0.0, 1.0))

	var look_delta := InputManager.consume_look_delta()
	var is_aiming := InputManager.is_aim_held()
	var is_scoped := _is_scoped_weapon_active()
	if look_delta.length_squared() > 0.0:
		var aim_mult := 1.0
		if is_aiming:
			var gen_aim := float(ConfigManager.get_value("controls", "aim_sensitivity", 0.85))
			var ads_sens := float(ConfigManager.get_value("controls", "ads_sensitivity", 0.75))
			aim_mult = gen_aim * ads_sens
			if is_scoped:
				aim_mult *= float(ConfigManager.get_value("controls", "scope_sensitivity", 0.55))
		var invert_y := bool(ConfigManager.get_value("controls", "invert_y", false))
		var y_sign := 1.0 if invert_y else -1.0
		_yaw -= look_delta.x * 0.01 * aim_mult
		_pitch = clampf(
			_pitch + look_delta.y * 0.01 * aim_mult * y_sign,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)

	rotation.y = _yaw + _recoil_yaw_offset
	if spring_arm != null:
		spring_arm.rotation.x = clampf(_pitch + _recoil_pitch_offset, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	var rec_t := clampf(_recoil_recovery * delta, 0.0, 1.0)
	_recoil_pitch_offset = lerpf(_recoil_pitch_offset, 0.0, rec_t)
	_recoil_yaw_offset = lerpf(_recoil_yaw_offset, 0.0, rec_t)

	if camera != null:
		var target_fov := base_fov + (4.5 if _is_sprinting else 0.0)
		if is_aiming:
			target_fov = 36.0 if _get_active_weapon_id() == "sniper_vanguard" else (44.0 if is_scoped else aim_fov)
		camera.fov = lerpf(camera.fov, target_fov, clampf(fov_lerp_speed * delta, 0.0, 1.0))


func _get_active_weapon_id() -> String:
	var parent_node := get_parent()
	if parent_node == null:
		return ""
	var wc := parent_node.get_node_or_null("WeaponController")
	if wc != null and wc.has_method("get_current_weapon"):
		var w: Variant = wc.call("get_current_weapon")
		if w != null and w.get("weapon_id") != null:
			return str(w.get("weapon_id"))
	return ""


func _is_scoped_weapon_active() -> bool:
	var wid := _get_active_weapon_id()
	return wid == "sniper_vanguard" or wid == "m80_marksman"


func apply_recoil(pitch_deg: float, yaw_deg: float, recovery_speed: float = 10.0) -> void:
	if not _is_active or GameStateManager.is_dedicated_server:
		return
	_recoil_recovery = maxf(2.0, recovery_speed)
	_recoil_pitch_offset = clampf(_recoil_pitch_offset + deg_to_rad(pitch_deg), -0.18, 0.22)
	_recoil_yaw_offset = clampf(_recoil_yaw_offset + deg_to_rad(randf_range(-yaw_deg, yaw_deg)), -0.12, 0.12)


func apply_aim_assist(target_yaw: float, target_pitch: float, strength: float, delta: float) -> void:
	if not _is_active or GameStateManager.is_dedicated_server:
		return
	var s := clampf(strength, 0.0, 1.0)
	if s <= 0.001:
		return
	var max_step := deg_to_rad(95.0) * s * delta
	var yaw_diff := wrapf(target_yaw - _yaw, -PI, PI)
	_yaw += clampf(yaw_diff, -max_step, max_step)
	var clamped_pitch := clampf(target_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	var pitch_diff := clamped_pitch - _pitch
	_pitch = clampf(_pitch + clampf(pitch_diff, -max_step, max_step), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	rotation.y = _yaw + _recoil_yaw_offset
	if spring_arm != null:
		spring_arm.rotation.x = clampf(_pitch + _recoil_pitch_offset, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
