class_name BotController
extends Node
## Active, mobile AI combat state machine using throttled NavigationAgent3D and WeaponController.

enum AIState {
	IDLE,
	PATROL,
	DETECT_PLAYER,
	CHASE,
	ATTACK,
	RELOAD,
	RETURN_TO_PATROL,
	SEARCH,
	REPOSITION,
	SEEK_COVER,
	RECOVER_STUCK,
}

@export var config: BotConfig
@export var waypoints: Array[Vector3] = []
@export var attack_range: float = 24.0
@export var preferred_min_distance: float = 7.5
@export var preferred_max_distance: float = 16.0

var current_state: AIState = AIState.PATROL
var _body: PlayerController
var _perception: BotPerception
var _nav_agent: NavigationAgent3D

var _decision_timer: float = 0.0
var _fire_timer: float = 0.0
var _reload_watchdog: float = 0.0
var _detect_timer: float = 0.0
var _nav_refresh_timer: float = 0.0
var _strafe_timer: float = 1.4
var _strafe_sign: float = 1.0
var _search_timer: float = 0.0
var _cover_timer: float = 0.0
var _stuck_check_timer: float = 0.85
var _recover_timer: float = 0.0

var _waypoint_index: int = 0
var _current_target: PlayerController = null
var _last_known_target_pos: Vector3 = Vector3.ZERO
var _last_nav_dest: Vector3 = Vector3(99999, 0, 99999)
var _last_progress_pos: Vector3 = Vector3.ZERO
var _last_move_intent: Vector2 = Vector2.ZERO
var _separation_dir: Vector3 = Vector3.ZERO
var _recover_strafe: float = 1.0


func _ready() -> void:
	_body = get_parent() as PlayerController
	if _body != null:
		_body.is_bot = true
		_last_progress_pos = _body.global_position
		if _body.weapon_controller != null:
			_body.weapon_controller.infinite_reserve = true
		if _body.health_component != null:
			_body.health_component.died.connect(_on_bot_died)
			_body.health_component.respawned.connect(_on_bot_respawned)

	_perception = BotPerception.new()
	_perception.name = "BotPerception"
	add_child(_perception)
	if config == null:
		config = BotConfig.create_preset(BotConfig.from_string(str(ConfigManager.get_value("gameplay", "bot_difficulty", "medium"))))
	apply_config(config)

	_nav_agent = get_parent().get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if waypoints.is_empty():
		waypoints = [
			Vector3(-46, 0, -28),
			Vector3(-22, 0, -44),
			Vector3(0, 0, 2),
			Vector3(16, 0, -36),
			Vector3(44, 0, -32),
			Vector3(48, 1.6, 28),
			Vector3(22, 0, 44),
			Vector3(-18, 0, 44),
			Vector3(-56, 0, 40),
			Vector3(-60, 0, 0),
		]
	if _body != null and not waypoints.is_empty():
		_waypoint_index = absi(_body.peer_id) % waypoints.size()
		_strafe_sign = 1.0 if (_body.peer_id % 2 == 0) else -1.0
		_decision_timer = float(_body.peer_id % 5) * 0.06


func _physics_process(delta: float) -> void:
	if _body == null:
		return
	if NetworkManager.is_online_match() and not multiplayer.is_server():
		return
	if _body.health_component != null and _body.health_component.is_dead:
		current_state = AIState.IDLE
		_last_move_intent = Vector2.ZERO
		return

	_nav_refresh_timer = maxf(0.0, _nav_refresh_timer - delta)
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(1.2, 2.2)
		_strafe_sign *= -1.0

	_update_stuck_detector(delta)

	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = config.reaction_interval if config != null else 0.28
		_update_bot_separation()
		_evaluate_state()

	match current_state:
		AIState.IDLE:
			_set_move_intent(Vector2.ZERO, false, _body.rotation.y)
		AIState.PATROL, AIState.RETURN_TO_PATROL:
			_drive_patrol_movement()
		AIState.DETECT_PLAYER:
			_detect_timer -= delta
			_drive_patrol_movement()
			if _detect_timer <= 0.0:
				current_state = AIState.ATTACK if _can_attack_target() else AIState.CHASE
		AIState.CHASE:
			_drive_chase_movement()
		AIState.SEARCH:
			_drive_search_movement(delta)
		AIState.ATTACK:
			_drive_attack_movement()
			_drive_combat(delta)
		AIState.REPOSITION, AIState.SEEK_COVER:
			_drive_cover_or_reposition(delta)
		AIState.RELOAD:
			_drive_reload(delta)
		AIState.RECOVER_STUCK:
			_drive_recover_stuck(delta)


func _set_move_intent(move_vec: Vector2, jump_req: bool, yaw: float) -> void:
	_last_move_intent = move_vec
	_body.set_ai_input(move_vec, jump_req, yaw)


