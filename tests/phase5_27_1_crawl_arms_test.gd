extends Node

const CharacterVisualScript := preload("res://scripts/player/character_visual.gd")
const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")

const SCRATCH_DIR := "C:/Users/user/.gemini/antigravity/brain/36f40fa2-c6f2-4400-9f51-82626c319828/scratch"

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
	await _test_all_operators_arm_geometry()
	await _render_multi_angle_crawl_sheet()
	await _profile_steady_state_fps()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_27_1_CRAWL_ARMS_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_27_1_CRAWL_ARMS_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _bone_world_pos(cv: Node3D, bname: String) -> Vector3:
	var skel := cv.get("_skeleton") as Skeleton3D
	if skel == null:
		return Vector3.ZERO
	var idx := skel.find_bone(bname)
	if idx == -1:
		return Vector3.ZERO
	return skel.global_transform * skel.get_bone_global_pose(idx).origin


func _check_arms_forward(cv: Node3D, label: String) -> Dictionary:
	var ls := _bone_world_pos(cv, "LeftUpperArm")
	var lh := _bone_world_pos(cv, "LeftHand")
	var rs := _bone_world_pos(cv, "RightUpperArm")
	var rh := _bone_world_pos(cv, "RightHand")
	# CharacterVisual faces -Z; forward is -Z.
	_assert(lh.z < ls.z - 0.12, "%s: LeftHand not forward of shoulder (lh.z=%.3f ls.z=%.3f)" % [label, lh.z, ls.z])
	_assert(rh.z < rs.z - 0.12, "%s: RightHand not forward of shoulder (rh.z=%.3f rs.z=%.3f)" % [label, rh.z, rs.z])
	_assert(absf(lh.x - ls.x) < 0.35, "%s: LeftHand spread sideways like wing (dx=%.3f)" % [label, absf(lh.x - ls.x)])
	_assert(absf(rh.x - rs.x) < 0.35, "%s: RightHand spread sideways like wing (dx=%.3f)" % [label, absf(rh.x - rs.x)])
	_assert(lh.y >= -0.04 and lh.y < 0.40, "%s: LeftHand height out of ground range (y=%.3f)" % [label, lh.y])
	_assert(rh.y >= -0.04 and rh.y < 0.40, "%s: RightHand height out of ground range (y=%.3f)" % [label, rh.y])
	return {"lh": lh, "rh": rh, "ls": ls, "rs": rs}


func _test_all_operators_arm_geometry() -> void:
	for c: Dictionary in CharacterRegistryScript.get_all_characters():
		var cid := str(c["id"])
		var cv := CharacterVisualScript.new() as Node3D
		add_child(cv)
		cv.call("apply_customization", {"character_id": cid})
		cv.call("set_posture", 2)

		# 1. Stationary prone
		for _i in range(25):
			cv._process(0.04)
			cv.call("update_locomotion", 0.04, 0.0, 6.0, true, 0.0, false, 1.0)
			await get_tree().process_frame
		_check_arms_forward(cv, "%s stationary" % cid)

		# 2. Left arm reaching forward (phase = PI * 0.5)
		cv.set("_crawl_phase", PI * 0.5)
		cv.set("_crawl_speed_ratio", 1.0)
		await get_tree().process_frame
		var left_reach := _check_arms_forward(cv, "%s left_reach" % cid)

		# 3. Right arm reaching forward (phase = PI * 1.5)
		cv.set("_crawl_phase", PI * 1.5)
		cv.set("_crawl_speed_ratio", 1.0)
		await get_tree().process_frame
		var right_reach := _check_arms_forward(cv, "%s right_reach" % cid)

		var l_z_diff: float = (right_reach["lh"] as Vector3).z - (left_reach["lh"] as Vector3).z
		var r_z_diff: float = (left_reach["rh"] as Vector3).z - (right_reach["rh"] as Vector3).z
		_assert(l_z_diff > 0.04, "%s: Left arm did not alternate forward/back (dz=%.3f)" % [cid, l_z_diff])
		_assert(r_z_diff > 0.04, "%s: Right arm did not alternate forward/back (dz=%.3f)" % [cid, r_z_diff])

		# 4. Backward crawl & turning while crawling
		cv.rotation.y = 0.65
		for _i in range(12):
			cv._process(0.04)
			cv.call("update_locomotion", 0.04, 1.6, 6.0, true, 0.0, false, -1.0)
			await get_tree().process_frame
		_assert(absf(cv.rotation.x) < 0.01 and absf(cv.rotation.z) < 0.01, "%s: VisualRoot tilted during turn" % cid)

		# 5. Transition back to Standing
		cv.call("set_posture", 0)
		for _i in range(25):
			cv._process(0.04)
			cv.call("update_locomotion", 0.04, 0.0, 6.0, true, 0.0, false, 1.0)
			await get_tree().process_frame
		var mr := cv.get("_model_root") as Node3D
		_assert(mr != null and absf(mr.rotation.x) < 0.06, "%s: failed to return upright" % cid)

		cv.queue_free()
		await get_tree().process_frame


