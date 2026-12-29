extends Node3D

const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const CosmeticRegistryScript := preload("res://scripts/characters/cosmetic_registry.gd")

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_9_1Test] FAIL: " + msg)

func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false

	var chars := CharacterRegistryScript.get_all_characters()
	_assert(chars.size() == 6, "Expected 6 characters, got %d" % chars.size())

	var males := 0
	var females := 0
	var model_paths := {}
	for c in chars:
		if c.get("gender") == "MALE": males += 1
		elif c.get("gender") == "FEMALE": females += 1
		model_paths[c.get("model_path")] = true

	_assert(males == 3 and females == 3, "Expected 3 Male + 3 Female, got M=%d F=%d" % [males, females])
	_assert(model_paths.size() == 6, "Expected 6 unique GLB model paths, got %d" % model_paths.size())

	for c in chars:
		var cid := str(c["id"])
		var cv := CharacterVisual.new()
		add_child(cv)
		cv.apply_customization({
			"character_id": cid,
			"outfit_id": "outfit_desert_tac",
			"head": "helmet_tactical",
			"face": "glasses_tactical",
			"back": "pack_assault",
			"vest": "vest_plate",
		})
		await get_tree().process_frame
		await get_tree().process_frame

		_assert(cv._skeleton != null and cv._skeleton.get_bone_count() == 53, "%s: expected 53 bones" % cid)
		var expected_bones := [
			"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
			"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
			"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
			"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
			"RightUpperLeg", "RightLowerLeg", "RightFoot",
		]
		_assert(cv._bone_indices.size() == expected_bones.size(), "%s: expected %d cached humanoid bones, got %d" % [cid, expected_bones.size(), cv._bone_indices.size()])
		for bname: String in expected_bones:
			_assert(cv._bone_indices.has(bname), "%s: missing cached bone %s" % [cid, bname])
		_assert(cv.weapon_socket != null and cv._hand_anchor != null, "%s: weapon_socket missing" % cid)

		# Test all 8 animations
		cv.update_locomotion(0.05, 0.0, 6.0, true, 0.0, false)
		for _i in range(3): await get_tree().process_frame
		var idle_arm := cv._skeleton.get_bone_pose_rotation(cv._bone_indices["RightUpperArm"])
		var idle_leg := cv._skeleton.get_bone_pose_rotation(cv._bone_indices["LeftUpperLeg"])

		for _i in range(6):
			cv.update_locomotion(0.05, 2.5, 6.0, true, 0.0, false)
			await get_tree().process_frame
		var walk_leg := cv._skeleton.get_bone_pose_rotation(cv._bone_indices["LeftUpperLeg"])
		_assert(not walk_leg.is_equal_approx(idle_leg), "%s: Walk failed to animate leg" % cid)

		cv.update_locomotion(0.05, 6.0, 6.0, true, 0.0, false)
		await get_tree().process_frame
		cv.update_locomotion(0.05, 1.0, 6.0, false, 4.0, false)
		await get_tree().process_frame

		for _i in range(6):
			cv.update_locomotion(0.05, 0.0, 6.0, true, 0.0, true)
			await get_tree().process_frame
		var aim_arm := cv._skeleton.get_bone_pose_rotation(cv._bone_indices["RightUpperArm"])
		_assert(not aim_arm.is_equal_approx(idle_arm), "%s: Aim failed to animate arm" % cid)

		cv.play_shoot(0.045)
		await get_tree().process_frame
		cv.play_reload()
		await get_tree().process_frame
		cv.play_death()
		await get_tree().process_frame
		cv.reset_alive()

		cv.queue_free()
		await get_tree().process_frame

	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_9_1Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
