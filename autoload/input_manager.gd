extends Node
## Unified input abstraction combining mobile touch controls with desktop fallback.

signal jump_requested
signal fire_state_changed(is_firing: bool)
signal sprint_state_changed(is_sprinting: bool)
signal reload_requested
signal weapon_switch_requested
signal crouch_requested
signal prone_requested
signal stand_requested
signal medkit_requested

var _touch_move: Vector2 = Vector2.ZERO
var _touch_look_delta: Vector2 = Vector2.ZERO
var _mouse_look_delta: Vector2 = Vector2.ZERO

var _jump_queued: bool = false
var _jump_held: bool = false
var _fire_held: bool = false
var _aim_held: bool = false
var _sprint_held: bool = false
var _reload_queued: bool = false
var _switch_queued: bool = false
var _crouch_queued: bool = false
var _prone_queued: bool = false
var _stand_queued: bool = false
var _medkit_queued: bool = false
var _mouse_look_active: bool = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		reset_inputs()


func _unhandled_input(event: InputEvent) -> void:
	if GameStateManager.is_dedicated_server:
		return

	# Never treat touch-emulated mouse events (device == -1) or Android touches as desktop mouse fire/aim.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or OS.has_feature("android"):
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_look_active = mb.pressed
			_aim_held = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			set_touch_fire(mb.pressed)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION or OS.has_feature("android"):
			return
		if _mouse_look_active or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_mouse_look_delta += mm.relative
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_R:
				trigger_touch_reload()
			elif key.keycode == KEY_Q:
				trigger_touch_weapon_switch()
			elif key.keycode == KEY_C:
				trigger_touch_crouch()
			elif key.keycode == KEY_Z:
				trigger_touch_prone()
			elif key.keycode == KEY_H:
				trigger_touch_medkit()


func set_touch_move(direction: Vector2) -> void:
	var deadzone := float(ConfigManager.get_value("controls", "touch_joystick_deadzone", 0.12))
	var mag := direction.length()
	if mag <= deadzone:
		_touch_move = Vector2.ZERO
	else:
		var rescaled := clampf((mag - deadzone) / maxf(0.001, 1.0 - deadzone), 0.0, 1.0)
		_touch_move = direction.normalized() * rescaled


func add_touch_look_delta(delta: Vector2) -> void:
	_touch_look_delta += delta


func set_touch_jump(pressed: bool) -> void:
	if pressed and not _jump_held:
		_jump_queued = true
		jump_requested.emit()
	_jump_held = pressed


func set_touch_fire(pressed: bool) -> void:
	if pressed != _fire_held:
		_fire_held = pressed
		fire_state_changed.emit(_fire_held)


func set_touch_aim(pressed: bool) -> void:
	_aim_held = pressed


func set_touch_sprint(pressed: bool) -> void:
	if pressed != _sprint_held:
		_sprint_held = pressed
		sprint_state_changed.emit(_sprint_held)


func trigger_touch_reload() -> void:
	_reload_queued = true
	reload_requested.emit()


func trigger_touch_weapon_switch() -> void:
	_switch_queued = true
	weapon_switch_requested.emit()


func trigger_touch_crouch() -> void:
	_crouch_queued = true
	crouch_requested.emit()


func trigger_touch_prone() -> void:
	_prone_queued = true
	prone_requested.emit()


func trigger_touch_stand() -> void:
	_stand_queued = true
	stand_requested.emit()


func trigger_touch_medkit() -> void:
	_medkit_queued = true
	medkit_requested.emit()


func get_move_vector() -> Vector2:
	if _touch_move.length_squared() > 0.0001:
		return _touch_move

	var keyboard_move := Vector2.ZERO
	if InputMap.has_action("move_left") and InputMap.has_action("move_right") \
			and InputMap.has_action("move_forward") and InputMap.has_action("move_backward"):
		keyboard_move = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	else:
		var x := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		var y := float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		keyboard_move = Vector2(x, y).limit_length(1.0)

	return keyboard_move


func consume_look_delta() -> Vector2:
	var touch_sens := float(ConfigManager.get_value("controls", "touch_camera_sensitivity", 0.35))
	var global_sens := float(ConfigManager.get_value("controls", "camera_sensitivity", 1.0))
	var horiz_sens := float(ConfigManager.get_value("controls", "camera_sens_horizontal", 1.0))
	var vert_sens := float(ConfigManager.get_value("controls", "camera_sens_vertical", 1.0))
	var raw := (_touch_look_delta * touch_sens + _mouse_look_delta * 0.2) * global_sens
	var delta := Vector2(raw.x * horiz_sens, raw.y * vert_sens)
	_touch_look_delta = Vector2.ZERO
	_mouse_look_delta = Vector2.ZERO
	return delta


func consume_jump_pressed() -> bool:
	var kb_jump := Input.is_action_just_pressed("jump") if InputMap.has_action("jump") else false
	var triggered := _jump_queued or kb_jump
	_jump_queued = false
	return triggered


func consume_reload_pressed() -> bool:
	var t := _reload_queued
	_reload_queued = false
	return t


func consume_weapon_switch_pressed() -> bool:
	var t := _switch_queued
	_switch_queued = false
	return t


func consume_crouch_pressed() -> bool:
	var t := _crouch_queued
	_crouch_queued = false
	return t


func consume_prone_pressed() -> bool:
	var t := _prone_queued
	_prone_queued = false
	return t


func consume_stand_pressed() -> bool:
	var t := _stand_queued
	_stand_queued = false
	return t


func consume_medkit_pressed() -> bool:
	var t := _medkit_queued
	_medkit_queued = false
	return t


func is_jump_held() -> bool:
	var kb_jump := Input.is_action_pressed("jump") if InputMap.has_action("jump") else Input.is_key_pressed(KEY_SPACE)
	return _jump_held or kb_jump


func is_fire_held() -> bool:
	var kb_fire := Input.is_action_pressed("fire") if InputMap.has_action("fire") else false
	return _fire_held or kb_fire


func is_aim_held() -> bool:
	var kb_aim := Input.is_action_pressed("aim") if InputMap.has_action("aim") else false
	return _aim_held or kb_aim


func is_sprint_held() -> bool:
	var kb_sprint := Input.is_action_pressed("sprint") if InputMap.has_action("sprint") else Input.is_key_pressed(KEY_SHIFT)
	return _sprint_held or kb_sprint


func reset_inputs() -> void:
	_touch_move = Vector2.ZERO
	_touch_look_delta = Vector2.ZERO
	_mouse_look_delta = Vector2.ZERO
	_jump_queued = false
	_jump_held = false
	if _fire_held:
		_fire_held = false
		fire_state_changed.emit(false)
	_aim_held = false
	if _sprint_held:
		_sprint_held = false
		sprint_state_changed.emit(false)
	_reload_queued = false
	_switch_queued = false
	_crouch_queued = false
	_prone_queued = false
	_stand_queued = false
	_medkit_queued = false
	_mouse_look_active = false
