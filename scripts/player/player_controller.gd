class_name PlayerController
extends CharacterBody3D
## Third-person 3D character controller with clean input/movement/presentation separation.

signal jumped
signal landed
signal state_updated(state: Dictionary)

@export_group("Movement")
@export var move_speed: float = 7.5
@export var acceleration: float = 14.0
@export var deceleration: float = 16.0
@export var air_control: float = 0.45
@export var jump_velocity: float = 7.2
@export var gravity_multiplier: float = 1.6
@export var rotation_speed: float = 12.0
@export var coyote_time: float = 0.12

@export_group("Multiplayer")
@export var peer_id: int = 1
@export var is_bot: bool = false

@onready var camera_rig: ThirdPersonCamera = $CameraRig
@onready var visual_root: Node3D = $VisualRoot
@onready var weapon_mount: Marker3D = $VisualRoot/WeaponMount

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _coyote_timer: float = 0.0
var _was_on_floor: bool = false
var _external_move_input: Vector2 = Vector2.ZERO
var _external_jump_requested: bool = false
var _external_look_yaw: float = 0.0


func _ready() -> void:
	if is_bot or not is_local_controlled():
		if camera_rig != null:
			camera_rig.set_camera_active(false)
	else:
		if camera_rig != null:
			camera_rig.set_camera_active(true)

	PlayerManager.register_player(peer_id, self)


func _exit_tree() -> void:
	PlayerManager.unregister_player(peer_id)


func _physics_process(delta: float) -> void:
	if GameStateManager.is_dedicated_server:
		_process_movement(delta, _external_move_input, _external_jump_requested, _external_look_yaw)
		_external_jump_requested = false
		return

	if is_bot:
		_process_movement(delta, _external_move_input, _external_jump_requested, _external_look_yaw)
		_external_jump_requested = false
		return

	if not is_local_controlled():
		return

	var move_input := InputManager.get_move_vector()
	var jump_pressed := InputManager.consume_jump_pressed()
	var yaw := camera_rig.get_yaw() if camera_rig != null else rotation.y
	_process_movement(delta, move_input, jump_pressed, yaw)


func is_local_controlled() -> bool:
	if is_bot or GameStateManager.is_dedicated_server:
		return false
	if multiplayer.has_multiplayer_peer():
		return peer_id == multiplayer.get_unique_id()
	return true


func set_ai_input(move_input: Vector2, jump_pressed: bool, target_yaw: float) -> void:
	_external_move_input = move_input.limit_length(1.0)
	if jump_pressed:
		_external_jump_requested = true
	_external_look_yaw = target_yaw


func get_sync_state() -> Dictionary:
	return {
		"peer_id": peer_id,
		"position": global_position,
		"velocity": velocity,
		"yaw": visual_root.rotation.y if visual_root != null else rotation.y,
		"on_floor": is_on_floor(),
	}


func apply_sync_state(state: Dictionary) -> void:
	if state.has("position"):
		global_position = global_position.lerp(state["position"], 0.35)
	if state.has("velocity"):
		velocity = state["velocity"]
	if state.has("yaw") and visual_root != null:
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, float(state["yaw"]), 0.35)


func _process_movement(delta: float, move_input: Vector2, jump_pressed: bool, reference_yaw: float) -> void:
	var grounded := is_on_floor()
	if grounded and not _was_on_floor:
		landed.emit()
	_was_on_floor = grounded

	if grounded:
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		velocity.y -= _gravity * gravity_multiplier * delta

	if jump_pressed and _coyote_timer > 0.0:
		velocity.y = jump_velocity
		_coyote_timer = 0.0
		jumped.emit()

	var move_sens := float(ConfigManager.get_value("controls", "move_sensitivity", 1.0))
	var scaled_input := (move_input * move_sens).limit_length(1.0)

	var forward := Vector3(-sin(reference_yaw), 0.0, -cos(reference_yaw))
	var right := Vector3(cos(reference_yaw), 0.0, -sin(reference_yaw))
	var wish_dir := (right * scaled_input.x - forward * scaled_input.y)
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var target_horiz := wish_dir * move_speed * scaled_input.length()
	var current_horiz := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if wish_dir.length_squared() > 0.001 else deceleration
	if not grounded:
		rate *= air_control

	current_horiz = current_horiz.move_toward(target_horiz, rate * delta)
	velocity.x = current_horiz.x
	velocity.z = current_horiz.z

	move_and_slide()

	if visual_root != null and wish_dir.length_squared() > 0.01:
		var target_angle := atan2(-wish_dir.x, -wish_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_angle, rotation_speed * delta)

	state_updated.emit(get_sync_state())
