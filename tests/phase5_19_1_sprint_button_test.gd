extends Node
## Phase 5.19.1 automated test suite for Tactical Sprint Button integration.

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_19_1Test] FAIL: %s" % label)


func _ready() -> void:
	GameStateManager.is_dedicated_server = false
	InputManager.reset_inputs()

	await _test_hud_layout_and_non_overlap()
	await _test_sprint_movement_and_interruptions()
	await _test_enet_sprint_sync()

	InputManager.reset_inputs()
	print("[Phase5_19_1Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_hud_layout_and_non_overlap() -> void:
	var hud: TouchHUD = (load("res://scenes/ui/touch_hud.tscn") as PackedScene).instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame

	_check(hud.sprint_button != null, "SprintButton exists in TouchHUD")
	_check(hud.sprint_button.icon != null and hud.sprint_button.icon.resource_path.ends_with("icon_sprint.png"), "SprintButton uses icon_sprint.png")

	# Protected controls unchanged
	_check(HudLayoutManager.DEFAULT_LAYOUT["joystick"]["nx"] == 0.16 and HudLayoutManager.DEFAULT_LAYOUT["joystick"]["ny"] == 0.72, "Joystick default position untouched")
	_check(HudLayoutManager.DEFAULT_LAYOUT["fire"]["nx"] == 0.88 and HudLayoutManager.DEFAULT_LAYOUT["fire"]["ny"] == 0.74, "Fire button default position untouched")
	_check(hud.BASE_SIZES["joystick"] == Vector2(180, 180) and hud.BASE_SIZES["fire"] == Vector2(116, 116), "Joystick & Fire base sizes untouched")

	# Check zero overlap with all visible HUD buttons across 16:9, 19.5:9, 20:9
	var layout := HudLayoutManager.get_default_layout()
	var cmap := hud._get_control_map()
	for vp: Vector2 in [Vector2(1280, 720), Vector2(1560, 720), Vector2(1600, 720)]:
		for cid: String in HudLayoutManager.CONTROL_IDS:
			HudLayoutManager.apply_to_control(cmap[cid] as Control, hud.BASE_SIZES[cid], layout[cid], vp)
		var s_rect := Rect2(hud.sprint_button.position, hud.sprint_button.size)
		for other_id: String in ["joystick", "fire", "aim", "reload", "jump", "crouch", "prone", "stand", "switch", "medkit"]:
			var oc := cmap[other_id] as Control
			var o_rect := Rect2(oc.position, oc.size)
			_check(not s_rect.intersects(o_rect), "SprintButton does not overlap %s at %s" % [other_id, str(vp)])

	hud.queue_free()
	await get_tree().process_frame


func _test_sprint_movement_and_interruptions() -> void:
	GameStateManager.set_match_settings({"game_mode": NetworkProtocol.GameMode.DEATHMATCH, "bot_count": 2, "duration_sec": 60.0, "kill_limit": 5})
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	var arena: ArenaMap = (load("res://scenes/maps/dustyard/dustyard.tscn") as PackedScene).instantiate() as ArenaMap
	add_child(arena)
	for _i in range(6):
		await get_tree().physics_frame

	var p := PlayerManager.get_local_player() as PlayerController
	_check(p != null, "Local player spawned in Dustyard with offline bots")
	if p == null:
		arena.queue_free()
		return

	# Normal move speed baseline
	InputManager.set_touch_move(Vector2(0.0, -1.0))
	InputManager.set_touch_sprint(false)
	for _i in range(25):
		await get_tree().physics_frame
	var walk_speed := Vector2(p.velocity.x, p.velocity.z).length()
	_check(not p.is_sprinting and walk_speed <= p.move_speed + 0.25, "Normal joystick movement stays within move_speed (%.2f)" % walk_speed)

	# Simultaneous joystick + sprint
	InputManager.set_touch_sprint(true)
	for _i in range(25):
		await get_tree().physics_frame
	var sprint_speed := Vector2(p.velocity.x, p.velocity.z).length()
	_check(p.is_sprinting and sprint_speed > p.move_speed + 1.2, "Joystick + Sprint increases speed (%.2f > %.2f)" % [sprint_speed, p.move_speed])

	# Sprint + Aiming interrupts sprint
	InputManager.set_touch_aim(true)
	await get_tree().physics_frame
	_check(not p.is_sprinting, "Aiming interrupts sprint cleanly")
	InputManager.set_touch_aim(false)
	await get_tree().physics_frame
	_check(p.is_sprinting, "Releasing aim while holding sprint resumes sprint")

	# Sprint + Firing interrupts sprint
	InputManager.set_touch_fire(true)
	await get_tree().physics_frame
	_check(not p.is_sprinting, "Firing interrupts sprint cleanly")
	InputManager.set_touch_fire(false)

	# Crouch disables sprint
	p.request_posture(PlayerController.Posture.CROUCHING, true)
	await get_tree().physics_frame
	_check(not p.is_sprinting, "Crouching deactivates sprint")
	p.request_posture(PlayerController.Posture.STANDING, true)

	# Release / focus-loss safety
	InputManager.reset_inputs()
	await get_tree().physics_frame
	_check(not InputManager.is_sprint_held() and not p.is_sprinting, "reset_inputs prevents stuck sprint state")

	arena.queue_free()
	await get_tree().process_frame


func _test_enet_sprint_sync() -> void:
	var pc := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as PlayerController
	pc.peer_id = 0
	add_child(pc)
	await get_tree().process_frame
	pc.rpc_sync_state(Vector3(1.0, 0.5, 2.0), Vector3(0.0, 0.0, -9.5), 0.25, true, false, 0, true)
	_check(pc._net_is_sprinting == true, "rpc_sync_state updates _net_is_sprinting=true")
	pc.rpc_sync_state(Vector3(1.0, 0.5, 2.0), Vector3.ZERO, 0.25, true, false, 0, false)
	_check(pc._net_is_sprinting == false, "rpc_sync_state updates _net_is_sprinting=false")
	pc.queue_free()
	await get_tree().process_frame
