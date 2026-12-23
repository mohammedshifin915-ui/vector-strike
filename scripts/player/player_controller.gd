class_name PlayerController
extends CharacterBody3D
## Third-person 3D character controller with rigged visual, weapons, and health.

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

@onready var camera_rig: ThirdPersonCamera = get_node_or_null("CameraRig") as ThirdPersonCamera
@onready var visual_root: CharacterVisual = get_node_or_null("VisualRoot") as CharacterVisual
@onready var health_component: HealthComponent = get_node_or_null("HealthComponent") as HealthComponent
@onready var weapon_controller: WeaponController = get_node_or_null("WeaponController") as WeaponController

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _coyote_timer: float = 0.0
var _was_on_floor: bool = false
var _external_move_input: Vector2 = Vector2.ZERO
var _external_jump_requested: bool = false
var _external_look_yaw: float = 0.0
var _respawn_timer: float = 0.0


func _ready() -> void:
	if health_component != null:
		health_component.owner_peer_id = peer_id
		health_component.died.connect(_on_died)

	if weapon_controller != null and visual_root != null:
		weapon_controller.bind_socket(visual_root.weapon_socket)
		weapon_controller.shot_fired.connect(_on_shot_fired)
		weapon_controller.reload_started.connect(_on_reload_started)

	if is_bot or not is_local_controlled():
		if camera_rig != null:
			camera_rig.set_camera_active(false)
	else:
		if camera_rig != null:
			camera_rig.set_camera_active(true)

	PlayerManager.register_player(peer_id, self)


func _exit_tree() -> void:
	set_physics_process(false)
	if camera_rig != null:
		camera_rig.set_camera_active(false)
	PlayerManager.unregister_player(peer_id, self)


func _physics_process(delta: float) -> void:
	if health_component != null and health_component.is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	if GameStateManager.is_dedicated_server or is_bot:
		_process_movement(delta, _external_move_input, _external_jump_requested, _external_look_yaw, false)
		_external_jump_requested = false
		return

	if not is_local_controlled():
		return

	var move_input := InputManager.get_move_vector()
	var jump_pressed := InputManager.consume_jump_pressed()
	var yaw := camera_rig.get_yaw() if camera_rig != null else rotation.y
	var is_aiming := InputManager.is_aim_held()

	_process_movement(delta, move_input, jump_pressed, yaw, is_aiming)

	if InputManager.consume_weapon_switch_pressed() and weapon_controller != null:
		weapon_controller.cycle_weapon()
	if InputManager.consume_reload_pressed() and weapon_controller != null:
		weapon_controller.start_reload()
	if InputManager.is_fire_held():
		fire_from_camera()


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


func apply_spawn_orientation(yaw: float) -> void:
	rotation = Vector3.ZERO
	if visual_root != null:
		visual_root.rotation.y = yaw
	if camera_rig != null and is_local_controlled():
		camera_rig.set_yaw_and_snap(yaw)


func fire_from_camera() -> bool:
	if weapon_controller == null or (health_component != null and health_component.is_dead):
		return false
	var ray_origin := global_position + Vector3(0.0, 1.45, 0.0)
	var ray_dir := -visual_root.global_transform.basis.z if visual_root != null else Vector3.FORWARD
	if camera_rig != null and camera_rig.camera != null and is_local_controlled():
		var cam := camera_rig.camera
		var cam_origin := cam.global_position
		var cam_dir := -cam.global_transform.basis.z
		var aim_point := cam_origin + cam_dir * 100.0
		var space := get_world_3d().direct_space_state
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(cam_origin, aim_point, CombatResolver.WORLD_AND_ACTORS_MASK)
			query.exclude = [get_rid()]
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				aim_point = hit["position"]
		var muzzle := weapon_controller.get_muzzle_world_position()
		ray_origin = muzzle if muzzle != Vector3.ZERO else global_position + Vector3(0.0, 1.4, 0.0)
		var to_aim := aim_point - ray_origin
		if to_aim.length_squared() > 0.01:
			ray_dir = to_aim.normalized()
			if visual_root != null:
				visual_root.rotation.y = atan2(-ray_dir.x, -ray_dir.z)
		else:
			ray_dir = cam_dir
	return weapon_controller.try_fire(self, peer_id, ray_origin, ray_dir)


func fire_at_target(target_pos: Vector3) -> bool:
	if weapon_controller == null or (health_component != null and health_component.is_dead):
		return false
	var origin := global_position + Vector3(0.0, 1.4, 0.0)
	var dir := (target_pos - origin).normalized()
	if visual_root != null:
		visual_root.rotation.y = atan2(-dir.x, -dir.z)
	return weapon_controller.try_fire(self, peer_id, origin, dir)


func get_sync_state() -> Dictionary:
	return {
		"peer_id": peer_id,
		"position": global_position,
		"velocity": velocity,
		"yaw": visual_root.rotation.y if visual_root != null else rotation.y,
		"on_floor": is_on_floor(),
		"health": health_component.current_health if health_component != null else 100.0,
	}


func apply_sync_state(state: Dictionary) -> void:
	if state.has("position"):
		global_position = global_position.lerp(state["position"], 0.35)
	if state.has("velocity"):
		velocity = state["velocity"]
	if state.has("yaw") and visual_root != null:
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, float(state["yaw"]), 0.35)


func _process_movement(delta: float, move_input: Vector2, jump_pressed: bool, reference_yaw: float, is_aiming: bool) -> void:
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

	if visual_root != null:
		if wish_dir.length_squared() > 0.01:
			var target_angle := atan2(-wish_dir.x, -wish_dir.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_angle, rotation_speed * delta)
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		visual_root.update_locomotion(delta, horiz_speed, move_speed, grounded, velocity.y, is_aiming)

	state_updated.emit(get_sync_state())


func _on_shot_fired(_hit_actor: bool) -> void:
	if visual_root != null:
		visual_root.play_shoot()


func _on_reload_started(_duration: float) -> void:
	if visual_root != null:
		visual_root.play_reload()


func get_respawn_remaining() -> float:
	return maxf(0.0, _respawn_timer)


func _on_died(_victim_id: int, _attacker_id: int) -> void:
	velocity = Vector3.ZERO
	_respawn_timer = health_component.respawn_delay if health_component != null else 3.0
	if is_local_controlled():
		InputManager.reset_inputs()
	if visual_root != null:
		visual_root.play_death()


func _respawn() -> void:
	velocity = Vector3.ZERO
	var arena := get_tree().current_scene
	if arena != null and arena.has_method("get_spawn_transform"):
		var avoid: Array[Vector3] = []
		for other in PlayerManager.get_all_players():
			if other != self and other is Node3D:
				avoid.append((other as Node3D).global_position)
		var spawn_xform: Transform3D = arena.call("get_spawn_transform", 0, avoid)
		global_position = spawn_xform.origin
		apply_spawn_orientation(spawn_xform.basis.get_euler().y)
	if health_component != null:
		health_component.reset_health()
	if weapon_controller != null:
		weapon_controller.reset_ammo()
	if visual_root != null:
		visual_root.reset_alive()