func _update_stuck_detector(delta: float) -> void:
	if current_state in [AIState.IDLE, AIState.RECOVER_STUCK]:
		_last_progress_pos = _body.global_position
		_stuck_check_timer = 0.85
		return
	if _last_move_intent.length_squared() < 0.04:
		_last_progress_pos = _body.global_position
		_stuck_check_timer = 0.85
		return

	_stuck_check_timer -= delta
	if _stuck_check_timer <= 0.0:
		var flat_now := Vector2(_body.global_position.x, _body.global_position.z)
		var flat_prev := Vector2(_last_progress_pos.x, _last_progress_pos.z)
		var moved := flat_now.distance_to(flat_prev)
		_last_progress_pos = _body.global_position
		_stuck_check_timer = 0.85
		if moved < 0.35:
			_enter_recover_stuck()


func _enter_recover_stuck() -> void:
	current_state = AIState.RECOVER_STUCK
	_recover_timer = 0.65
	_recover_strafe = -_strafe_sign
	if not waypoints.is_empty():
		_waypoint_index = (_waypoint_index + 1 + (randi() % 3)) % waypoints.size()
	_last_nav_dest = Vector3(99999, 0, 99999)


func _drive_recover_stuck(delta: float) -> void:
	_recover_timer -= delta
	var jump_now := _recover_timer > 0.45
	_set_move_intent(Vector2(_recover_strafe * 0.85, 0.45), jump_now, _body.rotation.y + _recover_strafe * 0.04)
	if _recover_timer <= 0.0:
		_last_progress_pos = _body.global_position
		current_state = AIState.CHASE if _is_target_valid(_current_target) else AIState.PATROL


func _update_bot_separation() -> void:
	_separation_dir = Vector3.ZERO
	if _body == null:
		return
	for candidate in PlayerManager.get_all_players():
		if not is_instance_valid(candidate) or candidate == _body or not (candidate is Node3D):
			continue
		var diff := _body.global_position - (candidate as Node3D).global_position
		diff.y = 0.0
		var dist_sq := diff.length_squared()
		if dist_sq > 0.001 and dist_sq < 6.76: # 2.6m separation radius
			_separation_dir += diff.normalized() * (1.0 - sqrt(dist_sq) / 2.6)
	if _separation_dir.length_squared() > 1.0:
		_separation_dir = _separation_dir.normalized()


func _evaluate_state() -> void:
	if current_state == AIState.RECOVER_STUCK:
		return

	var wpn := _body.weapon_controller
	if wpn != null and (wpn.is_reloading() or wpn.get_current_mag() <= 0):
		if current_state != AIState.RELOAD:
			_enter_reload()
		return

	if not _is_target_valid(_current_target):
		_current_target = _perception.find_nearest_target(_body, _body.peer_id, _body.team_id)
		if _current_target != null:
			_last_known_target_pos = _current_target.global_position
			current_state = AIState.DETECT_PLAYER
			_detect_timer = 0.16
			return
		if current_state in [AIState.CHASE, AIState.ATTACK, AIState.DETECT_PLAYER]:
			current_state = AIState.SEARCH
			_search_timer = 3.2
		elif current_state == AIState.IDLE:
			current_state = AIState.PATROL
		return

	var hp_ratio := 1.0
	if _body.health_component != null and _body.health_component.max_health > 0.0:
		hp_ratio = _body.health_component.current_health / _body.health_component.max_health
	var retreat_ratio := config.retreat_health_ratio if config != null else 0.25
	if hp_ratio <= retreat_ratio and current_state != AIState.SEEK_COVER:
		current_state = AIState.SEEK_COVER
		_cover_timer = 2.2
		_pick_cover_waypoint()
		return

	if current_state in [AIState.SEEK_COVER, AIState.REPOSITION] and _cover_timer > 0.0:
		return

	var has_los := _perception.has_line_of_sight(_body, _current_target)
	var dist := _body.global_position.distance_to(_current_target.global_position)
	if has_los:
		_last_known_target_pos = _current_target.global_position
		if dist <= attack_range:
			current_state = AIState.ATTACK
		else:
			current_state = AIState.CHASE
	elif dist <= _perception.detection_range * 1.35:
		current_state = AIState.SEARCH if current_state == AIState.ATTACK else AIState.CHASE
		if current_state == AIState.SEARCH and _search_timer <= 0.0:
			_search_timer = 3.2
	else:
		_current_target = null
		current_state = AIState.RETURN_TO_PATROL


func _pick_cover_waypoint() -> void:
	if waypoints.is_empty():
		return
	var best_idx := _waypoint_index
	var best_score := -1.0
	var target_pos := _current_target.global_position if _is_target_valid(_current_target) else _body.global_position
	for idx in range(waypoints.size()):
		var wp := waypoints[idx]
		var away := wp.distance_to(target_pos)
		var travel := wp.distance_to(_body.global_position)
		if travel > 4.0 and away > best_score:
			best_score = away
			best_idx = idx
	_waypoint_index = best_idx


func _enter_reload() -> void:
	current_state = AIState.RELOAD
	_reload_watchdog = 3.0
	if _body.weapon_controller != null and not _body.weapon_controller.is_reloading():
		_body.weapon_controller.start_reload()


