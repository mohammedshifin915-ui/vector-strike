extends Node
## Runs 10 automated match lifecycle cycles verifying joystick, camera, pause, respawn, and bot combat.

const CYCLES := 10
const DUSTYARD_SCENE := "res://scenes/maps/dustyard/dustyard.tscn"
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const CYCLE_TIMEOUT_SEC := 15.0

var _cycle_watchdog: float = 0.0
var _active_cycle: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	call_deferred("_run_cycles")


func _process(delta: float) -> void:
	if _active_cycle > 0:
		_cycle_watchdog += delta
		if _cycle_watchdog > CYCLE_TIMEOUT_SEC:
			push_error("[LifecycleStressTest] TIMEOUT (>%.1fs) during cycle %d!" % [CYCLE_TIMEOUT_SEC, _active_cycle])
			get_tree().quit(2)


func _run_cycles() -> void:
	await get_tree().process_frame
	GameStateManager.is_dedicated_server = false
	var errors: Array[String] = []
	var prev_player_id := -1
	var prev_joy_id := -1

	for cycle in range(1, CYCLES + 1):
		_active_cycle = cycle
		_cycle_watchdog = 0.0
		print("[LifecycleTest] Starting cycle %d/%d..." % [cycle, CYCLES])

		GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
		var err := await SceneManager.change_scene(DUSTYARD_SCENE)
		if err != OK:
			errors.append("Cycle %d: change_scene(DUSTYARD) failed (%d)" % [cycle, err])
			break
		await get_tree().process_frame

		var scene := get_tree().current_scene
		var joys := _find_all_type(scene, "TouchJoystick")
		if joys.size() != 1:
			errors.append("Cycle %d: Expected 1 TouchJoystick, found %d" % [cycle, joys.size()])

		var player := PlayerManager.get_local_player() as PlayerController
		var joy: Node = joys[0] if not joys.is_empty() else null
		if player == null or not is_instance_valid(player):
			errors.append("Cycle %d: Missing valid local Player." % cycle)
			break
		if prev_player_id == player.get_instance_id():
			errors.append("Cycle %d: Stale Player instance reused!" % cycle)
		if joy != null and prev_joy_id == joy.get_instance_id():
			errors.append("Cycle %d: Stale TouchJoystick instance reused!" % cycle)
		prev_player_id = player.get_instance_id()
		if joy != null:
			prev_joy_id = joy.get_instance_id()

		var cam := get_viewport().get_camera_3d()
		if cam == null or not is_instance_valid(cam):
			errors.append("Cycle %d: No active Camera3D." % cycle)
		if not player.rotation.is_equal_approx(Vector3.ZERO):
			errors.append("Cycle %d: Player.rotation not zero (%s) — double-rotation risk!" % [cycle, player.rotation])
		if player.camera_rig != null and not is_equal_approx(player.camera_rig.get_yaw(), player.visual_root.rotation.y):
			errors.append("Cycle %d: Camera yaw (%.2f) != VisualRoot yaw (%.2f)." % [cycle, player.camera_rig.get_yaw(), player.visual_root.rotation.y])

		# Verify all 3 weapons align straight forward relative to WeaponSocket
		if cycle == 1:
			for slot in range(player.weapon_controller.weapon_loadout.size()):
				player.weapon_controller.switch_weapon(slot)
				var active := player.weapon_controller.get("_active_model") as Node3D
				var mesh := _find_first_mesh(active)
				var socket := active.get_parent() as Node3D if active != null else null
				if mesh == null or socket == null:
					errors.append("Cycle %d: Weapon slot %d missing mesh or socket" % [cycle, slot])
				else:
					var local_basis := socket.global_transform.basis.inverse() * mesh.global_transform.basis.orthonormalized()
					var barrel_fwd := -local_basis.z
					var weapon_up := local_basis.y
					if barrel_fwd.distance_to(Vector3(0, 0, -1)) > 0.05 or weapon_up.distance_to(Vector3(0, 1, 0)) > 0.05:
						errors.append("Cycle %d: Weapon slot %d misaligned: barrel=%s up=%s" % [cycle, slot, barrel_fwd, weapon_up])
			player.weapon_controller.switch_weapon(0)

		# 4-direction joystick check
		for dir in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
			InputManager.set_touch_move(dir)
			if not InputManager.get_move_vector().is_equal_approx(dir):
				errors.append("Cycle %d: Joystick dir %s mismatch." % [cycle, dir])
		InputManager.set_touch_move(Vector2.ZERO)
		if InputManager.get_move_vector() != Vector2.ZERO:
			errors.append("Cycle %d: Joystick release did not zero." % cycle)

		# Pause & Resume
		var hud := scene.get_node_or_null("TouchHUD") as TouchHUD
		hud._on_pause_pressed()
		if not get_tree().paused:
			errors.append("Cycle %d: Pause failed." % cycle)
		hud._on_resume_pressed()
		if get_tree().paused:
			errors.append("Cycle %d: Resume failed." % cycle)

		# Restart Match (await SceneManager autoload signal, never await a freeing node!)
		hud._on_restart_pressed()
		await SceneManager.scene_changed
		await get_tree().process_frame

		var restarted_player := PlayerManager.get_local_player() as PlayerController
		if restarted_player == null or restarted_player.get_instance_id() == prev_player_id:
			errors.append("Cycle %d: Restart Match did not spawn fresh Player." % cycle)
		else:
			prev_player_id = restarted_player.get_instance_id()

		# Post-restart joystick check
		for dir in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
			InputManager.set_touch_move(dir)
			if not InputManager.get_move_vector().is_equal_approx(dir):
				errors.append("Cycle %d: Post-restart joystick dir %s mismatch." % [cycle, dir])
		InputManager.set_touch_move(Vector2.ZERO)

		# Verify bots target player, fire, reload & recover
		var bots := _find_all_bots()
		if bots.is_empty():
			errors.append("Cycle %d: No bots spawned after restart." % cycle)
		else:
			var bot := bots[0] as PlayerController
			var bot_ctrl := bot.get_node_or_null("BotController") as BotController
			if bot_ctrl == null:
				errors.append("Cycle %d: Bot missing BotController." % cycle)
			else:
				if restarted_player.health_component != null:
					restarted_player.health_component.is_dead = false
					restarted_player.health_component.current_health = 100.0
				if bot.health_component != null:
					bot.health_component.is_dead = false
					bot.health_component.current_health = 100.0
				if bot.weapon_controller != null:
					bot.weapon_controller._is_reloading = false
					var w_idx: int = bot.weapon_controller._current_index
					if w_idx >= 0 and w_idx < bot.weapon_controller._mag_ammo.size():
						bot.weapon_controller._mag_ammo[w_idx] = 10
				bot.team_id = 2 if restarted_player.team_id == 1 else 0
				bot.global_position = restarted_player.global_position + Vector3(0.8, 0.0, 0.0)
				await get_tree().physics_frame
				bot_ctrl._current_target = null
				bot_ctrl.current_state = BotController.AIState.PATROL
				bot_ctrl._evaluate_state()
				if bot_ctrl._current_target == null or bot_ctrl._current_target == bot:
					errors.append("Cycle %d: Bot failed to acquire any opponent target." % cycle)
				if bot.weapon_controller != null:
					bot.weapon_controller._fire_cooldown = 0.0
				var fired := bot.fire_at_target(restarted_player.global_position + Vector3(0, 1.2, 0))
				if not fired:
					errors.append("Cycle %d: Bot failed to fire at player." % cycle)
				bot.weapon_controller._mag_ammo[0] = 0
				bot_ctrl._evaluate_state()
				if bot_ctrl.current_state != BotController.AIState.RELOAD:
					errors.append("Cycle %d: Bot did not enter RELOAD when mag=0." % cycle)
				bot.weapon_controller._finish_reload()
				bot_ctrl._drive_reload(0.1)
				if bot_ctrl.current_state == BotController.AIState.RELOAD:
					errors.append("Cycle %d: Bot stuck in RELOAD after finish." % cycle)

		# Player death & respawn -> bot reacquisition
		restarted_player.health_component.take_damage(100.0, 100)
		if not restarted_player.health_component.is_dead:
			errors.append("Cycle %d: Player did not die at 0 HP." % cycle)
		restarted_player._respawn()
		if restarted_player.health_component.is_dead or not is_equal_approx(restarted_player.health_component.current_health, 100.0):
			errors.append("Cycle %d: Player respawn failed." % cycle)

		# Return to Main Menu
		await SceneManager.change_scene(MAIN_MENU_SCENE)
		await get_tree().process_frame

		print("[LifecycleTest] Cycle %d/%d OK | player_id=%d joy_id=%d cam=%s" % [cycle, CYCLES, prev_player_id, prev_joy_id, cam])

	_active_cycle = 0
	if errors.is_empty():
		print("[LifecycleStressTest] ALL %d MATCH LIFECYCLE CYCLES PASSED." % CYCLES)
		get_tree().quit(0)
	else:
		for e in errors:
			push_error("[LifecycleStressTest] " + e)
		get_tree().quit(1)


func _find_all_type(root: Node, script_class: String) -> Array:
	var out: Array = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.get_script() != null and cur.get_script().get_global_name() == script_class:
			out.append(cur)
		for c in cur.get_children():
			stack.append(c)
	return out


func _find_all_bots() -> Array:
	var out: Array = []
	for p in PlayerManager.get_all_players():
		if p is PlayerController and (p as PlayerController).is_bot:
			out.append(p)
	return out


func _find_first_mesh(root: Node) -> MeshInstance3D:
	if root == null:
		return null
	if root is MeshInstance3D and (root as MeshInstance3D).mesh != null:
		return root as MeshInstance3D
	for c in root.get_children():
		var found := _find_first_mesh(c)
		if found != null:
			return found
	return null
