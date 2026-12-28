extends Node
## Automated regression suite for joystick, touch fire isolation, pause/resume, health, death, and respawn.

func _ready() -> void:
	var errors: Array[String] = []

	# 1. Joystick direction mapping & release stop
	InputManager.reset_inputs()
	InputManager.set_touch_move(Vector2(0.0, -1.0))
	if not InputManager.get_move_vector().is_equal_approx(Vector2(0.0, -1.0)):
		errors.append("Joystick forward vector mismatch.")
	InputManager.set_touch_move(Vector2(0.7, -0.7).normalized())
	if InputManager.get_move_vector().length() < 0.9:
		errors.append("Joystick diagonal vector lost magnitude.")
	InputManager.set_touch_move(Vector2.ZERO)
	if InputManager.get_move_vector() != Vector2.ZERO:
		errors.append("Releasing joystick did not zero movement vector.")

	# 2. Emulated touch-mouse event must NEVER fire
	var emu_mb := InputEventMouseButton.new()
	emu_mb.button_index = MOUSE_BUTTON_LEFT
	emu_mb.pressed = true
	emu_mb.device = InputEvent.DEVICE_ID_EMULATION
	InputManager._unhandled_input(emu_mb)
	if InputManager.is_fire_held():
		errors.append("Emulated touch mouse event triggered firing!")

	# 3. AIM does not trigger firing; FIRE button does
	InputManager.set_touch_aim(true)
	if InputManager.is_fire_held() or not InputManager.is_aim_held():
		errors.append("AIM state polluted FIRE state.")
	InputManager.set_touch_fire(true)
	if not InputManager.is_fire_held():
		errors.append("FIRE button did not activate firing.")
	InputManager.set_touch_fire(false)
	if InputManager.is_fire_held():
		errors.append("Releasing FIRE button did not stop firing.")
	InputManager.reset_inputs()

	# 4. Instantiate DUSTYARD + Player + TouchHUD to test Pause/Resume, Health, Death, and Respawn
	var dustyard_packed := ResourceLoader.load("res://scenes/maps/dustyard/dustyard.tscn") as PackedScene
	var dustyard := dustyard_packed.instantiate()
	GameStateManager.is_dedicated_server = false
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	add_child(dustyard)
	await get_tree().process_frame

	var hud := dustyard.get_node_or_null("TouchHUD") as TouchHUD
	var player := PlayerManager.get_local_player() as PlayerController
	if hud == null or player == null:
		errors.append("Failed to bind TouchHUD or local Player in DUSTYARD.")
	else:
		# Pause / Resume test
		hud._on_pause_pressed()
		if not get_tree().paused or not hud.pause_overlay.visible:
			errors.append("PAUSE did not freeze tree and show PauseOverlay.")
		hud._on_resume_pressed()
		if get_tree().paused or hud.pause_overlay.visible:
			errors.append("RESUME did not unfreeze tree and hide PauseOverlay.")

		# Health, Death & Respawn test (200 HP)
		player.health_component.take_damage(25.0, 100)
		if not is_equal_approx(player.health_component.current_health, 175.0):
			errors.append("Player health did not decrease to 175.")
		player.health_component.take_damage(175.0, 100)
		if not player.health_component.is_dead or not hud.death_overlay.visible:
			errors.append("Death did not trigger at 0 HP or DeathOverlay hidden.")

		# Trigger respawn directly and verify 200 HP, visibility, protection, and valid SpawnPoint
		player._respawn()
		if player.health_component.is_dead or not is_equal_approx(player.health_component.current_health, 200.0):
			errors.append("Respawn did not restore 200 HP and alive state.")
		if not player.visual_root.visible or hud.death_overlay.visible:
			errors.append("Respawn left visual hidden or DeathOverlay visible.")
		if not player.health_component.is_protected():
			errors.append("Respawn protection timer was not activated.")
		player.health_component.take_damage(20.0, 100)
		if not is_equal_approx(player.health_component.current_health, 200.0):
			errors.append("Respawn protection failed to block immediate damage.")

	# MainMenu scene load check
	var menu_packed := ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	if menu_packed == null:
		errors.append("Failed to load main_menu.tscn.")
	else:
		var menu_inst := menu_packed.instantiate()
		menu_inst.free()

	remove_child(dustyard)
	dustyard.free()

	if errors.is_empty():
		print("[GameplayRegressionTest] ALL 11 REGRESSION CHECKS PASSED.")
		get_tree().quit(0)
	else:
		for e in errors:
			push_error("[GameplayRegressionTest] " + e)
		get_tree().quit(1)
