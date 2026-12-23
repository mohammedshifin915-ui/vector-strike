extends Node3D

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_4_4Test] FAIL: " + msg)


func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	await get_tree().process_frame
	await get_tree().process_frame
	await _test_crosshair_detection_assist_and_hit_sync()
	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_4_4Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _spawn_enemy(pos: Vector3, pid: int) -> PlayerController:
	var player_scene := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var bot := player_scene.instantiate() as PlayerController
	bot.peer_id = pid
	bot.is_bot = true
	add_child(bot)
	bot.set_physics_process(false)
	bot.global_position = pos
	return bot


func _test_crosshair_detection_assist_and_hit_sync() -> void:
	InputManager.reset_inputs()
	var hud_scene := ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene
	var hud := hud_scene.instantiate() as TouchHUD
	add_child(hud)

	var player_scene := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	player.peer_id = 1
	add_child(player)
	player.global_position = Vector3.ZERO
	player.apply_spawn_orientation(0.0)
	await get_tree().physics_frame
	await get_tree().process_frame

	# 1. No enemy -> normal white crosshair
	player._update_crosshair_targeting(0.016, false)
	_assert(not player.is_crosshair_on_enemy(), "No enemy under crosshair initially")
	_assert(hud.reticle.modulate.g > 0.85, "Normal crosshair color is white when no enemy targeted")

	# 2. Spawn enemy directly ahead at (0, 0, -20) and aim camera at chest
	var enemy1 := _spawn_enemy(Vector3(0, 0, -20.0), 101)
	await get_tree().physics_frame
	var cam := player.camera_rig.camera
	var to_e1 := (Vector3(0, 1.2, -20.0) - cam.global_position).normalized()
	player.camera_rig._yaw = atan2(-to_e1.x, -to_e1.z)
	player.camera_rig._pitch = asin(clampf(to_e1.y, -0.7, 0.7))
	player.camera_rig._process(0.016)
	await get_tree().physics_frame

	player._update_crosshair_targeting(0.016, false)
	_assert(player.is_crosshair_on_enemy() and player.get_crosshair_target() == enemy1, "Crosshair detects enemy1")
	_assert(hud.reticle.modulate.r > 0.9 and hud.reticle.modulate.g < 0.35, "Crosshair turns RED when enemy detected")

	# 3. Firing hits the exact same enemy detected by the crosshair
	var hp_before := enemy1.health_component.current_health
	var fired := player.fire_from_camera()
	_assert(fired, "fire_from_camera() succeeds on targeted enemy")
	_assert(enemy1.health_component.current_health < hp_before, "Crosshair-detected enemy takes damage from shot")

	# 4. Enemy moves sideways -> aim assist smoothly follows without snapping; sticky target avoids switching to enemy2
	var enemy2 := _spawn_enemy(Vector3(-1.8, 0, -20.0), 102)
	enemy1.global_position = Vector3(1.1, 0, -20.0)
	await get_tree().physics_frame
	var yaw_before_assist := player.camera_rig._yaw
	for _i in 10:
		player._update_crosshair_targeting(0.03, true)
	_assert(player.camera_rig._yaw < yaw_before_assist, "Aim assist smoothly rotates yaw toward moving enemy1")
	_assert(player._assist_target == enemy1, "Sticky target prevents erratic switch to enemy2")

	# 5. Wall between player and enemy blocks crosshair detection, aim assist, and bullets
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcol := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(8, 4, 0.5)
	wcol.shape = wbox
	wall.add_child(wcol)
	wall.position = Vector3(0, 1.5, -10.0)
	add_child(wall)
	await get_tree().physics_frame

	player._update_crosshair_targeting(0.03, true)
	_assert(not player.is_crosshair_on_enemy(), "Wall blocks crosshair enemy detection")
	_assert(hud.reticle.modulate.g > 0.85, "Crosshair returns to normal when wall blocks LOS")
	var hp_blocked := enemy1.health_component.current_health
	player.weapon_controller._fire_cooldown = 0.0
	player.fire_from_camera()
	_assert(is_equal_approx(enemy1.health_component.current_health, hp_blocked), "Wall blocks shot damage")

	wall.queue_free()
	enemy1.queue_free()
	enemy2.queue_free()
	player.queue_free()
	hud.queue_free()
	InputManager.reset_inputs()
