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


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			_touch_index = touch.index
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


func _update_stick(local_pos: Vector2) -> void:
	var center := size * 0.5
	var offset := local_pos - center
	if offset.length() > max_radius:
		offset = offset.normalized() * max_radius
	_knob_offset = offset
	_current_vector = offset / max_radius
	# Screen Y is down, but InputManager expects forward = negative Y in 2D vector (W = -1).
	vector_changed.emit(Vector2(_current_vector.x, _current_vector.y))
	InputManager.set_touch_move(Vector2(_current_vector.x, _current_vector.y))
	queue_redraw()


func _reset_stick() -> void:
	_touch_index = -1
	_current_vector = Vector2.ZERO
	_knob_offset = Vector2.ZERO
	vector_changed.emit(Vector2.ZERO)
	InputManager.set_touch_move(Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	draw_circle(center, max_radius, base_color)
	draw_arc(center, max_radius, 0.0, TAU, 40, ring_color, 2.5, true)
	draw_circle(center + _knob_offset, knob_radius, knob_color)
