class_name PlayerController
extends CharacterBody3D
## Third-person 3D character controller with rigged visual, weapons, health, and ENet sync.

const FOOTSTEP_SFX := preload("res://assets/audio/sfx_footstep.wav")
const MEDKIT_SFX := preload("res://assets/audio/sfx_medkit.wav")
const DAMAGE_SFX := preload("res://assets/audio/sfx_damage.wav")
const VfxPoolScript := preload("res://scripts/vfx/vfx_pool.gd")

signal jumped
signal landed
signal state_updated(state: Dictionary)
signal posture_changed(new_posture: int)
signal crosshair_target_changed(is_enemy: bool, target_node: Node3D)
signal medkit_count_changed(count: int)
signal healing_started(duration: float)
signal healing_progress(remaining: float, duration: float)
signal healing_completed(healed_amount: float)
signal healing_cancelled

enum Posture {
	STANDING = 0,
	CROUCHING = 1,
	PRONE = 2,
}

const POSTURE_HEIGHT := {0: 1.8, 1: 1.15, 2: 0.84}
const POSTURE_RADIUS := {0: 0.4, 1: 0.4, 2: 0.42}
const POSTURE_SPEED_SCALE := {0: 1.0, 1: 0.58, 2: 0.32}
const POSTURE_CAM_HEIGHT := {0: 1.5, 1: 1.0, 2: 0.55}
const SPRINT_SPEED_MULTIPLIER := 1.32

@export_group("Movement")
@export var move_speed: float = 7.5
@export var acceleration: float = 14.0
@export var deceleration: float = 16.0
@export var air_control: float = 0.72
@export var jump_velocity: float = 7.2
@export var gravity_multiplier: float = 1.6
@export var rotation_speed: float = 12.0
@export var coyote_time: float = 0.12

@export_group("Multiplayer")
@export var peer_id: int = 1
@export var is_bot: bool = false
@export var team_id: int = 0 # 0 = FFA/None, 1 = BLUE, 2 = RED

@onready var camera_rig: ThirdPersonCamera = get_node_or_null("CameraRig") as ThirdPersonCamera
@onready var visual_root: CharacterVisual = get_node_or_null("VisualRoot") as CharacterVisual
@onready var health_component: HealthComponent = get_node_or_null("HealthComponent") as HealthComponent
@onready var weapon_controller: WeaponController = get_node_or_null("WeaponController") as WeaponController
@onready var collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _coyote_timer: float = 0.0
var _was_on_floor: bool = false
var _external_move_input: Vector2 = Vector2.ZERO
var _external_jump_requested: bool = false
var _external_look_yaw: float = 0.0
var _respawn_timer: float = 0.0

var _net_sync_timer: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_vel: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_on_floor: bool = true
var _net_is_aiming: bool = false
var _net_is_sprinting: bool = false
var _net_posture: int = Posture.STANDING
var current_posture: int = Posture.STANDING
var is_sprinting: bool = false
var _client_fire_cooldown: float = 0.0
var _server_next_fire_msec: int = 0
var _crosshair_enemy: Node3D = null
var _assist_target: Node3D = null
var _last_crosshair_on_enemy: bool = false
var medkit_count: int = 2
var customization: Dictionary = {}
var is_healing: bool = false
var _heal_timer: float = 0.0
var _heal_duration: float = 3.5
var _heal_amount: float = 75.0
var _step_timer: float = 0.0
var _step_dust_timer: float = 0.0
var _team_marker: MeshInstance3D = null
var _prone_collider: CollisionShape3D = null
var _name_tag: Label3D = null
var player_display_name: String = ""
var _last_attacker_peer_id: int = 0


func _ready() -> void:
	_net_target_pos = global_position
	if collision_shape != null and collision_shape.shape != null:
		collision_shape.shape = collision_shape.shape.duplicate()
	_ensure_prone_collider()
	if health_component != null:
		health_component.owner_peer_id = peer_id
		health_component.died.connect(_on_died)
		health_component.damaged.connect(_on_damaged)
		health_component.health_changed.connect(_on_server_health_changed)
	medkit_count = clampi(int(ConfigManager.get_value("gameplay", "medkit_starting_count", 2)), 0, int(ConfigManager.get_value("gameplay", "medkit_max_count", 4)))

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

	set_team(team_id)
	PlayerManager.register_player(peer_id, self)
	_refresh_all_player_name_tags()


func _exit_tree() -> void:
	set_physics_process(false)
	if camera_rig != null:
		camera_rig.set_camera_active(false)
	PlayerManager.unregister_player(peer_id, self)


