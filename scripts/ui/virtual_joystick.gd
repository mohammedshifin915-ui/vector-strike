class_name TouchJoystick
extends Control
## Multi-touch virtual thumbstick for Android landscape movement.

signal vector_changed(direction: Vector2)

@export var max_radius: float = 68.0
@export var knob_radius: float = 28.0
@export var base_color: Color = Color(0.08, 0.14, 0.22, 0.45)
@export var ring_color: Color = Color(0.18, 0.78, 0.95, 0.65)
@export var knob_color: Color = Color(0.22, 0.88, 1.0, 0.85)

var _touch_index: int = -1
var _current_vector: Vector2 = Vector2.ZERO
var _knob_offset: Vector2 = Vector2.ZERO
var _base_center: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_update_home_center()
	resized.connect(_update_home_center)
	if not SceneManager.scene_changing.is_connected(_on_scene_changing):
		SceneManager.scene_changing.connect(_on_scene_changing)


func _exit_tree() -> void:
	if SceneManager.scene_changing.is_connected(_on_scene_changing):
		SceneManager.scene_changing.disconnect(_on_scene_changing)
	_reset_stick()


func _on_scene_changing(_target: String) -> void:
	_reset_stick()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_reset_stick()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			_touch_index = touch.index
			_base_center = _clamp_base_center(touch.position)
			_update_stick(touch.position)
			accept_event()
		elif not touch.pressed and touch.index == _touch_index:
			_reset_stick()
			accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_stick(drag.position)
			accept_event()


func _update_home_center() -> void:
	if _touch_index == -1:
		_base_center = Vector2(minf(138.0, size.x * 0.5), maxf(max_radius + 16.0, size.y - 138.0))
		queue_redraw()


func _clamp_base_center(pos: Vector2) -> Vector2:
	var pad := max_radius + 12.0
	return Vector2(
		clampf(pos.x, pad, maxf(pad, size.x - pad)),
		clampf(pos.y, pad, maxf(pad, size.y - pad))
	)


func _update_stick(local_pos: Vector2) -> void:
	var offset := local_pos - _base_center
	if offset.length() > max_radius:
		offset = offset.normalized() * max_radius
	_knob_offset = offset
	_current_vector = offset / max_radius
	vector_changed.emit(_current_vector)
	InputManager.set_touch_move(_current_vector)
	queue_redraw()


func _reset_stick() -> void:
	_touch_index = -1
	_current_vector = Vector2.ZERO
	_knob_offset = Vector2.ZERO
	_update_home_center()
	vector_changed.emit(Vector2.ZERO)
	InputManager.set_touch_move(Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	var center := _base_center if _base_center != Vector2.ZERO else size * 0.5
	draw_circle(center, max_radius, base_color)
	draw_arc(center, max_radius, 0.0, TAU, 40, ring_color, 2.5, true)
	draw_circle(center + _knob_offset, knob_radius, knob_color)
