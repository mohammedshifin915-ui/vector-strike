extends Node

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/touch_hud.tscn")
const HudLayoutManagerScript := preload("res://scripts/ui/hud_layout_manager.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase54Test] Starting Phase 5.4 HUD, Custom Controls & Crouch/Prone suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase54Test] ALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase54Test] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	GameStateManager.is_dedicated_server = false
	HudLayoutManagerScript.reset_layout()

	# 1. Spawn player + ground floor
	var floor_body := StaticBody3D.new()
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30, 1, 30)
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

	# 2. Icon-based HUD verification (no text labels on primary gameplay buttons)
	_assert(hud.fire_button.icon != null and hud.fire_button.text.is_empty(), "FireButton must be icon-based")
	_assert(hud.crouch_button.icon != null and hud.crouch_button.text.is_empty(), "CrouchButton must be icon-based")
	_assert(hud.prone_button.icon != null and hud.prone_button.text.is_empty(), "ProneButton must be icon-based")
	_assert(hud.stand_button.icon != null and hud.stand_button.text.is_empty(), "StandButton must be icon-based")
	_assert(hud.pause_button.icon != null and hud.pause_button.text.is_empty(), "PauseButton must be icon-based")
	_assert(hud.match_timer_label != null and hud.score_label != null, "MatchTimerLabel and ScoreLabel must exist")

	# 3. HUD Layout Editor: drag, clamp, size, opacity, save & restore
	hud.open_hud_editor()
	await get_tree().process_frame
	_assert(hud.hud_editor_overlay.visible, "HUD editor overlay must be visible")
	_assert(hud.editor_handles.get_child_count() == HudLayoutManagerScript.CONTROL_IDS.size(), "Editor must create handles for all 9 controls")

	hud._select_editor_control("fire")
	hud._on_scale_slider_changed(1.30)
	hud._on_opacity_slider_changed(0.55)
	var clamped := HudLayoutManagerScript.clamp_normalized_pos(2.0, 2.0, Vector2(116, 116), Vector2(1280, 720))
	_assert(clamped.x < 1.0 and clamped.y < 1.0, "Normalized pos must clamp inside viewport bounds")
	var entry: Dictionary = hud._layout_data["fire"]
	entry["nx"] = clamped.x
	entry["ny"] = clamped.y
	hud._layout_data["fire"] = entry
	hud._on_editor_save_pressed()

	var reloaded := HudLayoutManagerScript.load_layout()
	_assert(is_equal_approx(float(reloaded["fire"]["scale"]), 1.30), "Saved button scale must persist")
	_assert(is_equal_approx(float(reloaded["fire"]["opacity"]), 0.55), "Saved button opacity must persist")
	_assert(is_equal_approx(float(reloaded["fire"]["nx"]), clamped.x), "Saved button nx must persist")
	HudLayoutManagerScript.reset_layout()

	# 4. Crouch & Stand transitions
	_assert(p.request_posture(PlayerController.Posture.CROUCHING), "Should enter CROUCHING")
	_assert(p.current_posture == PlayerController.Posture.CROUCHING, "Posture must be CROUCHING")
	_assert(is_equal_approx((p.collision_shape.shape as CapsuleShape3D).height, 1.15), "Crouch capsule height must be 1.15")
	_assert(hud.stand_button.visible, "StandButton must be visible while crouched")

	_assert(p.request_posture(PlayerController.Posture.STANDING), "Should return to STANDING when clear")
	_assert(is_equal_approx((p.collision_shape.shape as CapsuleShape3D).height, 1.8), "Standing capsule height must be 1.8")

	# 5. Prone & Ceiling clearance check
	_assert(p.request_posture(PlayerController.Posture.PRONE), "Should enter PRONE")
	_assert(is_equal_approx((p.collision_shape.shape as CapsuleShape3D).height, 0.78), "Prone capsule height must be 0.78")

	var ceiling := StaticBody3D.new()
	var ceil_col := CollisionShape3D.new()
	var ceil_box := BoxShape3D.new()
	ceil_box.size = Vector3(4, 0.4, 4)
	ceil_col.shape = ceil_box
	ceiling.position = Vector3(0, 1.35, 0)
	ceiling.add_child(ceil_col)
	add_child(ceiling)
	await get_tree().physics_frame
	await get_tree().physics_frame

	_assert(not p.request_posture(PlayerController.Posture.STANDING), "Must NOT stand up under low ceiling")
	_assert(p.current_posture == PlayerController.Posture.PRONE, "Posture must stay PRONE when blocked")
	ceiling.queue_free()

	# 6. Multiplayer posture sync
	p.peer_id = 0
	p.rpc_sync_state(p.global_position, Vector3.ZERO, 0.0, true, false, PlayerController.Posture.CROUCHING)
	_assert(p._net_posture == PlayerController.Posture.CROUCHING, "rpc_sync_state must sync posture")

	# 7. Cleanup
	hud.queue_free()
	p.queue_free()
	floor_body.queue_free()
	await get_tree().process_frame