func _physics_process(delta: float) -> void:
	if _client_fire_cooldown > 0.0:
		_client_fire_cooldown = maxf(0.0, _client_fire_cooldown - delta)

	if health_component != null and health_component.is_dead:
		if _is_authoritative():
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_respawn()
		return

	if is_healing:
		_heal_timer = maxf(0.0, _heal_timer - delta)
		healing_progress.emit(_heal_timer, _heal_duration)
		if _heal_timer <= 0.0:
			_complete_medkit()

	if is_bot:
		if _is_authoritative():
			_process_movement(delta, _external_move_input, _external_jump_requested, _external_look_yaw, false)
			_external_jump_requested = false
		return

	if not is_local_controlled():
		_process_remote_interpolation(delta)
		return

	var move_input := InputManager.get_move_vector()
	var jump_pressed := InputManager.consume_jump_pressed()
	var crouch_pressed := InputManager.consume_crouch_pressed()
	var prone_pressed := InputManager.consume_prone_pressed()
	var stand_pressed := InputManager.consume_stand_pressed()
	var yaw := camera_rig.get_yaw() if camera_rig != null else rotation.y
	var is_aiming := InputManager.is_aim_held()
	var is_firing := InputManager.is_fire_held()

	if stand_pressed:
		request_posture(Posture.STANDING)
	elif crouch_pressed:
		if current_posture == Posture.STANDING:
			request_posture(Posture.CROUCHING)
		elif current_posture == Posture.CROUCHING:
			request_posture(Posture.STANDING)
		else:
			request_posture(Posture.CROUCHING)
	elif prone_pressed:
		if current_posture == Posture.PRONE:
			if not request_posture(Posture.STANDING):
				request_posture(Posture.CROUCHING)
		else:
			request_posture(Posture.PRONE)

	if jump_pressed and current_posture != Posture.STANDING:
		jump_pressed = false
		request_posture(Posture.STANDING)

	var sprint_requested := InputManager.is_sprint_held()
	var sprint_mode := str(ConfigManager.get_value("controls", "sprint_mode", "toggle")).to_lower()
	var auto_run := sprint_requested and sprint_mode == "toggle"
	if auto_run and current_posture == Posture.STANDING and not is_healing and move_input.length() <= 0.15:
		move_input = Vector2(0.0, -1.0)
	var can_sprint_now := current_posture == Posture.STANDING and not is_aiming and not is_firing and not is_healing and (move_input.length() > 0.15 or auto_run)
	is_sprinting = sprint_requested and can_sprint_now

	_process_movement(delta, move_input, jump_pressed, yaw, is_aiming or is_firing, is_sprinting)

	if visual_root != null:
		if (is_aiming or is_firing) and camera_rig != null:
			visual_root.set_aim_pitch(camera_rig._pitch)
		else:
			visual_root.set_aim_pitch(0.0)

	var switch_pressed := InputManager.consume_weapon_switch_pressed()
	var reload_pressed := InputManager.consume_reload_pressed()
	var medkit_pressed := InputManager.consume_medkit_pressed()

	if medkit_pressed:
		start_medkit()
	if is_healing and (is_firing or jump_pressed or switch_pressed or reload_pressed):
		cancel_medkit()

	if switch_pressed and weapon_controller != null:
		weapon_controller.cycle_weapon()
		if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
			server_sync_weapon.rpc_id(1, weapon_controller.get_current_slot())
	if reload_pressed and weapon_controller != null:
		weapon_controller.start_reload()
		if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
			server_request_reload.rpc_id(1)
	if is_firing:
		fire_from_camera()

	_update_crosshair_targeting(delta, is_aiming or is_firing)

	if multiplayer.has_multiplayer_peer():
		_net_sync_timer += delta
		if _net_sync_timer >= (1.0 / float(NetworkProtocol.SNAPSHOT_RATE_HZ)):
			_net_sync_timer = 0.0
			var vis_yaw := visual_root.rotation.y if visual_root != null else 0.0
			rpc_sync_state.rpc(global_position, velocity, vis_yaw, is_on_floor(), is_aiming, current_posture, is_sprinting)


func can_fit_posture(target: int) -> bool:
	var h := float(POSTURE_HEIGHT.get(target, 1.8))
	var r := float(POSTURE_RADIUS.get(target, 0.4))
	if target >= current_posture:
		return true
	var world := get_world_3d()
	if world == null or world.direct_space_state == null:
		return true
	var shape := CapsuleShape3D.new()
	shape.radius = maxf(0.2, r - 0.04)
	shape.height = maxf(0.5, h - 0.08)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.collision_mask = 1
	params.exclude = [get_rid()]
	params.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, h * 0.5 + 0.04, 0.0))
	return world.direct_space_state.intersect_shape(params, 1).is_empty()


func request_posture(target: int, force: bool = false) -> bool:
	var clamped := clampi(target, Posture.STANDING, Posture.PRONE)
	if clamped == current_posture:
		return true
	if not force and not can_fit_posture(clamped):
		return false
	current_posture = clamped
	var yaw := visual_root.rotation.y if visual_root != null else rotation.y
	_apply_posture_colliders(clamped, yaw)
	if camera_rig != null:
		camera_rig.set_target_height(float(POSTURE_CAM_HEIGHT[clamped]))
	if visual_root != null:
		visual_root.set_posture(clamped)
	posture_changed.emit(current_posture)
	return true


func _apply_posture_colliders(posture_val: int, yaw: float) -> void:
	var h := float(POSTURE_HEIGHT.get(posture_val, 1.8))
	var r := float(POSTURE_RADIUS.get(posture_val, 0.4))
	if collision_shape != null:
		if collision_shape.shape is CapsuleShape3D:
			var cap := collision_shape.shape as CapsuleShape3D
			cap.height = h
			cap.radius = r
		collision_shape.position.y = h * 0.5
	if _prone_collider != null:
		_prone_collider.disabled = (posture_val != Posture.PRONE)
		if posture_val == Posture.PRONE:
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			_prone_collider.position = fwd * 0.72 + Vector3(0.0, 0.26, 0.0)
			_prone_collider.rotation = Vector3(PI * 0.5, yaw, 0.0)