func _drive_reload(delta: float) -> void:
	# Keep strafing slowly while reloading instead of standing still
	_set_move_intent(Vector2(_strafe_sign * 0.45, 0.25), false, _body.rotation.y)
	_reload_watchdog -= delta
	var wpn := _body.weapon_controller
	if wpn == null or (not wpn.is_reloading() and wpn.get_current_mag() > 0) or _reload_watchdog <= 0.0:
		if _reload_watchdog <= 0.0 and wpn != null and wpn.get_current_mag() <= 0:
			wpn.reset_ammo()
		current_state = AIState.ATTACK if _can_attack_target() else AIState.PATROL


func _drive_patrol_movement() -> void:
	if waypoints.is_empty():
		current_state = AIState.IDLE
		return
	var target_wp := waypoints[_waypoint_index]
	if _body.global_position.distance_to(target_wp) < 2.6:
		_waypoint_index = (_waypoint_index + 1) % waypoints.size()
		target_wp = waypoints[_waypoint_index]
		if current_state == AIState.RETURN_TO_PATROL:
			current_state = AIState.PATROL
	_move_toward_point(target_wp, config.patrol_speed_scale if config != null else 0.78)


func apply_config(cfg: BotConfig) -> void:
	if cfg == null:
		return
	config = cfg
	attack_range = cfg.attack_range
	if _perception != null:
		_perception.detection_range = cfg.detection_range


func _drive_chase_movement() -> void:
	if not _is_target_valid(_current_target):
		current_state = AIState.SEARCH
		_search_timer = 3.0
		return
	var chase_speed := clampf(0.85 * (config.aggression if config != null else 1.0), 0.55, 1.0)
	_move_toward_point(_current_target.global_position, chase_speed)


func _drive_search_movement(delta: float) -> void:
	_search_timer -= delta
	if _search_timer <= 0.0 or _body.global_position.distance_to(_last_known_target_pos) < 2.4:
		_current_target = null
		current_state = AIState.RETURN_TO_PATROL
		return
	_move_toward_point(_last_known_target_pos, 0.82)


func _drive_cover_or_reposition(delta: float) -> void:
	_cover_timer -= delta
	if waypoints.is_empty() or _cover_timer <= 0.0:
		current_state = AIState.ATTACK if _can_attack_target() else AIState.PATROL
		return
	_move_toward_point(waypoints[_waypoint_index], 0.92)


func _drive_attack_movement() -> void:
	if not _is_target_valid(_current_target):
		current_state = AIState.RETURN_TO_PATROL
		return
	var dir := _current_target.global_position - _body.global_position
	dir.y = 0.0
	var dist := dir.length()
	var yaw := atan2(-dir.x, -dir.z) if dist > 0.05 else _body.rotation.y

	if dist > preferred_max_distance:
		_set_move_intent(Vector2(_strafe_sign * 0.42, -0.78), false, yaw)
	elif dist < preferred_min_distance:
		_set_move_intent(Vector2(_strafe_sign * 0.70, 0.55), false, yaw)
	else:
		_set_move_intent(Vector2(_strafe_sign * 0.72, -0.14), false, yaw)


func _move_toward_point(dest: Vector3, speed_scale: float) -> void:
	var next_pos := dest
	if _nav_agent != null:
		if _nav_refresh_timer <= 0.0 or dest.distance_squared_to(_last_nav_dest) > 2.25:
			_nav_agent.target_position = dest
			_last_nav_dest = dest
			_nav_refresh_timer = 0.25
		if not _nav_agent.is_navigation_finished():
			next_pos = _nav_agent.get_next_path_position()

	var to_target := next_pos - _body.global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.20:
		to_target = dest - _body.global_position
		to_target.y = 0.0
	if to_target.length_squared() < 0.20:
		_set_move_intent(Vector2.ZERO, false, _body.rotation.y)
		return
	var steer := to_target.normalized() + _separation_dir * 0.55
	steer.y = 0.0
	if steer.length_squared() < 0.01:
		steer = to_target.normalized()
	var yaw := atan2(-steer.x, -steer.z)
	_set_move_intent(Vector2(0.0, -speed_scale), false, yaw)


func _drive_combat(delta: float) -> void:
	if not _can_attack_target():
		return
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = config.fire_interval if config != null else 0.72
		var jit := config.aim_jitter if config != null else 0.35
		var jitter := Vector3(randf_range(-jit, jit), randf_range(-jit * 0.45, jit * 0.65), randf_range(-jit, jit))
		var aim_pos := _current_target.global_position + Vector3(0.0, 1.25, 0.0) + jitter
		_body.fire_at_target(aim_pos)


func _can_attack_target() -> bool:
	if not _is_target_valid(_current_target):
		return false
	var dist := _body.global_position.distance_to(_current_target.global_position)
	return dist <= attack_range and _perception.has_line_of_sight(_body, _current_target)


func _is_target_valid(target: PlayerController) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target.health_component != null and target.health_component.is_dead:
		return false
	return true


func _on_bot_died(_victim_id: int, _attacker_id: int) -> void:
	current_state = AIState.IDLE
	_current_target = null
	_set_move_intent(Vector2.ZERO, false, _body.rotation.y)


func _on_bot_respawned() -> void:
	current_state = AIState.PATROL
	_current_target = null
	_fire_timer = 0.2
	_last_progress_pos = _body.global_position
