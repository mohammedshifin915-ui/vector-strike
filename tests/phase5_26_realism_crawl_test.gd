extends Node

const CharacterVisualScript := preload("res://scripts/player/character_visual.gd")
const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const PlayerScene := preload("res://scenes/player/player.tscn")
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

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
	await _test_all_operators_prone_and_crawl()
	await _test_camera_and_mp_crawl_sync()
	await _test_all_maps_prone_ground()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_26_REALISM_CRAWL_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_26_REALISM_CRAWL_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_all_operators_prone_and_crawl() -> void:
	for c: Dictionary in CharacterRegistryScript.get_all_characters():
		var cid := str(c["id"])
		var cv := CharacterVisualScript.new() as Node3D
		add_child(cv)
		cv.call("apply_customization", {"character_id": cid})
		await get_tree().process_frame
		await get_tree().process_frame

		# Standing -> Crouching -> Prone
		cv.call("set_posture", 1)
		for _i in range(8):
			cv._process(0.05)
			await get_tree().process_frame
		_assert(float(cv.get("_crouch_weight")) > 0.5, "%s failed to transition to crouch" % cid)

		cv.call("set_posture", 2)
		for _i in range(12):
			cv._process(0.05)
			cv.call("update_locomotion", 0.05, 0.0, 7.5, true, 0.0, false, 1.0)
			await get_tree().process_frame
		var model_root := cv.get("_model_root") as Node3D
		_assert(model_root != null and model_root.rotation.x > 1.35, "%s prone did not lay face-down" % cid)
		_assert(float(cv.get("_locomotion_blend")) < 0.05, "%s standing walk/swim blend must be suppressed when prone" % cid)

		# Stationary prone must keep phase stable
		var ph0 := float(cv.get("_crawl_phase"))
		for _i in range(5):
			cv.call("update_locomotion", 0.05, 0.0, 7.5, true, 0.0, false, 1.0)
			await get_tree().process_frame
		_assert(is_equal_approx(float(cv.get("_crawl_phase")), ph0), "%s stationary prone phase drifted" % cid)

		# Forward crawling advances phase & alternates limbs
		var skel := cv.get("_skeleton") as Skeleton3D
		var bones: Dictionary = cv.get("_bone_indices")
		cv.call("update_locomotion", 0.05, 2.2, 7.5, true, 0.0, false, 1.0)
		await get_tree().process_frame
		var arm_a := skel.get_bone_pose_rotation(int(bones["LeftUpperArm"]))
		for _i in range(8):
			cv.call("update_locomotion", 0.05, 2.2, 7.5, true, 0.0, false, 1.0)
			await get_tree().process_frame
		var arm_b := skel.get_bone_pose_rotation(int(bones["LeftUpperArm"]))
		_assert(not arm_a.is_equal_approx(arm_b), "%s crawling failed to animate alternating arm" % cid)

		# Backward crawling reverses phase
		var ph_before_back := float(cv.get("_crawl_phase"))
		for _i in range(6):
			cv.call("update_locomotion", 0.05, 2.0, 7.5, true, 0.0, false, -1.0)
			await get_tree().process_frame
		_assert(not is_equal_approx(float(cv.get("_crawl_phase")), ph_before_back), "%s backward crawling did not update phase" % cid)

		# Prone -> Standing transition
		cv.call("set_posture", 0)
		for _i in range(12):
			cv._process(0.05)
			cv.call("update_locomotion", 0.05, 3.0, 7.5, true, 0.0, false, 1.0)
			await get_tree().process_frame
		_assert(model_root.rotation.x < 0.15, "%s failed to return upright from prone" % cid)

		cv.queue_free()
		await get_tree().process_frame


func _test_camera_and_mp_crawl_sync() -> void:
	var p := PlayerScene.instantiate() as PlayerController
	p.peer_id = 0
	add_child(p)
	await get_tree().process_frame

	# Camera realism helpers
	p.camera_rig.set_sprinting(true)
	p.camera_rig.trigger_landing_dip(8.0)
	_assert(float(p.camera_rig.get("_landing_dip")) > 0.01, "Camera landing dip did not trigger")
	_assert(bool(p.camera_rig.get("_is_sprinting")), "Camera sprint state not set")

	# Remote client prone crawl sync
	p.rpc_sync_state(Vector3(1.0, 0.0, -2.0), Vector3(0.0, 0.0, -2.0), 0.0, true, false, PlayerController.Posture.PRONE, false)
	for _i in range(10):
		await get_tree().physics_frame
	_assert(p._net_posture == PlayerController.Posture.PRONE, "Multiplayer prone posture not synced")
	_assert(int(p.visual_root.get("_posture")) == PlayerController.Posture.PRONE, "Remote visual_root did not receive prone posture")

	p.queue_free()
	await get_tree().process_frame


func _test_all_maps_prone_ground() -> void:
	for map_info: Dictionary in MapRegistryScript.get_all_maps():
		var mid := str(map_info["id"])
		var mpath := str(map_info.get("scene", ""))
		var ps := ResourceLoader.load(mpath) as PackedScene
		var map_node := ps.instantiate() as ArenaMap
		map_node.spawn_local_player_on_ready = false
		add_child(map_node)
		await get_tree().process_frame

		var p := PlayerScene.instantiate() as PlayerController
		p.peer_id = 1
		map_node.add_child(p)
		var xform := map_node.get_spawn_transform(0)
		p.global_position = xform.origin
		await get_tree().process_frame
		_assert(p.request_posture(PlayerController.Posture.PRONE, true), "%s failed to enter prone" % mid)
		var start_y := p.global_position.y
		for _i in range(15):
			p.velocity = Vector3(0.0, -9.8 * 0.016, -2.2)
			p.move_and_slide()
			await get_tree().physics_frame
		_assert(p.global_position.y > start_y - 1.0, "%s prone player fell through ground" % mid)

		map_node.queue_free()
		await get_tree().process_frame