func _ensure_prone_collider() -> void:
	if _prone_collider != null:
		return
	_prone_collider = CollisionShape3D.new()
	_prone_collider.name = "ProneBodyCollider"
	var pcap := CapsuleShape3D.new()
	pcap.radius = 0.26
	pcap.height = 1.42
	_prone_collider.shape = pcap
	_prone_collider.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.28, 0.0))
	_prone_collider.disabled = (current_posture != Posture.PRONE)
	add_child(_prone_collider)


func is_local_controlled() -> bool:
	if is_bot or GameStateManager.is_dedicated_server:
		return false
	if multiplayer.has_multiplayer_peer():
		return peer_id == multiplayer.get_unique_id()
	return true


func _is_authoritative() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func apply_spawn_orientation(yaw: float) -> void:
	rotation = Vector3.ZERO
	_net_target_pos = global_position
	_net_target_yaw = yaw
	if visual_root != null:
		visual_root.rotation.y = yaw
	if camera_rig != null and is_local_controlled():
		camera_rig.set_yaw_and_snap(yaw)


func set_ai_input(move_input: Vector2, jump_pressed: bool, target_yaw: float) -> void:
	_external_move_input = move_input.limit_length(1.0)
	if jump_pressed:
		_external_jump_requested = true
	_external_look_yaw = target_yaw


func is_crosshair_on_enemy() -> bool:
	return _crosshair_enemy != null and is_instance_valid(_crosshair_enemy)


func get_crosshair_target() -> Node3D:
	return _crosshair_enemy if is_crosshair_on_enemy() else null


func set_team(tid: int) -> void:
	team_id = tid
	if GameStateManager.is_dedicated_server or is_local_controlled():
		if _team_marker != null:
			_team_marker.visible = false
	elif tid <= 0:
		if _team_marker != null:
			_team_marker.visible = false
	else:
		if _team_marker == null:
			_team_marker = MeshInstance3D.new()
			_team_marker.name = "TeamMarker"
			var sm := SphereMesh.new()
			sm.radius = 0.14
			sm.height = 0.28
			sm.radial_segments = 8
			sm.rings = 4
			_team_marker.mesh = sm
			_team_marker.position = Vector3(0.0, 2.15, 0.0)
			_team_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_team_marker)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.22, 0.62, 1.0, 1.0) if tid == 1 else Color(1.0, 0.26, 0.22, 1.0)
		_team_marker.material_override = mat
		_team_marker.visible = true
	_refresh_all_player_name_tags()


func set_display_name(pname: String) -> void:
	player_display_name = PlayerManager.sanitize_display_name(pname)
	if _name_tag != null:
		_name_tag.text = player_display_name
	refresh_name_tag_visibility()


func refresh_name_tag_visibility() -> void:
	if GameStateManager.is_dedicated_server:
		if _name_tag != null:
			_name_tag.visible = false
		return
	var is_tdm := _is_tdm_mode()
	var local_player := PlayerManager.get_local_player() as PlayerController
	var local_team := local_player.team_id if local_player != null else 0
	var show_tag := (
		is_tdm
		and not is_local_controlled()
		and team_id > 0
		and local_player != null
		and local_player != self
		and local_team == team_id
		and not player_display_name.is_empty()
		and (health_component == null or not health_component.is_dead)
	)
	if not show_tag:
		if _name_tag != null:
			_name_tag.visible = false
		return
	if _name_tag == null:
		_name_tag = Label3D.new()
		_name_tag.name = "NameTag"
		_name_tag.position = Vector3(0.0, 2.38, 0.0)
		_name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_name_tag.no_depth_test = false
		_name_tag.fixed_size = false
		_name_tag.pixel_size = 0.0065
		_name_tag.font_size = 36
		_name_tag.outline_size = 10
		_name_tag.modulate = Color(0.62, 0.88, 1.0, 0.96)
		_name_tag.outline_modulate = Color(0.04, 0.07, 0.12, 0.95)
		add_child(_name_tag)
	_name_tag.text = player_display_name
	_name_tag.visible = true


