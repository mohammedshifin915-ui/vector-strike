class_name DamageDirectionIndicator
extends Control
## Subtle camera-relative directional damage arc around the crosshair.

@export var display_duration: float = 0.85
@export var arc_radius: float = 76.0

var _indicators: Array[Dictionary] = [] # {world_pos, age}
var _player: PlayerController


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind_player(p: PlayerController) -> void:
	_player = p
	_indicators.clear()
	queue_redraw()


func add_damage_source(attacker_world_pos: Vector3) -> void:
	if _indicators.size() >= 6:
		_indicators.pop_front()
	_indicators.append({"pos": attacker_world_pos, "age": 0.0})
	queue_redraw()


func _process(delta: float) -> void:
	if _indicators.is_empty():
		return
	for i in range(_indicators.size() - 1, -1, -1):
		_indicators[i]["age"] = float(_indicators[i]["age"]) + delta
		if float(_indicators[i]["age"]) >= display_duration:
			_indicators.remove_at(i)
	queue_redraw()


func _draw() -> void:
	if _indicators.is_empty() or _player == null or not is_instance_valid(_player):
		return
	var center := size * 0.5
	var cam := _player.camera_rig.camera if (_player.camera_rig != null and _player.camera_rig.camera != null) else null
	var fwd := -cam.global_transform.basis.z if cam != null else (-_player.visual_root.global_transform.basis.z if _player.visual_root != null else Vector3.FORWARD)
	var right := cam.global_transform.basis.x if cam != null else (_player.visual_root.global_transform.basis.x if _player.visual_root != null else Vector3.RIGHT)
	fwd.y = 0.0
	right.y = 0.0
	if fwd.length_squared() > 0.001:
		fwd = fwd.normalized()
	if right.length_squared() > 0.001:
		right = right.normalized()

	for ind: Dictionary in _indicators:
		var to_atk := (ind["pos"] as Vector3) - _player.global_position
		to_atk.y = 0.0
		if to_atk.length_squared() < 0.001:
			continue
		to_atk = to_atk.normalized()
		var local_x := to_atk.dot(right)
		var local_y := -to_atk.dot(fwd) # -1 is UP (ahead), +1 is DOWN (behind)
		var angle := atan2(local_y, local_x)
		var alpha := clampf(1.0 - (float(ind["age"]) / display_duration), 0.0, 1.0)
		draw_arc(center, arc_radius, angle - 0.36, angle + 0.36, 16, Color(0.96, 0.16, 0.18, alpha * 0.92), 5.5)
		draw_arc(center, arc_radius - 5.0, angle - 0.24, angle + 0.24, 12, Color(1.0, 0.42, 0.40, alpha * 0.55), 2.0)
