class_name BotController
extends Node
## Offline AI combat state machine using NavigationAgent3D and WeaponController.

enum AIState {
	IDLE,
	PATROL,
	DETECT_PLAYER,
	CHASE,
	ATTACK,
	RELOAD,
	RETURN_TO_PATROL,
}

@export var config: BotConfig
@export var waypoints: Array[Vector3] = []
@export var attack_range: float = 24.0
@export var stop_distance: float = 9.0

var current_state: AIState = AIState.PATROL
var _body: PlayerController
var _perception: BotPerception
var _nav_agent: NavigationAgent3D
var _decision_timer: float = 0.0
var _fire_timer: float = 0.0
var _reload_watchdog: float = 0.0
var _detect_timer: float = 0.0
var _waypoint_index: int = 0
var _current_target: PlayerController = null


func _ready() -> void:
	_body = get_parent() as PlayerController
	if _body != null:
		_body.is_bot = true
		if _body.weapon_controller != null:
			_body.weapon_controller.infinite_reserve = true
		if _body.health_component != null:
			_body.health_component.died.connect(_on_bot_died)
			_body.health_component.respawned.connect(_on_bot_respawned)

	_perception = BotPerception.new()
	_perception.name = "BotPerception"
	add_child(_perception)
	if config != null:
		_perception.detection_range = config.detection_range

	_nav_agent = get_parent().get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if waypoints.is_empty():
		waypoints = [
			Vector3(-46, 0, -28),
			Vector3(0, 0, 2),
			Vector3(44, 0, -32),
			Vector3(48, 1.6, 28),
			Vector3(-56, 0, 40),
		]


func _physics_process(delta: float) -> void:
	if _body == null:
		return
	if _body.health_component != null and _body.health_component.is_dead:
		current_state = AIState.IDLE
		return

	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = config.reaction_interval if config != null else 0.30
		_evaluate_state()

	match current_state:
		AIState.IDLE:
			_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)
		AIState.PATROL, AIState.RETURN_TO_PATROL:
			_drive_patrol_movement()
		AIState.DETECT_PLAYER:
			_detect_timer -= delta
			_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)
			if _detect_timer <= 0.0:
				current_state = AIState.ATTACK if _can_attack_target() else AIState.CHASE
		AIState.CHASE:
			_drive_chase_movement()
		AIState.ATTACK:
			_drive_attack_movement()
			_drive_combat(delta)
		AIState.RELOAD:
			_drive_reload(delta)


func _evaluate_state() -> void:
	var wpn := _body.weapon_controller
	if wpn != null and (wpn.is_reloading() or wpn.get_current_mag() <= 0):
		if current_state != AIState.RELOAD:
			_enter_reload()
		return

	if not _is_target_valid(_current_target):
		_current_target = _perception.find_nearest_target(_body, _body.peer_id)
		if _current_target != null:
			current_state = AIState.DETECT_PLAYER
			_detect_timer = 0.2
			return
		if current_state in [AIState.CHASE, AIState.ATTACK, AIState.DETECT_PLAYER]:
			current_state = AIState.RETURN_TO_PATROL
		elif current_state == AIState.IDLE:
			current_state = AIState.PATROL
		return

	var has_los := _perception.has_line_of_sight(_body, _current_target)
	var dist := _body.global_position.distance_to(_current_target.global_position)
	if has_los and dist <= attack_range:
		current_state = AIState.ATTACK
	elif dist <= _perception.detection_range * 1.25:
		current_state = AIState.CHASE
	else:
		_current_target = null
		current_state = AIState.RETURN_TO_PATROL


func _enter_reload() -> void:
	current_state = AIState.RELOAD
	_reload_watchdog = 3.0
	if _body.weapon_controller != null and not _body.weapon_controller.is_reloading():
		_body.weapon_controller.start_reload()


func _drive_reload(delta: float) -> void:
	_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)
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
	if _body.global_position.distance_to(target_wp) < 2.2:
		_waypoint_index = (_waypoint_index + 1) % waypoints.size()
		target_wp = waypoints[_waypoint_index]
		if current_state == AIState.RETURN_TO_PATROL:
			current_state = AIState.PATROL

	_move_toward_point(target_wp, config.patrol_speed_scale if config != null else 0.72)


func _drive_chase_movement() -> void:
	if not _is_target_valid(_current_target):
		current_state = AIState.RETURN_TO_PATROL
		return
	_move_toward_point(_current_target.global_position, 0.85)


func _drive_attack_movement() -> void:
	if not _is_target_valid(_current_target):
		current_state = AIState.RETURN_TO_PATROL
		return
	var dist := _body.global_position.distance_to(_current_target.global_position)
	if dist > stop_distance:
		_move_toward_point(_current_target.global_position, 0.65)
	else:
		var dir := _current_target.global_position - _body.global_position
		dir.y = 0.0
		var yaw := atan2(-dir.x, -dir.z) if dir.length_squared() > 0.01 else _body.rotation.y
		_body.set_ai_input(Vector2.ZERO, false, yaw)


func _move_toward_point(dest: Vector3, speed_scale: float) -> void:
	var next_pos := dest
	if _nav_agent != null:
		_nav_agent.target_position = dest
		if not _nav_agent.is_navigation_finished():
			next_pos = _nav_agent.get_next_path_position()

	var to_target := next_pos - _body.global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.25:
		_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)
		return
	var yaw := atan2(-to_target.x, -to_target.z)
	_body.set_ai_input(Vector2(0.0, -speed_scale), false, yaw)


func _drive_combat(delta: float) -> void:
	if not _can_attack_target():
		return
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = 0.75
		var jitter := Vector3(randf_range(-0.35, 0.35), randf_range(-0.15, 0.25), randf_range(-0.35, 0.35))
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
	_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)


func _on_bot_respawned() -> void:
	current_state = AIState.PATROL
	_current_target = null
	_fire_timer = 0.2