func _is_tdm_mode() -> bool:
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		var mm := tree.current_scene.get_node_or_null("MatchManager")
		if mm != null and mm.get("game_mode") != null:
			return int(mm.get("game_mode")) == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	if NetworkManager.is_online_match():
		return int(NetworkManager.room_info.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	return int(GameStateManager.match_settings.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH


func _refresh_all_player_name_tags() -> void:
	for p: Node in PlayerManager.get_all_players():
		if p is PlayerController and is_instance_valid(p):
			(p as PlayerController).refresh_name_tag_visibility()


func _is_valid_enemy_actor(node: Variant) -> bool:
	if not (node is Node3D) or node == self:
		return false
	if team_id > 0 and (node as Node).get("team_id") != null and int((node as Node).get("team_id")) == team_id:
		return false
	var hp := (node as Node).get_node_or_null("HealthComponent") as HealthComponent
	return hp != null and not hp.is_dead


func _get_actor_aim_point(actor: Node3D) -> Vector3:
	if actor is PlayerController:
		var p := actor as PlayerController
		var h := float(POSTURE_HEIGHT.get(p.current_posture, 1.8))
		return p.global_position + Vector3(0.0, h * 0.68, 0.0)
	return actor.global_position + Vector3(0.0, 1.2, 0.0)


func _has_line_of_sight(from_pos: Vector3, to_pos: Vector3, target: Node3D) -> bool:
	var world := get_world_3d()
	if world == null or world.direct_space_state == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos, CombatResolver.WORLD_AND_ACTORS_MASK)
	query.exclude = [get_rid()]
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	return hit.get("collider", null) == target


func _update_crosshair_targeting(delta: float, is_aim_or_fire: bool) -> void:
	if camera_rig == null or camera_rig.camera == null or not is_local_controlled():
		return
	var max_range := float(ConfigManager.get_value("controls", "aim_target_range", 90.0))
	var shot_ray := compute_aim_shot_ray(max_range)
	var hit_col: Variant = shot_ray.get("collider", null)
	var detected: Node3D = (hit_col as Node3D) if _is_valid_enemy_actor(hit_col) else null
	_crosshair_enemy = detected

	var now_on_enemy := detected != null
	if now_on_enemy != _last_crosshair_on_enemy:
		_last_crosshair_on_enemy = now_on_enemy
		crosshair_target_changed.emit(now_on_enemy, detected)

	var strength := float(ConfigManager.get_value("controls", "aim_assist_strength", 0.55))
	if strength <= 0.001 or not (is_aim_or_fire or now_on_enemy):
		if not is_aim_or_fire and not now_on_enemy:
			_assist_target = null
		return

	var cam := camera_rig.camera
	var cam_origin := cam.global_position
	var cam_dir := -cam.global_transform.basis.z.normalized()
	var angle_limit_rad := deg_to_rad(clampf(float(ConfigManager.get_value("controls", "aim_assist_angle_deg", 6.0)), 1.0, 25.0))
	var sticky := bool(ConfigManager.get_value("controls", "aim_target_sticky", true))
	var ray_start: Vector3 = shot_ray.get("ray_start", cam_origin)

	if detected != null:
		_assist_target = detected
	else:
		# Keep sticky target if still valid, visible, and within hysteresis cone.
		var keep_sticky := false
		if sticky and _assist_target != null and is_instance_valid(_assist_target) and _is_valid_enemy_actor(_assist_target):
			var sp := _get_actor_aim_point(_assist_target)
			var to_sp := sp - cam_origin
			var dist_sp := to_sp.length()
			if dist_sp <= max_range and dist_sp > 0.5:
				var ang := cam_dir.angle_to(to_sp / dist_sp)
				if ang <= angle_limit_rad * 1.35 and _has_line_of_sight(ray_start, sp, _assist_target):
					keep_sticky = true
		if not keep_sticky:
			_assist_target = null
			var best_ang := angle_limit_rad
			for cand in PlayerManager.get_all_players():
				if not _is_valid_enemy_actor(cand):
					continue
				var cnode := cand as Node3D
				var cp := _get_actor_aim_point(cnode)
				var to_cp := cp - cam_origin
				var dist_cp := to_cp.length()
				if dist_cp > max_range or dist_cp < 0.5:
					continue
				var ang := cam_dir.angle_to(to_cp / dist_cp)
				if ang <= best_ang and _has_line_of_sight(ray_start, cp, cnode):
					best_ang = ang
					_assist_target = cnode

	if _assist_target != null and is_instance_valid(_assist_target):
		var target_pt := _get_actor_aim_point(_assist_target)
		var to_target := (target_pt - cam_origin).normalized()
		var desired_yaw := atan2(-to_target.x, -to_target.z)
		var desired_pitch := asin(clampf(to_target.y, -0.85, 0.85))
		camera_rig.apply_aim_assist(desired_yaw, desired_pitch, strength, delta)


func compute_aim_shot_ray(max_range: float = 140.0) -> Dictionary:
	var muzzle := weapon_controller.get_muzzle_world_position() if weapon_controller != null else Vector3.ZERO
	var ray_origin := muzzle if muzzle != Vector3.ZERO else global_position + Vector3(0.0, 1.4, 0.0)
	var ray_dir := -visual_root.global_transform.basis.z if visual_root != null else Vector3.FORWARD
	var aim_point := ray_origin + ray_dir * max_range
	var ray_start := ray_origin
	var collider: Variant = null
	if camera_rig != null and camera_rig.camera != null:
		var cam := camera_rig.camera
		var cam_origin := cam.global_position
		var cam_dir := -cam.global_transform.basis.z.normalized()
		# Start camera ray at or ahead of the muzzle plane so obstacles behind the player never invert aim.
		var ahead_offset := maxf(0.0, (ray_origin - cam_origin).dot(cam_dir))
		ray_start = cam_origin + cam_dir * ahead_offset
		aim_point = ray_start + cam_dir * max_range
		var world := get_world_3d()
		var space := world.direct_space_state if world != null else null
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(ray_start, aim_point, CombatResolver.WORLD_AND_ACTORS_MASK)
			query.exclude = [get_rid()]
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				aim_point = hit["position"]
				collider = hit.get("collider", null)
		var to_aim := aim_point - ray_origin
		if (aim_point - ray_start).length() > 0.6 and to_aim.length_squared() > 0.01:
			ray_dir = to_aim.normalized()
		else:
			ray_dir = cam_dir
	return {"origin": ray_origin, "direction": ray_dir, "aim_point": aim_point, "ray_start": ray_start, "collider": collider}


func fire_from_camera() -> bool:
	if weapon_controller == null or (health_component != null and health_component.is_dead):
		return false
	var ray_origin := global_position + Vector3(0.0, 1.45, 0.0)
	var ray_dir := -visual_root.global_transform.basis.z if visual_root != null else Vector3.FORWARD
	if camera_rig != null and camera_rig.camera != null and is_local_controlled():
		var shot_ray := compute_aim_shot_ray()
		ray_origin = shot_ray["origin"]
		ray_dir = shot_ray["direction"]
		if visual_root != null:
			visual_root.rotation.y = atan2(-ray_dir.x, -ray_dir.z)
			visual_root.set_aim_pitch(asin(clampf(ray_dir.y, -0.75, 0.75)))

	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		if _client_fire_cooldown > 0.0 or weapon_controller.is_reloading() or weapon_controller.get_current_mag() <= 0:
			return false
		var w := weapon_controller.get_current_weapon()
		_client_fire_cooldown = 1.0 / maxf(0.1, w.fire_rate if w != null else 5.0)
		if camera_rig != null and w != null:
			camera_rig.apply_recoil(w.recoil_pitch_deg, w.recoil_yaw_deg, w.recoil_recovery_speed)
		server_request_fire.rpc_id(1, ray_origin, ray_dir, weapon_controller.get_current_slot())
		return true

	var fired := weapon_controller.try_fire(self, peer_id, ray_origin, ray_dir)
	if fired and camera_rig != null and is_local_controlled():
		var w := weapon_controller.get_current_weapon()
		if w != null:
			camera_rig.apply_recoil(w.recoil_pitch_deg, w.recoil_yaw_deg, w.recoil_recovery_speed)
	if fired and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_on_shot_fired.rpc(
			weapon_controller.get_current_slot(),
			weapon_controller.get_last_hit_actor(),
			weapon_controller.get_last_killed_actor(),
			weapon_controller.get_current_mag(),
			weapon_controller.get_current_reserve()
		)
	return fired


func fire_at_target(target_pos: Vector3) -> bool:
	if weapon_controller == null or (health_component != null and health_component.is_dead):
		return false
	var origin := global_position + Vector3(0.0, 1.4, 0.0)
	var dir := (target_pos - origin).normalized()
	if visual_root != null:
		visual_root.rotation.y = atan2(-dir.x, -dir.z)
	return weapon_controller.try_fire(self, peer_id, origin, dir)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func rpc_sync_state(pos: Vector3, vel: Vector3, vis_yaw: float, on_floor: bool, is_aiming: bool, posture: int = 0, sprinting: bool = false) -> void:
	if not NetworkProtocol.is_valid_position(pos, 140.0) or not vel.is_finite() or not is_finite(vis_yaw):
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id > 0 and multiplayer.is_server() and sender_id != peer_id:
		return
	var valid_posture := clampi(posture, Posture.STANDING, Posture.PRONE)
	_net_target_pos = pos
	_net_target_vel = vel
	_net_target_yaw = vis_yaw
	_net_on_floor = on_floor
	_net_is_aiming = is_aiming
	_net_is_sprinting = sprinting
	_net_posture = valid_posture
	current_posture = valid_posture
	_apply_posture_colliders(valid_posture, vis_yaw)
	if multiplayer.is_server():
		# Relay authoritative state to other peers.
		for other_id: int in multiplayer.get_peers():
			if other_id != sender_id:
				rpc_sync_state.rpc_id(other_id, pos, vel, vis_yaw, on_floor, is_aiming, valid_posture, sprinting)


@rpc("any_peer", "call_remote", "reliable")
func server_request_fire(ray_origin: Vector3, ray_dir: Vector3, slot: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id != peer_id:
		return
	if health_component != null and health_component.is_dead:
		return
	if not ray_origin.is_finite() or not ray_dir.is_finite() or ray_dir.length_squared() < 0.01:
		return
	if ray_origin.distance_to(global_position + Vector3(0.0, 1.4, 0.0)) > 3.5:
		return
	if weapon_controller == null:
		return
	if slot < 0 or slot >= weapon_controller.weapon_loadout.size():
		return
	var now_msec := Time.get_ticks_msec()
	if now_msec < _server_next_fire_msec:
		return
	if weapon_controller.get_current_slot() != slot:
		weapon_controller.switch_weapon(slot)
	var w := weapon_controller.get_current_weapon()
	var min_interval_msec := int(850.0 / maxf(0.1, w.fire_rate if w != null else 5.0))
	# _server_next_fire_msec already enforces rate limit with LAN jitter tolerance;
	# clear local _fire_cooldown so minor packet arrival jitter never drops valid client shots.
	weapon_controller._fire_cooldown = 0.0
	var was_reloading := weapon_controller.is_reloading()
	var fired := weapon_controller.try_fire(self, peer_id, ray_origin, ray_dir.normalized())
	if fired:
		_server_next_fire_msec = now_msec + min_interval_msec
		client_on_shot_fired.rpc(
			slot,
			weapon_controller.get_last_hit_actor(),
			weapon_controller.get_last_killed_actor(),
			weapon_controller.get_current_mag(),
			weapon_controller.get_current_reserve()
		)
	elif not was_reloading and weapon_controller.is_reloading():
		client_sync_reload.rpc()


@rpc("authority", "call_remote", "reliable")
func client_on_shot_fired(slot: int, hit_actor: bool, killed_actor: bool = false, sync_mag: int = -1, sync_reserve: int = -1) -> void:
	if weapon_controller != null:
		if weapon_controller.get_current_slot() != slot:
			weapon_controller.switch_weapon(slot)
		weapon_controller.play_remote_shot_fx(hit_actor, killed_actor, sync_mag, sync_reserve)
	if not is_local_controlled():
		PlayerManager.gunfire_detected.emit(peer_id, global_position, team_id)


@rpc("any_peer", "call_remote", "reliable")
func server_sync_weapon(slot: int) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != peer_id:
		return
	if weapon_controller != null:
		weapon_controller.switch_weapon(slot)
	client_sync_weapon.rpc(slot)


@rpc("authority", "call_remote", "reliable")
func client_sync_weapon(slot: int) -> void:
	if not is_local_controlled() and weapon_controller != null:
		weapon_controller.switch_weapon(slot)


@rpc("any_peer", "call_remote", "reliable")
func server_request_reload() -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != peer_id:
		return
	if weapon_controller != null:
		weapon_controller.start_reload()
	client_sync_reload.rpc()


@rpc("authority", "call_remote", "reliable")
func client_sync_reload() -> void:
	if not is_local_controlled() and weapon_controller != null:
		weapon_controller.start_reload()


@rpc("authority", "call_remote", "reliable")
func client_sync_health(new_health: float, dead_state: bool, attacker_id: int) -> void:
	if health_component == null:
		return
	var prev_hp := health_component.current_health
	var clamped_hp := clampf(new_health, 0.0, health_component.max_health)
	health_component.current_health = clamped_hp
	health_component.health_changed.emit(clamped_hp, health_component.max_health)
	if clamped_hp < prev_hp and not dead_state and not multiplayer.is_server():
		health_component.damaged.emit(prev_hp - clamped_hp, attacker_id)
	if dead_state and not health_component.is_dead:
		health_component.is_dead = true
		health_component.died.emit(peer_id, attacker_id)


@rpc("authority", "call_local", "reliable")
func client_sync_respawn(pos: Vector3, yaw: float) -> void:
	velocity = Vector3.ZERO
	global_position = pos
	apply_spawn_orientation(yaw)
	if health_component != null:
		health_component.reset_health()
	if weapon_controller != null:
		weapon_controller.reset_ammo()
	if visual_root != null:
		visual_root.reset_alive()
	is_healing = false
	_heal_timer = 0.0
	medkit_count = clampi(int(ConfigManager.get_value("gameplay", "medkit_starting_count", 2)), 0, int(ConfigManager.get_value("gameplay", "medkit_max_count", 4)))
	medkit_count_changed.emit(medkit_count)
	request_posture(Posture.STANDING, true)
	refresh_name_tag_visibility()


func get_sync_state() -> Dictionary:
	return {
		"peer_id": peer_id,
		"position": global_position,
		"velocity": velocity,
		"yaw": visual_root.rotation.y if visual_root != null else rotation.y,
		"on_floor": is_on_floor(),
		"health": health_component.current_health if health_component != null else 200.0,
		"posture": current_posture,
	}


func apply_sync_state(state: Dictionary) -> void:
	if state.has("position"):
		global_position = global_position.lerp(state["position"], 0.35)
	if state.has("velocity"):
		velocity = state["velocity"]
	if state.has("yaw") and visual_root != null:
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, float(state["yaw"]), 0.35)


func _process_remote_interpolation(delta: float) -> void:
	global_position = global_position.lerp(_net_target_pos, clampf(16.0 * delta, 0.0, 1.0))
	velocity = _net_target_vel
	if visual_root != null:
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, _net_target_yaw, clampf(16.0 * delta, 0.0, 1.0))
		var horiz_speed := Vector2(_net_target_vel.x, _net_target_vel.z).length()
		var vis_fwd := -visual_root.global_transform.basis.z
		var net_dir_sign := 1.0
		if horiz_speed > 0.15:
			net_dir_sign = 1.0 if Vector2(_net_target_vel.x, _net_target_vel.z).normalized().dot(Vector2(vis_fwd.x, vis_fwd.z).normalized()) >= -0.2 else -1.0
		current_posture = _net_posture
		_apply_posture_colliders(_net_posture, visual_root.rotation.y)
		visual_root.set_posture(_net_posture)
		visual_root.set_sprint_state(_net_is_sprinting)
		visual_root.update_locomotion(delta, horiz_speed, move_speed, _net_on_floor, _net_target_vel.y, _net_is_aiming, net_dir_sign)


