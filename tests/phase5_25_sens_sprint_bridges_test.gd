extends Node

const SettingsScene := preload("res://scenes/ui/settings_menu.tscn")
const TouchHudScene := preload("res://scenes/ui/touch_hud.tscn")
const PlayerScene := preload("res://scenes/player/player.tscn")
const JungleScene := preload("res://scenes/maps/jungle_ruins/jungle_ruins.tscn")
const WeaponRegistryScript := preload("res://scripts/weapons/weapon_registry.gd")

var _failures: Array[String] = []
var _prev_dedicated: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: %s" % msg)


func _ready() -> void:
	_prev_dedicated = GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	call_deferred("_run_all")


func _run_all() -> void:
	await _test_sensitivity_settings_and_camera()
	await _test_sprint_toggle_and_hold()
	await _test_jungle_bridges()

	ConfigManager.reset_to_defaults()
	InputManager.reset_inputs()
	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_25_SENS_SPRINT_BRIDGES_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_25_SENS_SPRINT_BRIDGES_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_sensitivity_settings_and_camera() -> void:
	ConfigManager.reset_to_defaults()
	_assert(is_equal_approx(float(ConfigManager.get_value("controls", "camera_sensitivity", 0.0)), 1.0), "Default camera_sensitivity must be 1.0")
	_assert(is_equal_approx(float(ConfigManager.get_value("controls", "aim_sensitivity", 0.0)), 0.85), "Default aim_sensitivity must be 0.85")
	_assert(str(ConfigManager.get_value("controls", "sprint_mode", "")) == "toggle", "Default sprint_mode must be toggle")

	var sm := SettingsScene.instantiate() as Control
	add_child(sm)
	await get_tree().process_frame

	sm.call("_on_sens_preset_selected", 2) # High
	_assert(str(ConfigManager.get_value("controls", "sensitivity_preset", "")) == "high", "Preset should switch to high")
	_assert(is_equal_approx(float(ConfigManager.get_value("controls", "camera_sensitivity", 0.0)), 1.50), "High preset camera_sensitivity must be 1.50")

	sm.call("_on_sens_slider_changed", 2.0, "camera_sens_horizontal")
	_assert(str(ConfigManager.get_value("controls", "sensitivity_preset", "")) == "custom", "Slider edit must switch preset to custom")
	ConfigManager.load_config()
	_assert(is_equal_approx(float(ConfigManager.get_value("controls", "camera_sens_horizontal", 0.0)), 2.0), "Custom sensitivity must persist")

	# Verify actual ThirdPersonCamera response changes with sensitivity
	var floor_body := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(80.0, 1.0, 80.0)
	fcs.shape = fbox
	fcs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(fcs)
	add_child(floor_body)
	var p := PlayerScene.instantiate() as PlayerController
	p.peer_id = 1
	add_child(p)
	p.global_position = Vector3(0.0, 0.05, 0.0)
	await get_tree().process_frame
	var cam := p.camera_rig
	_assert(cam != null, "Player missing CameraRig")
	if cam != null:
		cam.set_yaw_and_snap(0.0)
		InputManager.set_touch_aim(false)
		ConfigManager.set_value("controls", "camera_sensitivity", 1.0, false)
		ConfigManager.set_value("controls", "camera_sens_horizontal", 1.0, false)
		InputManager.add_touch_look_delta(Vector2(100.0, 0.0))
		cam._process(0.016)
		var yaw_1x := absf(cam.get_yaw())

		cam.set_yaw_and_snap(0.0)
		ConfigManager.set_value("controls", "camera_sens_horizontal", 2.0, false)
		InputManager.add_touch_look_delta(Vector2(100.0, 0.0))
		cam._process(0.016)
		var yaw_2x := absf(cam.get_yaw())
		_assert(yaw_2x > yaw_1x * 1.8, "Horizontal sensitivity did not scale camera yaw (1x=%.4f, 2x=%.4f)" % [yaw_1x, yaw_2x])

		# ADS + Scope sensitivity check
		p.weapon_controller.apply_loot_item("sniper_vanguard", 5, 15)
		cam.set_yaw_and_snap(0.0)
		InputManager.set_touch_aim(true)
		ConfigManager.set_value("controls", "camera_sens_horizontal", 1.0, false)
		ConfigManager.set_value("controls", "scope_sensitivity", 0.4, false)
		InputManager.add_touch_look_delta(Vector2(100.0, 0.0))
		cam._process(0.016)
		var yaw_scoped := absf(cam.get_yaw())
		_assert(yaw_scoped < yaw_1x * 0.5, "ADS/Scope sensitivity did not slow scoped camera (normal=%.4f, scoped=%.4f)" % [yaw_1x, yaw_scoped])

	sm.call("_on_reset_sensitivity_pressed")
	_assert(str(ConfigManager.get_value("controls", "sensitivity_preset", "")) == "medium", "Reset sensitivity must restore medium preset")
	_assert(is_equal_approx(float(ConfigManager.get_value("controls", "camera_sens_horizontal", 0.0)), 1.0), "Reset sensitivity must restore horizontal=1.0")

	p.queue_free()
	sm.queue_free()
	await get_tree().process_frame