func _render_multi_angle_crawl_sheet() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.19, 0.23)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.80, 0.86)
	e.ambient_light_energy = 0.65
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 32, 0)
	sun.light_energy = 1.25
	add_child(sun)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14, 14)
	floor_mesh.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.42, 0.40, 0.36)
	floor_mesh.material_override = fmat
	add_child(floor_mesh)

	var cv := CharacterVisualScript.new() as Node3D
	add_child(cv)
	cv.call("apply_customization", {"character_id": "op_vanguard_m"})
	cv.call("set_posture", 2)
	for _i in range(25):
		cv._process(0.04)
		cv.call("update_locomotion", 0.04, 0.0, 6.0, true, 0.0, false, 1.0)
		await get_tree().process_frame

	# Render 4 angles (Front, Side, Rear, Three-Quarter) for Left Reach, Right Reach, and Stationary
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.current = true

	var poses := [
		{"name": "stationary", "phase": 0.0, "ratio": 0.0},
		{"name": "left_reach", "phase": PI * 0.5, "ratio": 1.0},
		{"name": "right_reach", "phase": PI * 1.5, "ratio": 1.0},
	]
	var views := [
		{"name": "front", "pos": Vector3(0.0, 0.85, -2.85)},
		{"name": "side", "pos": Vector3(2.85, 0.75, -0.35)},
		{"name": "rear", "pos": Vector3(0.0, 1.05, 2.75)},
		{"name": "three_quarter", "pos": Vector3(2.05, 1.35, -2.05)},
	]

	for p: Dictionary in poses:
		cv.set("_crawl_phase", float(p["phase"]))
		cv.set("_crawl_speed_ratio", float(p["ratio"]))
		for v: Dictionary in views:
			cam.global_position = v["pos"] as Vector3
			cam.look_at(Vector3(0.0, 0.18, -0.35), Vector3.UP)
			await get_tree().process_frame
			await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			if img != null and (p["name"] == "left_reach" or (p["name"] == "stationary" and v["name"] == "three_quarter") or (p["name"] == "right_reach" and v["name"] == "three_quarter")):
				img.save_png("%s/crawl_%s_%s_5271.png" % [SCRATCH_DIR, p["name"], v["name"]])

	cam.queue_free()
	cv.queue_free()
	floor_mesh.queue_free()
	sun.queue_free()
	env.queue_free()
	await get_tree().process_frame


func _profile_steady_state_fps() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var packed := ResourceLoader.load("res://scenes/maps/dustyard/dustyard.tscn") as PackedScene
	if packed == null:
		return
	var map_node := packed.instantiate()
	add_child(map_node)
	for preset_name: String in ["low", "medium", "high"]:
		GraphicsSettings.apply_preset(preset_name)
		GraphicsSettings.apply_shadows_from_config()
		GraphicsSettings.apply_map_graphics(map_node, preset_name)
		for _f in range(30):
			await get_tree().process_frame
		var fps := Performance.get_monitor(Performance.TIME_FPS)
		var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		print("PROFILE [%s] dustyard: fps=%.1f proc_ms=%.2f draws=%.0f" % [preset_name, fps, proc_ms, draws])
	map_node.queue_free()
	await get_tree().process_frame