func _process_movement(delta: float, move_input: Vector2, jump_pressed: bool, reference_yaw: float, is_aiming: bool, sprinting: bool = false) -> void:
	var grounded := is_on_floor()
	if grounded and not _was_on_floor:
		landed.emit()
		if not GameStateManager.is_dedicated_server and is_inside_tree() and get_tree().current_scene != null and velocity.y < -3.5:
			var pool := VfxPoolScript.get_or_create(get_tree().current_scene)
			if pool != null:
				pool.spawn_footstep_dust(global_position, false, true)
		if is_local_controlled():
			if camera_rig != null:
				camera_rig.trigger_landing_dip(-velocity.y)
			AudioManager.play_sfx_3d(FOOTSTEP_SFX, global_position, -6.0, 0.82)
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
		if not GameStateManager.is_dedicated_server and is_inside_tree() and get_tree().current_scene != null:
			var pool := VfxPoolScript.get_or_create(get_tree().current_scene)
			if pool != null:
				pool.spawn_footstep_dust(global_position, true, false)

	if grounded and sprinting and Vector2(velocity.x, velocity.z).length() > 4.2 and not GameStateManager.is_dedicated_server and is_inside_tree() and get_tree().current_scene != null:
		_step_dust_timer -= delta
		if _step_dust_timer <= 0.0:
			_step_dust_timer = 0.28
			var pool := VfxPoolScript.get_or_create(get_tree().current_scene)
			if pool != null:
				pool.spawn_footstep_dust(global_position, true, false)
	else:
		_step_dust_timer = 0.0
	var move_sens := float(ConfigManager.get_value("controls", "move_sensitivity", 1.0))
	var scaled_input := (move_input * move_sens).limit_length(1.0)

	var forward := Vector3(-sin(reference_yaw), 0.0, -cos(reference_yaw))
	var right := Vector3(cos(reference_yaw), 0.0, -sin(reference_yaw))
	var wish_dir := (right * scaled_input.x - forward * scaled_input.y)
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var posture_scale := float(POSTURE_SPEED_SCALE.get(current_posture, 1.0)) if not is_bot else 1.0
	var sprint_scale := SPRINT_SPEED_MULTIPLIER if (sprinting and not is_bot) else 1.0
	var target_horiz := wish_dir * move_speed * posture_scale * sprint_scale * scaled_input.length()
	var current_horiz := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if wish_dir.length_squared() > 0.001 else deceleration
	if not grounded:
		rate *= air_control

	current_horiz = current_horiz.move_toward(target_horiz, rate * delta)
	velocity.x = current_horiz.x
	velocity.z = current_horiz.z

	move_and_slide()

	if visual_root != null:
		if is_aiming:
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, reference_yaw, clampf(rotation_speed * 1.5 * delta, 0.0, 1.0))
		elif wish_dir.length_squared() > 0.01:
			var target_angle := atan2(-wish_dir.x, -wish_dir.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_angle, rotation_speed * delta)
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		var vis_fwd := -visual_root.global_transform.basis.z
		var crawl_sign := 1.0
		if horiz_speed > 0.15:
			crawl_sign = 1.0 if Vector2(velocity.x, velocity.z).normalized().dot(Vector2(vis_fwd.x, vis_fwd.z).normalized()) >= -0.2 else -1.0
		visual_root.update_locomotion(delta, horiz_speed, move_speed, grounded, velocity.y, is_aiming, crawl_sign)
		visual_root.set_sprint_state(is_sprinting)
		if camera_rig != null and is_local_controlled():
			camera_rig.set_sprinting(is_sprinting)
		visual_root.set_reload_state(weapon_controller != null and weapon_controller.is_reloading())
		if current_posture == Posture.PRONE:
			_apply_posture_colliders(Posture.PRONE, visual_root.rotation.y)
		if grounded and horiz_speed > 2.2 and is_local_controlled():
			_step_timer -= delta
			if _step_timer <= 0.0:
				_step_timer = clampf(1.8 / maxf(2.0, horiz_speed), 0.24, 0.45)
				AudioManager.play_sfx_3d(FOOTSTEP_SFX, global_position, -10.0, randf_range(0.9, 1.12))

	state_updated.emit(get_sync_state())


