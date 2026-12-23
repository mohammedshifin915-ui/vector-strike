extends Node3D

const FireJoystickScript := preload("res://scripts/ui/fire_joystick.gd")

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_4_3Test] FAIL: " + msg)


func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	await get_tree().process_frame
	await get_tree().process_frame
	await _test_fire_joystick_camera_and_muzzle_sync()
	await _test_obstacle_behind_muzzle_and_enemy_hit()
	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_4_3Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_fire_joystick_camera_and_muzzle_sync() -> void:
	InputManager.reset_inputs()
	var hud_scene := ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene
	var hud := hud_scene.instantiate() as TouchHUD
	add_child(hud)

	var player_scene := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	add_child(player)
	player.global_position = Vector3.ZERO
	player.apply_spawn_orientation(0.0)
	await get_tree().process_frame
	await get_tree().process_frame

	var cam_rig := player.camera_rig
	var cam := cam_rig.camera
	var fj: Control = hud.fire_button
	fj.size = Vector2(120, 120)
	fj.call("_update_geometry")
	var center := fj.size * 0.5

	# Activate FireJoystick
	var down := InputEventScreenTouch.new()
	down.index = 1
	down.pressed = true
	down.position = center
	fj._gui_input(down)

	# 1. Drag UP -> pitch increases (looks up), controlled rate (does not whip to +65 deg in 0.2s)
	var start_pitch := cam_rig._pitch
	var drag_up := InputEventScreenDrag.new()
	drag_up.index = 1
	drag_up.position = center + Vector2(0, -48)
	fj._gui_input(drag_up)
	for _i in 4:
		fj._process(0.05)
		cam_rig._process(0.05)
	_assert(cam_rig._pitch > start_pitch, "Upward FireJoystick drag pitches camera up")
	_assert(cam_rig._pitch < deg_to_rad(30.0), "Upward FireJoystick drag does not whip straight into sky (pitch=%.2f deg)" % rad_to_deg(cam_rig._pitch))

	# 2. Drag DOWN -> pitch decreases
	var up_pitch := cam_rig._pitch
	var drag_down := InputEventScreenDrag.new()
	drag_down.index = 1
	drag_down.position = center + Vector2(0, 48)
	fj._gui_input(drag_down)
	for _i in 8:
		fj._process(0.05)
		cam_rig._process(0.05)
	_assert(cam_rig._pitch < up_pitch, "Downward FireJoystick drag pitches camera down")

	# 3. Drag RIGHT -> yaw decreases (turns right); Drag LEFT -> yaw increases (turns left)
	var start_yaw := cam_rig._yaw
	var drag_right := InputEventScreenDrag.new()
	drag_right.index = 1
	drag_right.position = center + Vector2(48, 0)
	fj._gui_input(drag_right)
	for _i in 6:
		fj._process(0.05)
		cam_rig._process(0.05)
	_assert(cam_rig._yaw < start_yaw, "Rightward FireJoystick drag turns camera right")

	var right_yaw := cam_rig._yaw
	var drag_left := InputEventScreenDrag.new()
	drag_left.index = 1
	drag_left.position = center + Vector2(-48, 0)
	fj._gui_input(drag_left)
	for _i in 12:
		fj._process(0.05)
		cam_rig._process(0.05)
	_assert(cam_rig._yaw > right_yaw, "Leftward FireJoystick drag turns camera left")

	# 4. Verify muzzle ray converges to camera aim_point (parallax compensated)
	var shot_ray := player.compute_aim_shot_ray()
	var origin: Vector3 = shot_ray["origin"]
	var dir: Vector3 = shot_ray["direction"]
	var aim_pt: Vector3 = shot_ray["aim_point"]
	var expected_dir := (aim_pt - origin).normalized()
	_assert(dir.dot(expected_dir) > 0.999, "Muzzle shot direction matches muzzle->aim_point (dot=%.4f)" % dir.dot(expected_dir))
	_assert(dir.dot(-cam.global_transform.basis.z) > 0.95, "Shot direction aligns with camera forward")

	var up := InputEventScreenTouch.new()
	up.index = 1
	up.pressed = false
	up.position = center
	fj._gui_input(up)
	player.queue_free()
	hud.queue_free()
	InputManager.reset_inputs()


func _test_obstacle_behind_muzzle_and_enemy_hit() -> void:
	# Place a wall BEHIND player (between camera at +4.2z and player at 0z)
	var back_wall := StaticBody3D.new()
	back_wall.collision_layer = 1
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 4, 0.5)
	col.shape = box
	back_wall.add_child(col)
	back_wall.position = Vector3(0, 1.5, 2.2)
	add_child(back_wall)

	# Place an elevated enemy target ahead at (0, 2.4, -18)
	var enemy := CharacterBody3D.new()
	enemy.collision_layer = 2
	var ecol := CollisionShape3D.new()
	var ecap := CapsuleShape3D.new()
	ecap.radius = 0.45
	ecap.height = 1.8
	ecol.shape = ecap
	ecol.position = Vector3(0, 0.9, 0)
	enemy.add_child(ecol)
	var ehp := HealthComponent.new()
	ehp.name = "HealthComponent"
	enemy.add_child(ehp)
	enemy.position = Vector3(0, 1.6, -18.0)
	add_child(enemy)

	var player_scene := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	add_child(player)
	player.global_position = Vector3.ZERO
	player.apply_spawn_orientation(0.0)
	await get_tree().physics_frame
	await get_tree().process_frame

	# Point camera directly at the elevated enemy chest (0, 2.6, -18)
	var cam_rig := player.camera_rig
	var cam := cam_rig.camera
	var to_enemy := (Vector3(0, 2.6, -18.0) - cam.global_position).normalized()
	cam_rig._yaw = atan2(-to_enemy.x, -to_enemy.z)
	cam_rig._pitch = asin(clampf(to_enemy.y, -0.7, 0.7))
	cam_rig._process(0.016)
	await get_tree().physics_frame

	var shot_ray := player.compute_aim_shot_ray()
	var dir: Vector3 = shot_ray["direction"]
	var origin: Vector3 = shot_ray["origin"]
	_assert(dir.z < -0.5, "Wall behind player must NOT invert shot direction (dir=%s)" % dir)

	var start_hp := ehp.current_health
	var hits := CombatResolver.resolve_shot(get_world_3d(), player, 1, origin, dir, 100.0, 25.0, 1, 0.0)
	_assert(hits.size() == 1 and bool(hits[0]["hit_actor"]), "Elevated crosshair shot hits enemy actor")
	_assert(ehp.current_health < start_hp, "Enemy takes authoritative damage on crosshair hit")

	player.queue_free()
	enemy.queue_free()
	back_wall.queue_free()
	InputManager.reset_inputs()
