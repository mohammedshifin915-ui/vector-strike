extends Node
## Phase 5.28 Prone Player Visual, Collision & Server-Side Hit Alignment Test.

const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const PlayerScene := preload("res://scenes/player/player.tscn")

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
	await _test_remote_and_local_prone_hit_alignment()
	await _test_all_operators_posture_colliders()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_28_PRONE_AIM_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_28_PRONE_AIM_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_remote_and_local_prone_hit_alignment() -> void:
	var arena := Node3D.new()
	add_child(arena)

	var shooter := PlayerScene.instantiate() as PlayerController
	shooter.peer_id = 1
	shooter.team_id = 1
	shooter.global_position = Vector3(0.0, 0.0, 6.0)
	arena.add_child(shooter)

	var remote_target := PlayerScene.instantiate() as PlayerController
	remote_target.peer_id = 2
	remote_target.team_id = 2
	remote_target.global_position = Vector3(0.0, 0.0, 0.0)
	arena.add_child(remote_target)

	await get_tree().physics_frame
	await get_tree().physics_frame

	# Simulate remote target going PRONE facing +X (yaw = -PI/2) via rpc_sync_state
	remote_target.set_physics_process(false)
	remote_target.rpc_sync_state(Vector3.ZERO, Vector3.ZERO, -PI * 0.5, true, false, 2, false)
	for _i in range(25):
		remote_target._process_remote_interpolation(0.04)
		if remote_target.visual_root != null:
			remote_target.visual_root._process(0.04)
		await get_tree().physics_frame
		await get_tree().process_frame

	# 1. Verify remote ProneBodyCollider is enabled and upright standing collider is lowered
	var prone_col := remote_target.get_node_or_null("ProneBodyCollider") as CollisionShape3D
	_assert(prone_col != null and not prone_col.disabled, "Remote prone target must enable ProneBodyCollider")
	var stand_col := remote_target.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_assert(stand_col != null and stand_col.position.y < 0.50, "Remote prone target must lower main CollisionShape3D (y=%.3f)" % (stand_col.position.y if stand_col else -1.0))

	# 2. Aiming at chest height of old standing pose (y = 1.35) above prone target MUST MISS
	var world := get_viewport().world_3d
	var miss_hits := CombatResolver.resolve_shot(
		world, shooter, 1,
		Vector3(0.0, 1.35, 5.0), Vector3(0.0, 0.0, -1.0),
		50.0, 25.0, 1, 0.0, false
	)
	var missed := true
	for h in miss_hits:
		if bool(h.get("hit_actor", false)):
			missed = false
	_assert(missed, "Shot at standing height (y=1.35) above prone remote player must NOT hit")

	# 3. Aiming directly at the visual prone UpperChest world position MUST HIT
	var vis := remote_target.visual_root
	var skel := vis.get("_skeleton") as Skeleton3D
	var chest_idx := skel.find_bone("UpperChest")
	var chest_world := skel.global_transform * skel.get_bone_global_pose(chest_idx).origin
	var aim_origin := Vector3(chest_world.x, 1.2, 5.0)
	var aim_dir := (chest_world - aim_origin).normalized()
	var chest_hits := CombatResolver.resolve_shot(
		world, shooter, 1,
		aim_origin, aim_dir,
		50.0, 25.0, 1, 0.0, false
	)
	var hit_chest := false
	for h in chest_hits:
		if bool(h.get("hit_actor", false)):
			hit_chest = true
	_assert(hit_chest, "Shot aimed at visual prone UpperChest (%s) must HIT server collider" % str(chest_world))

	arena.queue_free()
	await get_tree().process_frame


func _test_all_operators_posture_colliders() -> void:
	var shooter := PlayerScene.instantiate() as PlayerController
	shooter.peer_id = 1
	shooter.team_id = 1
	shooter.global_position = Vector3(0.0, 0.0, 8.0)
	add_child(shooter)

	for c: Dictionary in CharacterRegistryScript.get_all_characters():
		var cid := str(c["id"])
		var target := PlayerScene.instantiate() as PlayerController
		target.peer_id = 2
		target.team_id = 2
		target.global_position = Vector3.ZERO
		add_child(target)
		target.apply_customization({"character_id": cid})
		await get_tree().physics_frame

		for p_val: int in [PlayerController.Posture.STANDING, PlayerController.Posture.CROUCHING, PlayerController.Posture.PRONE, PlayerController.Posture.STANDING]:
			target.request_posture(p_val, true)
			for _i in range(25):
				if target.visual_root != null:
					target.visual_root._process(0.04)
				await get_tree().physics_frame
				await get_tree().process_frame

			var vis := target.visual_root
			var skel := vis.get("_skeleton") as Skeleton3D
			var chest_idx := skel.find_bone("UpperChest")
			var chest_world := skel.global_transform * skel.get_bone_global_pose(chest_idx).origin
			var aim_origin := Vector3(chest_world.x, 1.2, 5.0)
			var aim_dir := (chest_world - aim_origin).normalized()
			var hits := CombatResolver.resolve_shot(
				get_viewport().world_3d, shooter, 1,
				aim_origin, aim_dir,
				50.0, 5.0, 1, 0.0, false
			)
			var hit_ok := false
			for h in hits:
				if bool(h.get("hit_actor", false)):
					hit_ok = true
			_assert(hit_ok, "%s posture %d: shot aimed at UpperChest (%s) missed collider" % [cid, p_val, str(chest_world)])

		target.queue_free()
		await get_tree().process_frame

	shooter.queue_free()
	await get_tree().process_frame
