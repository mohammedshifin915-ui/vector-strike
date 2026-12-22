class_name BotController
extends Node
## Offline AI decision brain using NavigationAgent3D and WeaponController.

enum AIState {
	PATROL,
	ENGAGE,
	RETREAT,
	DEAD,
}

@export var config: BotConfig
@export var waypoints: Array[Vector3] = []

var current_state: AIState = AIState.PATROL
var _body: PlayerController
var _perception: BotPerception
var _nav_agent: NavigationAgent3D
var _decision_timer: float = 0.0
var _fire_timer: float = 0.0
var _waypoint_index: int = 0
var _current_target: Node3D = null


func _ready() -> void:
	_body = get_parent() as PlayerController
	if _body != null:
		_body.is_bot = true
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
	if _body == null or current_state == AIState.DEAD:
		return

	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = config.reaction_interval if config != null else 0.35
		_evaluate_state()

	_drive_movement()
	_drive_combat(delta)


func _evaluate_state() -> void:
	if _body.health_component != null and _body.health_component.is_dead:
		current_state = AIState.DEAD
		return

	_current_target = _perception.find_nearest_target(_body, _body.peer_id)
	if _current_target != null:
		current_state = AIState.ENGAGE
		if _nav_agent != null:
			_nav_agent.target_position = _current_target.global_position
	else:
		current_state = AIState.PATROL
		if _nav_agent != null and not waypoints.is_empty():
			if _body.global_position.distance_to(waypoints[_waypoint_index]) < 2.2:
				_waypoint_index = (_waypoint_index + 1) % waypoints.size()
			_nav_agent.target_position = waypoints[_waypoint_index]


func _drive_movement() -> void:
	var next_pos := _body.global_position
	var speed_scale := config.patrol_speed_scale if config != null else 0.72

	if current_state == AIState.ENGAGE and _current_target != null:
		var dist := _body.global_position.distance_to(_current_target.global_position)
		if dist < 9.0:
			_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)
			return
		speed_scale = 0.85

	if _nav_agent != null and not _nav_agent.is_navigation_finished():
		next_pos = _nav_agent.get_next_path_position()
	elif current_state == AIState.ENGAGE and _current_target != null:
		next_pos = _current_target.global_position
	elif not waypoints.is_empty():
		next_pos = waypoints[_waypoint_index]

	var to_target := next_pos - _body.global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.25:
		_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)
		return

	var yaw := atan2(-to_target.x, -to_target.z)
	_body.set_ai_input(Vector2(0.0, -speed_scale), false, yaw)


func _drive_combat(delta: float) -> void:
	if current_state != AIState.ENGAGE or _current_target == null:
		return
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = 0.75
		var jitter := Vector3(randf_range(-0.35, 0.35), randf_range(-0.15, 0.25), randf_range(-0.35, 0.35))
		var aim_pos := _current_target.global_position + Vector3(0.0, 1.25, 0.0) + jitter
		_body.fire_at_target(aim_pos)


func _on_bot_died(_victim_id: int, _attacker_id: int) -> void:
	current_state = AIState.DEAD
	_current_target = null
	_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)


func _on_bot_respawned() -> void:
	current_state = AIState.PATROL
	_current_target = null
