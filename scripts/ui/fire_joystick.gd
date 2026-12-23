class_name FireJoystick
extends Control
## Free Fire-style circular drag-to-aim fire joystick.
## Holding starts firing immediately; dragging in 360 degrees steers camera aim;
## releasing stops firing immediately. Independent of movement VirtualJoystick.

signal fire_started
signal fire_stopped
signal aim_direction_changed(direction: Vector2)

@export var deadzone: float = 0.14
@export var aim_turn_speed_x: float = 220.0
@export var aim_turn_speed_y: float = 115.0
@export var smoothing_speed: float = 18.0
@export var fire_icon: Texture2D = preload("res://assets/textures/ui/hud_icons/icon_fire.png")
var icon: Texture2D:
	get:
		return fire_icon
var text: String = ""

@export var base_color: Color = Color(0.08, 0.11, 0.15, 0.58)
@export var active_base_color: Color = Color(0.28, 0.14, 0.05, 0.72)
@export var ring_color: Color = Color(0.95, 0.62, 0.15, 0.78)
@export var active_ring_color: Color = Color(1.0, 0.78, 0.25, 0.98)
@export var knob_color: Color = Color(0.95, 0.45, 0.12, 0.88)

var _touch_index: int = -1
var _mouse_held: bool = false
var _is_firing: bool = false
var _base_center: Vector2 = Vector2.ZERO
var _max_radius: float = 50.0
var _knob_radius: float = 22.0
var _knob_offset: Vector2 = Vector2.ZERO
var _target_aim_vector: Vector2 = Vector2.ZERO
var _aim_vector: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_update_geometry()
	resized.connect(_update_geometry)
	if not SceneManager.scene_changing.is_connected(_on_scene_changing):
		SceneManager.scene_changing.connect(_on_scene_changing)


func _exit_tree() -> void:
	if SceneManager.scene_changing.is_connected(_on_scene_changing):
		SceneManager.scene_changing.disconnect(_on_scene_changing)
	reset_stick()


func _on_scene_changing(_target: String) -> void:
	reset_stick()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		reset_stick()


func _update_geometry() -> void:
	_base_center = size * 0.5
	var min_dim := minf(size.x, size.y)
	_max_radius = maxf(24.0, min_dim * 0.42)
	_knob_radius = maxf(12.0, _max_radius * 0.46)
	queue_redraw()


func _process(delta: float) -> void:
	if not _is_firing:
		return
	var blend := clampf(smoothing_speed * delta, 0.0, 1.0)
	_aim_vector = _aim_vector.lerp(_target_aim_vector, blend)
	if _target_aim_vector == Vector2.ZERO and _aim_vector.length_squared() < 0.0001:
		_aim_vector = Vector2.ZERO
	if _aim_vector.length_squared() > 0.0001:
		var delta_look := Vector2(_aim_vector.x * aim_turn_speed_x, _aim_vector.y * aim_turn_speed_y) * delta
		InputManager.add_touch_look_delta(delta_look)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			_touch_index = touch.index
			_start_fire()
			_update_stick(touch.position)
			accept_event()
		elif not touch.pressed and touch.index == _touch_index:
			reset_stick()
			accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_stick(drag.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or OS.has_feature("android"):
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not _mouse_held:
				_mouse_held = true
				_start_fire()
				_update_stick(mb.position)
				accept_event()
			elif not mb.pressed and _mouse_held:
				reset_stick()
				accept_event()
	elif event is InputEventMouseMotion and _mouse_held:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION or OS.has_feature("android"):
			return
		_update_stick(mm.position)
		accept_event()


func _start_fire() -> void:
	if not _is_firing:
		_is_firing = true
		InputManager.set_touch_fire(true)
		fire_started.emit()
		queue_redraw()


func _update_stick(local_pos: Vector2) -> void:
	var offset := local_pos - _base_center
	if offset.length() > _max_radius:
		offset = offset.normalized() * _max_radius
	_knob_offset = offset
	var raw := offset / maxf(1.0, _max_radius)
	var dz := clampf(float(ConfigManager.get_value("controls", "fire_joystick_deadzone", deadzone)), 0.0, 0.8)
	var mag := raw.length()
	if mag <= dz:
		_target_aim_vector = Vector2.ZERO
	else:
		var rescaled := clampf((mag - dz) / maxf(0.001, 1.0 - dz), 0.0, 1.0)
		_target_aim_vector = raw.normalized() * rescaled
	aim_direction_changed.emit(_target_aim_vector)
	queue_redraw()


func reset_stick() -> void:
	var was_firing := _is_firing
	_touch_index = -1
	_mouse_held = false
	_is_firing = false
	_knob_offset = Vector2.ZERO
	_target_aim_vector = Vector2.ZERO
	_aim_vector = Vector2.ZERO
	InputManager.set_touch_fire(false)
	if was_firing:
		fire_stopped.emit()
	aim_direction_changed.emit(Vector2.ZERO)
	queue_redraw()


func get_aim_vector() -> Vector2:
	return _target_aim_vector


func get_smoothed_aim_vector() -> Vector2:
	return _aim_vector


func is_firing() -> bool:
	return _is_firing


func _draw() -> void:
	var center := _base_center if _base_center != Vector2.ZERO else size * 0.5
	var bg := active_base_color if _is_firing else base_color
	var ring := active_ring_color if _is_firing else ring_color
	draw_circle(center, _max_radius, bg)
	draw_arc(center, _max_radius, 0.0, TAU, 44, ring, 2.5, true)

	# 4-way directional ticks for clear 360-degree aim feedback.
	for i in 4:
		var dir := Vector2.RIGHT.rotated(float(i) * PI * 0.5)
		draw_line(center + dir * (_max_radius - 7.0), center + dir * (_max_radius - 1.0), ring, 2.0, true)

	var thumb_pos := center + _knob_offset
	draw_circle(thumb_pos, _knob_radius, knob_color)
	draw_arc(thumb_pos, _knob_radius, 0.0, TAU, 32, Color(1.0, 0.9, 0.6, 0.95), 2.0, true)

	if fire_icon != null:
		var icon_sz := Vector2.ONE * (_knob_radius * 1.35)
		draw_texture_rect(fire_icon, Rect2(thumb_pos - icon_sz * 0.5, icon_sz), false, Color(1, 1, 1, 0.95))