func get_respawn_remaining() -> float:
	return maxf(0.0, _respawn_timer)


func _on_server_health_changed(current: float, _maximum: float) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_health.rpc(current, health_component.is_dead, _last_attacker_peer_id)


func _on_shot_fired(_hit_actor: bool) -> void:
	if visual_root != null:
		var w := weapon_controller.get_current_weapon() if weapon_controller != null else null
		visual_root.play_shoot(w.kickback_distance if w != null else 0.045)
	if not is_local_controlled():
		PlayerManager.gunfire_detected.emit(peer_id, global_position, team_id)


func _on_reload_started(_duration: float) -> void:
	if visual_root != null:
		visual_root.play_reload()


func _on_damaged(_amount: float, attacker_id: int) -> void:
	_last_attacker_peer_id = attacker_id
	if is_healing:
		cancel_medkit()
	if is_local_controlled():
		AudioManager.play_sfx_2d(DAMAGE_SFX, -3.0, randf_range(0.94, 1.06))


func _on_died(_victim_id: int, attacker_id: int) -> void:
	if is_healing:
		cancel_medkit()
	if _is_authoritative():
		var lm := _find_loot_manager()
		if lm != null:
			lm.spawn_death_loot(self)
	if not GameStateManager.is_dedicated_server and is_inside_tree():
		_spawn_elimination_fx()
	velocity = Vector3.ZERO
	_respawn_timer = health_component.respawn_delay if health_component != null else 3.0
	if is_local_controlled():
		InputManager.reset_inputs()
	if visual_root != null:
		visual_root.play_death()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_health.rpc(0.0, true, attacker_id)


