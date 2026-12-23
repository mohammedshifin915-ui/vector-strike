extends Node3D

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_4_2Test] FAIL: " + msg)


func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await _test_skeleton_and_postures()
	await _test_fire_joystick_and_multitouch()
	print("[Phase5_4_2Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_skeleton_and_postures() -> void:
	var player_scene := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	add_child(player)
	player.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame

	var vis := player.visual_root
	var skel := vis._skeleton
	var spine_idx := skel.find_bone("Spine")
	var head_idx := skel.find_bone("Head")
	var hips_idx := skel.find_bone("Hips")
	var lfoot_idx := skel.find_bone("LeftFoot")

	_assert(skel != null and spine_idx != -1 and head_idx != -1 and lfoot_idx != -1, "Skeleton bones found")

	# 1. Idle alignment: Spine must stay at IDENTITY and Head upright > 1.4m.
	for i in 10:
		await get_tree().process_frame
	var head_stand_y := (skel.global_transform * skel.get_bone_global_pose(head_idx).origin).y
	var spine_stand_q := skel.get_bone_pose_rotation(spine_idx)
	_assert(head_stand_y > 1.4, "Standing Head world_y > 1.4 (got %.3f)" % head_stand_y)
	_assert(spine_stand_q.angle_to(Quaternion.IDENTITY) < 0.02, "Standing Spine has no accumulated twist")

	# 2. Crouch: Spine must not accumulate rotation across 45 frames; LeftFoot stays planted near ground.
	player.request_posture(PlayerController.Posture.CROUCHING, true)
	for i in 45:
		vis._process(0.05)
		await get_tree().process_frame
	var hips_crouch_y := (skel.global_transform * skel.get_bone_global_pose(hips_idx).origin).y
	var lfoot_crouch_y := (skel.global_transform * skel.get_bone_global_pose(lfoot_idx).origin).y
	var spine_crouch_angle := skel.get_bone_pose_rotation(spine_idx).angle_to(Quaternion.IDENTITY)
	_assert(hips_crouch_y < 0.65 and hips_crouch_y > 0.35, "Crouch Hips lowered (got %.3f)" % hips_crouch_y)
	_assert(lfoot_crouch_y >= -0.04 and lfoot_crouch_y < 0.14, "Crouch LeftFoot planted near ground (got %.3f)" % lfoot_crouch_y)
	_assert(spine_crouch_angle < 0.35, "Crouch Spine bounded without clock accumulation (got %.3f)" % spine_crouch_angle)

	# 3. Prone: flat face-down horizontal body, Head/Hips near ground, Spine not inverted.
	player.request_posture(PlayerController.Posture.PRONE, true)
	for i in 45:
		vis._process(0.05)
		await get_tree().process_frame
	var head_prone_y := (skel.global_transform * skel.get_bone_global_pose(head_idx).origin).y
	var hips_prone_y := (skel.global_transform * skel.get_bone_global_pose(hips_idx).origin).y
	_assert(vis._model_root.rotation.x > 1.45, "Prone face-down tilt applied (rot.x=%.3f)" % vis._model_root.rotation.x)
	_assert(head_prone_y > 0.15 and head_prone_y < 0.45, "Prone Head aligned near ground (got %.3f)" % head_prone_y)
	_assert(hips_prone_y > 0.15 and hips_prone_y < 0.40, "Prone Hips aligned near ground (got %.3f)" % hips_prone_y)

	# 4. Return to Standing: clean recovery with zero residual Spine twist or tilt.
	player.request_posture(PlayerController.Posture.STANDING, true)
	for i in 45:
		vis._process(0.05)
		await get_tree().process_frame
	var head_recover_y := (skel.global_transform * skel.get_bone_global_pose(head_idx).origin).y
	var spine_recover_angle := skel.get_bone_pose_rotation(spine_idx).angle_to(Quaternion.IDENTITY)
	_assert(vis._model_root.rotation.x < 0.05 and vis._model_root.position.y < 0.02, "Standing recovers model_root transform")
	_assert(head_recover_y > 1.4, "Standing after prone restores Head height (got %.3f)" % head_recover_y)
	_assert(spine_recover_angle < 0.02, "Standing after crouch/prone has zero Spine twist (got %.3f)" % spine_recover_angle)

	player.queue_free()


const FireJoystickScript := preload("res://scripts/ui/fire_joystick.gd")

func _test_fire_joystick_and_multitouch() -> void:
	InputManager.reset_inputs()
	var hud_scene := ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene
	var hud := hud_scene.instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame

	var fj: Control = hud.fire_button
	var vj := hud.joystick as TouchJoystick
	_assert(fj.get_script() == FireJoystickScript, "HUD FireButton uses FireJoystick")
	fj.size = Vector2(120, 120)
	fj.call("_update_geometry")
	var center: Vector2 = fj.size * 0.5

	# 1. Movement joystick alone must NEVER trigger firing.
	var vj_down := InputEventScreenTouch.new()
	vj_down.index = 0
	vj_down.pressed = true
	vj_down.position = Vector2(90, 90)
	vj._gui_input(vj_down)
	var vj_drag := InputEventScreenDrag.new()
	vj_drag.index = 0
	vj_drag.position = Vector2(90, 40)
	vj._gui_input(vj_drag)
	_assert(not InputManager.is_fire_held() and not fj.is_firing(), "Movement joystick does not trigger fire")
	_assert(InputManager.get_move_vector().y < -0.3, "Movement joystick moves forward")

	# 2. Simultaneous touch on FireJoystick center starts firing with zero aim vector (deadzone).
	var fj_down := InputEventScreenTouch.new()
	fj_down.index = 1
	fj_down.pressed = true
	fj_down.position = center
	fj._gui_input(fj_down)
	_assert(fj.is_firing() and InputManager.is_fire_held(), "FireJoystick center press starts firing")
	_assert(fj.get_aim_vector() == Vector2.ZERO, "FireJoystick center stays within deadzone")
	_assert(InputManager.get_move_vector().y < -0.3, "Multitouch preserves movement joystick while firing")

	# 3. Small drag inside deadzone remains zero.
	var fj_dz := InputEventScreenDrag.new()
	fj_dz.index = 1
	fj_dz.position = center + Vector2(3.0, 0.0)
	fj._gui_input(fj_dz)
	_assert(fj.get_aim_vector() == Vector2.ZERO, "Small drag inside deadzone yields zero aim vector")

	# 4. 360-degree directional drag (right, down-left diagonal, up) steers aim smoothly.
	var dirs := [
		Vector2(50, 0),
		Vector2(-38, 38),
		Vector2(0, -50),
		Vector2(-50, 0),
	]
	for d: Vector2 in dirs:
		var drag := InputEventScreenDrag.new()
		drag.index = 1
		drag.position = center + d
		fj._gui_input(drag)
		for _s in 6:
			fj._process(0.05)
		await get_tree().process_frame
		var aim_v: Vector2 = fj.call("get_aim_vector")
		var look_d := InputManager.consume_look_delta()
		_assert(aim_v.dot(d.normalized()) > 0.9, "FireJoystick directional aim matches %s" % d)
		_assert(look_d.length() > 0.0 and look_d.dot(d.normalized()) > 0.0, "FireJoystick look delta steers toward %s" % d)

	# 5. Releasing FireJoystick stops firing immediately while movement joystick stays active.
	var fj_up := InputEventScreenTouch.new()
	fj_up.index = 1
	fj_up.pressed = false
	fj_up.position = center
	fj._gui_input(fj_up)
	_assert(not fj.is_firing() and not InputManager.is_fire_held(), "FireJoystick release stops firing immediately")
	_assert(fj.get_aim_vector() == Vector2.ZERO, "FireJoystick release resets aim vector")
	_assert(InputManager.get_move_vector().y < -0.3, "Releasing FireJoystick does not cancel movement joystick")

	var vj_up := InputEventScreenTouch.new()
	vj_up.index = 0
	vj_up.pressed = false
	vj_up.position = Vector2(90, 40)
	vj._gui_input(vj_up)
	hud.queue_free()
	InputManager.reset_inputs()