func _test_sprint_toggle_and_hold() -> void:
	InputManager.reset_inputs()
	var floor_body := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(80.0, 1.0, 80.0)
	fcs.shape = fbox
	fcs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(fcs)
	add_child(floor_body)
	var p := PlayerScene.instantiate() as PlayerController
	p.peer_id = 1
	add_child(p)
	p.global_position = Vector3(0.0, 0.05, 0.0)
	var hud := TouchHudScene.instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame
	hud.call("_bind_player", p)
	await get_tree().process_frame

	# 1. Toggle AUTO-RUN mode: tap Sprint WITHOUT joystick input -> player moves forward continuously
	ConfigManager.set_value("controls", "sprint_mode", "toggle", false)
	InputManager.set_touch_move(Vector2.ZERO)
	var start_pos := p.global_position
	hud.call("_on_sprint_button_down")
	hud.call("_on_sprint_button_up")
	for _i in range(20):
		await get_tree().physics_frame
	_assert(InputManager.is_sprint_held() and p.is_sprinting, "Auto-run should activate without joystick input")
	_assert(p.global_position.distance_to(start_pos) > 0.5, "Auto-run must move player forward without joystick input")

	# Move joystick to steer direction -> releasing joystick must NOT stop auto-run
	InputManager.set_touch_move(Vector2(1.0, 0.0))
	for _i in range(6):
		await get_tree().physics_frame
	_assert(p.is_sprinting and p.velocity.x > 1.0, "Joystick must steer direction while auto-running")
	InputManager.set_touch_move(Vector2.ZERO)
	for _i in range(6):
		await get_tree().physics_frame
	_assert(InputManager.is_sprint_held() and p.is_sprinting, "Releasing joystick must NOT stop auto-run")

	# Tap again -> disables auto-run
	hud.call("_on_sprint_button_down")
	hud.call("_on_sprint_button_up")
	await get_tree().physics_frame
	_assert(not InputManager.is_sprint_held() and not p.is_sprinting, "Second tap must deactivate auto-run")

	# Crouch/prone/death compatibility
	hud.call("_on_sprint_button_down")
	hud.call("_on_sprint_button_up")
	await get_tree().physics_frame
	p.request_posture(PlayerController.Posture.CROUCHING, true)
	await get_tree().process_frame
	await get_tree().physics_frame
	_assert(not InputManager.is_sprint_held() and not p.is_sprinting, "Crouching must cancel auto-run")
	p.request_posture(PlayerController.Posture.STANDING, true)

	hud.call("_on_sprint_button_down")
	hud.call("_on_sprint_button_up")
	await get_tree().physics_frame
	p.request_posture(PlayerController.Posture.PRONE, true)
	await get_tree().process_frame
	await get_tree().physics_frame
	_assert(not InputManager.is_sprint_held() and not p.is_sprinting, "Prone must cancel auto-run")
	p.request_posture(PlayerController.Posture.STANDING, true)

	# 2. Hold mode
	ConfigManager.set_value("controls", "sprint_mode", "hold", false)
	InputManager.set_touch_move(Vector2(0.0, -1.0))
	hud.call("_on_sprint_button_down")
	await get_tree().physics_frame
	_assert(p.is_sprinting, "Hold sprint should activate on button_down")
	hud.call("_on_sprint_button_up")
	await get_tree().physics_frame
	_assert(not p.is_sprinting, "Hold sprint should deactivate on button_up")
	InputManager.set_touch_move(Vector2.ZERO)

	# 3. Multiplayer sync state
	p.peer_id = 0
	p.rpc_sync_state(p.global_position, Vector3.ZERO, 0.0, true, false, PlayerController.Posture.STANDING, true)
	_assert(p._net_is_sprinting, "rpc_sync_state must sync sprint state")

	hud.queue_free()
	p.queue_free()
	floor_body.queue_free()
	await get_tree().process_frame


func _test_jungle_bridges() -> void:
	var map_node := JungleScene.instantiate() as ArenaMap
	map_node.spawn_local_player_on_ready = false
	add_child(map_node)
	await get_tree().process_frame

	var walker := CharacterBody3D.new()
	walker.collision_layer = 2
	walker.collision_mask = 5
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0.0, 0.9, 0.0)
	walker.add_child(cs)
	map_node.add_child(walker)

	for spec: Dictionary in [
		{"name": "WoodenBridgeDeck", "z": 0.0, "min_top": 0.42},
		{"name": "StoneBridgeDeck", "z": -44.0, "min_top": 0.50},
		{"name": "FordCauseway", "z": 44.0, "min_top": 0.22},
	]:
		var bz := float(spec["z"])
		var min_top := float(spec["min_top"])
		var max_y_seen := 0.0
		walker.global_position = Vector3(-42.0, 0.05, bz)
		for _i in range(180):
			walker.velocity = Vector3(7.0, -9.8 * 0.016, 0.0)
			walker.move_and_slide()
			max_y_seen = maxf(max_y_seen, walker.global_position.y)
			await get_tree().physics_frame
		_assert(max_y_seen >= min_top and walker.global_position.x > -24.5, "Failed to walk across %s without jumping (max_y=%.3f, end_x=%.2f)" % [spec["name"], max_y_seen, walker.global_position.x])

	walker.queue_free()
	map_node.queue_free()
	await get_tree().process_frame
