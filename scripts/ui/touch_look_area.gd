class_name TouchLookArea
extends Control
## Multi-touch right-side camera look region that avoids interfering with UI buttons.

var _touch_index: int = -1
var _last_position: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_touch_index = -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			_touch_index = touch.index
			_last_position = touch.position
			accept_event()
		elif not touch.pressed and touch.index == _touch_index:
			_touch_index = -1
			accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			var delta := drag.position - _last_position
			_last_position = drag.position
			InputManager.add_touch_look_delta(delta)
			accept_event()