func _respawn() -> void:
	var lm := _find_loot_manager()
	if lm != null:
		lm.clear_death_guard(peer_id)
	var arena := get_tree().current_scene
	var pos := global_position
	var yaw := 0.0
	if arena != null and arena.has_method("get_spawn_transform"):
		var avoid: Array[Vector3] = []
		for other in PlayerManager.get_all_players():
			if other != self and other is Node3D:
				avoid.append((other as Node3D).global_position)
		var spawn_xform: Transform3D = arena.call("get_spawn_transform", team_id, avoid)
		pos = spawn_xform.origin
		yaw = spawn_xform.basis.get_euler().y

	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_sync_respawn.rpc(pos, yaw)
	else:
		client_sync_respawn(pos, yaw)
	if _is_authoritative():
		MatchReplayManager.record_respawn_event(peer_id, pos)


func add_medkits(amount: int) -> int:
	if amount <= 0:
		return 0
	var max_mk := int(ConfigManager.get_value("gameplay", "medkit_max_count", 4))
	var prev := medkit_count
	medkit_count = clampi(medkit_count + amount, 0, max_mk)
	if medkit_count != prev:
		medkit_count_changed.emit(medkit_count)
	return medkit_count - prev


@rpc("authority", "call_remote", "reliable")
func client_sync_medkits(new_count: int) -> void:
	var max_mk := int(ConfigManager.get_value("gameplay", "medkit_max_count", 4))
	medkit_count = clampi(new_count, 0, max_mk)
	medkit_count_changed.emit(medkit_count)


