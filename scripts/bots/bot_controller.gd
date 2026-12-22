class_name BotController
extends Node
## Offline AI decision brain driving a PlayerController independently of Supabase.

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
var _decision_timer: float = 0.0
var _waypoint_index: int = 0
var _current_target: Node3D = null


func _ready() -> void:
	_body = get_parent() as PlayerController
	if _body != null:
		_body.is_bot = true

	_perception = BotPerception.new()
	_perception.name = "BotPerception"
	add_child(_perception)
	if config != null:
		_perception.detection_range = config.detection_range


func _physics_process(delta: float) -> void:
	if _body == null or current_state == AIState.DEAD:
		return

	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = config.reaction_interval if config != null else 0.35
		_evaluate_state()

	_drive_movement()


func _evaluate_state() -> void:
	_current_target = _perception.find_nearest_target(_body, _body.peer_id)
	if _current_target != null:
		current_state = AIState.ENGAGE
	else:
		current_state = AIState.PATROL


func _drive_movement() -> void:
	var target_pos := _body.global_position
	var speed_scale := config.patrol_speed_scale if config != null else 0.75

	if current_state == AIState.ENGAGE and _current_target != null:
		target_pos = _current_target.global_position
		speed_scale = 0.9
	elif not waypoints.is_empty():
		target_pos = waypoints[_waypoint_index]
		if _body.global_position.distance_to(target_pos) < 1.5:
			_waypoint_index = (_waypoint_index + 1) % waypoints.size()

	var to_target := target_pos - _body.global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.25:
		_body.set_ai_input(Vector2.ZERO, false, _body.rotation.y)
		return

	var yaw := atan2(-to_target.x, -to_target.z)
	# Move forward relative to the bot's target yaw.
	_body.set_ai_input(Vector2(0.0, -speed_scale), false, yaw)
