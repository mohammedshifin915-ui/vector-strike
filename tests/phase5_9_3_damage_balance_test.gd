extends Node3D

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_9_3Test] FAIL: " + msg)

func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false

	# Create minimal floor
	var floor_body := StaticBody3D.new()
	var floor_col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	floor_col.shape = box
	floor_col.position = Vector3(0, -0.5, 0)
	floor_body.add_child(floor_col)
	add_child(floor_body)

	var ps := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var host_p := ps.instantiate() as PlayerController
	host_p.peer_id = 1
	host_p.team_id = 0
	host_p.global_position = Vector3(0.0, 0.0, 0.0)
	add_child(host_p)

	var cli_p := ps.instantiate() as PlayerController
	cli_p.peer_id = 2
	cli_p.team_id = 0
	cli_p.global_position = Vector3(6.0, 0.0, 0.0)
	add_child(cli_p)

	await get_tree().physics_frame
	await get_tree().physics_frame
	host_p.health_component.max_health = 500.0
	cli_p.health_component.max_health = 500.0

	# Test each weapon slot in both directions at identical 6m distance & +1.2m hit height
	for slot in [0, 1]: # 0=Assault Rifle (22.0), 1=Pistol (26.0)
		host_p.weapon_controller.switch_weapon(slot)
		cli_p.weapon_controller.switch_weapon(slot)
		var expected_dmg := host_p.weapon_controller.get_current_weapon().damage

		# Host -> Client (1 shot)
		cli_p.health_component.current_health = 500.0
		cli_p.health_component._protection_timer = 0.0
		host_p.weapon_controller._fire_cooldown = 0.0
		var o_h := host_p.global_position + Vector3(0.0, 1.2, 0.0)
		var d_h := ((cli_p.global_position + Vector3(0.0, 1.2, 0.0)) - o_h).normalized()
		var ok_h := host_p.weapon_controller.try_fire(host_p, 1, o_h, d_h)
		_assert(ok_h, "Slot %d Host->Client fire failed" % slot)
		var dmg_h_to_c := 500.0 - cli_p.health_component.current_health

		# Client -> Host (1 shot)
		host_p.health_component.current_health = 500.0
		host_p.health_component._protection_timer = 0.0
		cli_p.weapon_controller._fire_cooldown = 0.0
		var o_c := cli_p.global_position + Vector3(0.0, 1.2, 0.0)
		var d_c := ((host_p.global_position + Vector3(0.0, 1.2, 0.0)) - o_c).normalized()
		var ok_c := cli_p.weapon_controller.try_fire(cli_p, 2, o_c, d_c)
		_assert(ok_c, "Slot %d Client->Host fire failed" % slot)
		var dmg_c_to_h := 500.0 - host_p.health_component.current_health

		print("[Phase5_9_3Test] Slot %d: expected=%.1f Host->Client=%.1f Client->Host=%.1f" % [slot, expected_dmg, dmg_h_to_c, dmg_c_to_h])
		_assert(is_equal_approx(dmg_h_to_c, expected_dmg), "Slot %d Host->Client mismatch" % slot)
		_assert(is_equal_approx(dmg_c_to_h, expected_dmg), "Slot %d Client->Host mismatch" % slot)
		_assert(is_equal_approx(dmg_h_to_c, dmg_c_to_h), "Slot %d asymmetric damage" % slot)

	# Repeated shots (5 shots each direction with Assault Rifle)
	host_p.weapon_controller.switch_weapon(0)
	cli_p.weapon_controller.switch_weapon(0)
	cli_p.health_component.current_health = 500.0
	host_p.health_component.current_health = 500.0
	for _i in range(5):
		host_p.weapon_controller._fire_cooldown = 0.0
		cli_p.weapon_controller._fire_cooldown = 0.0
		host_p.weapon_controller.try_fire(host_p, 1, host_p.global_position + Vector3(0, 1.2, 0), Vector3.RIGHT)
		cli_p.weapon_controller.try_fire(cli_p, 2, cli_p.global_position + Vector3(0, 1.2, 0), Vector3.LEFT)
	var tot_h := 500.0 - cli_p.health_component.current_health
	var tot_c := 500.0 - host_p.health_component.current_health
	print("[Phase5_9_3Test] 5-shot total: Host->Client=%.1f Client->Host=%.1f" % [tot_h, tot_c])
	_assert(is_equal_approx(tot_h, 110.0) and is_equal_approx(tot_c, 110.0), "5-shot total mismatch")

	# Verify Shotgun (slot 2) has distinct weapon damage (>0 and multiple pellets)
	host_p.weapon_controller.switch_weapon(2)
	cli_p.weapon_controller.switch_weapon(2)
	_assert(host_p.weapon_controller.get_current_weapon().pellet_count > 1, "Shotgun pellet_count should be > 1")

	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_9_3Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