func can_start_medkit() -> bool:
	if is_healing or medkit_count <= 0 or health_component == null or health_component.is_dead:
		return false
	return health_component.current_health < health_component.max_health


func start_medkit() -> bool:
	if not can_start_medkit():
		return false
	medkit_count -= 1
	medkit_count_changed.emit(medkit_count)
	_heal_duration = maxf(0.5, float(ConfigManager.get_value("gameplay", "medkit_duration", 3.5)))
	_heal_amount = maxf(1.0, float(ConfigManager.get_value("gameplay", "medkit_heal_amount", 75.0)))
	_heal_timer = _heal_duration
	is_healing = true
	if visual_root != null:
		visual_root.set_healing(true)
	if is_local_controlled():
		AudioManager.play_sfx_2d(MEDKIT_SFX, -4.0)
	healing_started.emit(_heal_duration)
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_request_medkit.rpc_id(1)
	return true


func cancel_medkit() -> void:
	if not is_healing:
		return
	is_healing = false
	_heal_timer = 0.0
	if visual_root != null:
		visual_root.set_healing(false)
	healing_cancelled.emit()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_cancel_medkit.rpc_id(1)


func _complete_medkit() -> void:
	is_healing = false
	_heal_timer = 0.0
	if visual_root != null:
		visual_root.set_healing(false)
	var healed := 0.0
	if _is_authoritative() and health_component != null and not health_component.is_dead:
		healed = health_component.heal(_heal_amount)
		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			client_sync_health.rpc(health_component.current_health, false, 0)
			client_sync_healing_state.rpc(false, 0.0, medkit_count)
	if is_local_controlled():
		AudioManager.play_sfx_2d(MEDKIT_SFX, -2.0, 1.25)
	healing_completed.emit(healed)


func _spawn_elimination_fx() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var pool := VfxPoolScript.get_or_create(tree.current_scene)
	if pool != null:
		pool.spawn_elimination_fx(global_position)


func _find_loot_manager() -> LootManager:
	if get_parent() != null:
		var p_lm := get_parent().get_node_or_null("LootManager") as LootManager
		if p_lm != null:
			return p_lm
	var cur := get_tree().current_scene if is_inside_tree() else null
	if cur != null:
		return cur.get_node_or_null("LootManager") as LootManager
	return null


func apply_customization(cfg: Dictionary) -> void:
	customization = PlayerManager.CosmeticRegistryScript.sanitize_loadout(cfg)
	if visual_root != null:
		visual_root.apply_customization(customization)
		if weapon_controller != null and visual_root.weapon_socket != null:
			weapon_controller.bind_socket(visual_root.weapon_socket)


@rpc("authority", "call_remote", "reliable")
func client_sync_customization(cfg: Dictionary) -> void:
	apply_customization(cfg)


@rpc("authority", "call_remote", "reliable")
func client_sync_weapon_inventory(items: Array, active_slot: int) -> void:
	if weapon_controller != null:
		weapon_controller.apply_synced_inventory(items, active_slot)


@rpc("any_peer", "call_remote", "reliable")
func server_request_medkit() -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != peer_id:
		return
	if not can_start_medkit():
		client_sync_healing_state.rpc_id(peer_id, false, 0.0, medkit_count)
		return
	medkit_count -= 1
	_heal_duration = maxf(0.5, float(ConfigManager.get_value("gameplay", "medkit_duration", 3.5)))
	_heal_amount = maxf(1.0, float(ConfigManager.get_value("gameplay", "medkit_heal_amount", 75.0)))
	_heal_timer = _heal_duration
	is_healing = true
	if visual_root != null:
		visual_root.set_healing(true)
	client_sync_healing_state.rpc(true, _heal_duration, medkit_count)


@rpc("any_peer", "call_remote", "reliable")
func server_cancel_medkit() -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != peer_id:
		return
	is_healing = false
	_heal_timer = 0.0
	if visual_root != null:
		visual_root.set_healing(false)
	client_sync_healing_state.rpc(false, 0.0, medkit_count)


@rpc("authority", "call_remote", "reliable")
func client_sync_healing_state(active: bool, duration: float, synced_count: int) -> void:
	medkit_count = clampi(synced_count, 0, int(ConfigManager.get_value("gameplay", "medkit_max_count", 4)))
	medkit_count_changed.emit(medkit_count)
	if active:
		_heal_duration = maxf(0.5, duration)
		_heal_timer = _heal_duration
		is_healing = true
		if visual_root != null:
			visual_root.set_healing(true)
		healing_started.emit(_heal_duration)
	else:
		is_healing = false
		_heal_timer = 0.0
		if visual_root != null:
			visual_root.set_healing(false)
		healing_cancelled.emit()
