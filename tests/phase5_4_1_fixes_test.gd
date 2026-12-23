extends Node

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/touch_hud.tscn")

var _failures: Array[String] = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase541Test] Starting Phase 5.4.1 Controls, Posture & Animation Fixes suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase541Test] ALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase541Test] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	GameStateManager.is_dedicated_server = false

	var floor_body := StaticBody3D.new()
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(40, 1, 40)
	floor_col.shape = floor_box
	floor_body.position = Vector3(0, -0.5, 0)
	floor_body.add_child(floor_col)
	add_child(floor_body)

	var p := PLAYER_SCENE.instantiate() as PlayerController
	p.peer_id = 1
	add_child(p)
	var hud := HUD_SCENE.instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame

	# 1. Free Fire-inspired Fire press-and-hold + drag-to-aim
	InputManager.reset_inputs()
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 2
	touch_down.pressed = true
	touch_down.position = Vector2(40, 40)
	hud._on_fire_button_gui_input(touch_down)
	_assert(InputManager.is_fire_held(), "Fire press must activate fire_held")

	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = Vector2(105, 62)
	hud._on_fire_button_gui_input(drag)
	hud.fire_button._process(0.05)
	hud.fire_button._process(0.05)
	var look_d := InputManager.consume_look_delta()
	_assert(absf(look_d.x) > 0.1, "Dragging Fire button must adjust camera look delta")
	_assert(InputManager.is_fire_held(), "Fire must remain held while dragging")

	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 2
	touch_up.pressed = false
	hud._on_fire_button_gui_input(touch_up)
	_assert(not InputManager.is_fire_held(), "Releasing Fire must stop firing")

	# 2. Crouch ground alignment (model_root must NOT sink below ground)
	_assert(p.request_posture(PlayerController.Posture.CROUCHING), "Should enter CROUCHING")
	for _i in range(20):
		await get_tree().process_frame
	_assert(p.visual_root._model_root.position.y >= -0.02, "Crouching model_root must stay >= ground (got %.3f)" % p.visual_root._model_root.position.y)
	_assert(p.visual_root._crouch_weight > 0.85, "Crouch weight should blend near 1.0")

	# 3. Prone face-down orientation (+1.46 rad around local X when rotation.y = PI)
	_assert(p.request_posture(PlayerController.Posture.PRONE), "Should enter PRONE")
	for _i in range(20):
		await get_tree().process_frame
	_assert(p.visual_root._model_root.rotation.x > 1.2, "Prone model_root.rotation.x must tilt face-DOWN (> 1.2, got %.2f)" % p.visual_root._model_root.rotation.x)

	_assert(p.request_posture(PlayerController.Posture.STANDING), "Should return to STANDING")
	for _i in range(15):
		await get_tree().process_frame

	# 4. Jump movement responsiveness (no post-jump lock)
	for _i in range(5):
		await get_tree().physics_frame
	InputManager.set_touch_jump(true)
	await get_tree().physics_frame
	InputManager.set_touch_jump(false)
	while not p.is_on_floor():
		await get_tree().physics_frame
	var land_pos := p.global_position
	InputManager.set_touch_move(Vector2(0.0, -1.0))
	for _i in range(12):
		await get_tree().physics_frame
	var post_land_dist := p.global_position.distance_to(land_pos)
	_assert(post_land_dist > 0.20, "Player must move immediately after landing (moved %.2fm)" % post_land_dist)

	# 5 & 6. Running + firing & strafing + firing keep BaseSM in Locomotion (legs animate!)
	p.visual_root.play_shoot()
	for _i in range(8):
		await get_tree().physics_frame
	_assert(p.visual_root._state_machine.get_current_node() == "Locomotion", "BaseSM must stay in Locomotion while running and firing")
	_assert(p.visual_root._locomotion_blend > 0.4, "Locomotion blend must reflect running speed while firing")

	# 7. Stop moving while firing -> legs return to idle (blend -> 0)
	InputManager.set_touch_move(Vector2.ZERO)
	for _i in range(25):
		await get_tree().physics_frame
	p.visual_root.play_shoot()
	await get_tree().process_frame
	_assert(p.visual_root._state_machine.get_current_node() == "Locomotion", "BaseSM stays in Locomotion when idle+firing")
	_assert(p.visual_root._locomotion_blend < 0.15, "Locomotion blend must return near 0.0 when stopped while firing")

	# 8. Multiplayer posture sync
	p.peer_id = 0
	p.rpc_sync_state(p.global_position, Vector3.ZERO, 0.0, true, false, PlayerController.Posture.PRONE)
	_assert(p._net_posture == PlayerController.Posture.PRONE, "rpc_sync_state must sync PRONE posture")

	hud.queue_free()
	p.queue_free()
	floor_body.queue_free()
	await get_tree().process_frame
