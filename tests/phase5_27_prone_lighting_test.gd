extends Node

const CharacterVisualScript := preload("res://scripts/player/character_visual.gd")
const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const PlayerScene := preload("res://scenes/player/player.tscn")
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

const SCRATCH_DIR := "C:/Users/user/.gemini/antigravity/brain/36f40fa2-c6f2-4400-9f51-82626c319828/scratch"

var _failures: Array[String] = []
var _prev_dedicated: bool = false
var _is_before_mode: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: %s" % msg)


func _ready() -> void:
	_prev_dedicated = GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	_is_before_mode = (OS.get_environment("VS_527_MODE") == "before")
	call_deferred("_run_all")


func _run_all() -> void:
	await _benchmark_and_capture_maps()
	await _test_all_operators_prone_alignment()
	await _test_directional_turning_and_mp_sync()
	await _test_presets_on_all_maps()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _is_before_mode:
		print("PHASE5_27_BASELINE_CAPTURE: DONE")
		get_tree().quit(0)
		return

	if _failures.is_empty():
		print("PHASE5_27_PRONE_LIGHTING_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_27_PRONE_LIGHTING_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _measure_torso_roll(cv: Node3D) -> Dictionary:
	var skel := cv.get("_skeleton") as Skeleton3D
	if skel == null:
		return {"hips_roll": 99.0, "chest_roll": 99.0, "head_fwd_y": 0.0}
	var out := {}
	for bname: String in ["Hips", "UpperChest"]:
		var idx := skel.find_bone(bname)
		if idx != -1:
			var gp := skel.get_bone_global_pose(idx)
			var world_right := (skel.global_transform.basis * gp.basis.x).normalized()
			out[bname] = absf(world_right.y)
		else:
			out[bname] = 0.0
	return out


func _benchmark_and_capture_maps() -> void:
	var prefix := "before" if _is_before_mode else "after"
	GraphicsSettings.apply_preset("medium")
	GraphicsSettings.apply_shadows_from_config()

	for m: Dictionary in MapRegistryScript.get_all_maps():
		var mid := str(m["id"])
		var mpath := str(m.get("scene", m.get("scene_path", "")))
		var packed := ResourceLoader.load(mpath) as PackedScene
		_assert(packed != null, "Map %s failed to load" % mid)
		if packed == null:
			continue
		var map_node := packed.instantiate()
		add_child(map_node)
		GraphicsSettings.apply_map_graphics(map_node, "medium")

		var cam := Camera3D.new()
		cam.fov = 62.0
		map_node.add_child(cam)
		cam.global_position = Vector3(0.0, 7.5, 18.0)
		cam.look_at(Vector3(0.0, 1.8, 0.0), Vector3.UP)
		cam.current = true

		# Spawn a prone crawling operator in Dustyard for the before/after visual capture
		if mid == "arena_01":
			var cv := CharacterVisualScript.new() as Node3D
			map_node.add_child(cv)
			cv.global_position = Vector3(0.0, 0.05, 11.5)
			cv.call("apply_customization", {"character_id": "op_vanguard_m"})
			cv.call("set_posture", 2)
			for _i in range(18):
				cv.call("update_locomotion", 0.016, 1.8, 6.0, true, 0.0, true, 1.0)
				await get_tree().process_frame
			var r_info := _measure_torso_roll(cv)
			print("PRONE_ROLL_SAMPLE [%s] Hips=%.3f UpperChest=%.3f" % [prefix, float(r_info.get("Hips", 0.0)), float(r_info.get("UpperChest", 0.0))])

			# Capture close-up prone rear-quarter angle
			var pcam := Camera3D.new()
			pcam.fov = 48.0
			map_node.add_child(pcam)
			pcam.global_position = Vector3(1.55, 0.88, 9.75)
			pcam.look_at(Vector3(0.0, 0.25, 11.5), Vector3.UP)
			pcam.current = true
			await get_tree().process_frame
			await get_tree().process_frame
			if DisplayServer.get_name() != "headless":
				var pimg := get_viewport().get_texture().get_image()
				if pimg != null:
					pimg.save_png("%s/%s_prone_527.png" % [SCRATCH_DIR, prefix])
			pcam.queue_free()
			cam.current = true

		for _f in range(12):
			await get_tree().process_frame

		if (mid == "arena_01" or mid == "arena_02") and DisplayServer.get_name() != "headless":
			var limg := get_viewport().get_texture().get_image()
			if limg != null:
				limg.save_png("%s/%s_lighting_%s_527.png" % [SCRATCH_DIR, prefix, mid])

		var fps := Performance.get_monitor(Performance.TIME_FPS)
		var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var mem_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
		print("BENCH [%s] %s: fps=%.1f proc_ms=%.2f draws=%.0f prims=%.0f mem_mb=%.1f" % [
			prefix, mid, fps, proc_ms, draws, prims, mem_mb
		])

		map_node.queue_free()
		await get_tree().process_frame


func _test_all_operators_prone_alignment() -> void:
	for c: Dictionary in CharacterRegistryScript.get_all_characters():
		var cid := str(c["id"])
		var cv := CharacterVisualScript.new() as Node3D
		add_child(cv)
		cv.call("apply_customization", {"character_id": cid})
		cv.call("set_posture", 2)

		# Stationary prone with aim active (tests that AimAnim does not roll torso sideways)
		for _i in range(20):
			cv.call("update_locomotion", 0.016, 0.0, 6.0, true, 0.0, true, 1.0)
			await get_tree().process_frame
		var stat_roll := _measure_torso_roll(cv)
		_assert(float(stat_roll.get("Hips", 1.0)) < 0.25, "%s stationary prone Hips roll too high: %.3f" % [cid, float(stat_roll.get("Hips", 1.0))])
		_assert(float(stat_roll.get("UpperChest", 1.0)) < 0.25, "%s stationary prone UpperChest roll too high: %.3f" % [cid, float(stat_roll.get("UpperChest", 1.0))])

		# Forward crawl
		for _i in range(18):
			cv.call("update_locomotion", 0.016, 1.8, 6.0, true, 0.0, false, 1.0)
			await get_tree().process_frame
		var fwd_roll := _measure_torso_roll(cv)
		_assert(float(fwd_roll.get("Hips", 1.0)) < 0.25, "%s forward crawl Hips roll too high: %.3f" % [cid, float(fwd_roll.get("Hips", 1.0))])
		_assert(float(fwd_roll.get("UpperChest", 1.0)) < 0.25, "%s forward crawl UpperChest roll too high: %.3f" % [cid, float(fwd_roll.get("UpperChest", 1.0))])

		# Backward crawl
		for _i in range(18):
			cv.call("update_locomotion", 0.016, 1.6, 6.0, true, 0.0, false, -1.0)
			await get_tree().process_frame
		var back_roll := _measure_torso_roll(cv)
		_assert(float(back_roll.get("Hips", 1.0)) < 0.25, "%s backward crawl Hips roll too high: %.3f" % [cid, float(back_roll.get("Hips", 1.0))])
		_assert(float(back_roll.get("UpperChest", 1.0)) < 0.25, "%s backward crawl UpperChest roll too high: %.3f" % [cid, float(back_roll.get("UpperChest", 1.0))])

		# Transition back to standing
		cv.call("set_posture", 0)
		for _i in range(25):
			cv._process(0.04)
			cv.call("update_locomotion", 0.04, 0.0, 6.0, true, 0.0, false, 1.0)
			await get_tree().process_frame
		var mr := cv.get("_model_root") as Node3D
		_assert(mr != null and absf(mr.rotation.x) < 0.08, "%s did not return upright from prone" % cid)
		cv.queue_free()
		await get_tree().process_frame


func _test_directional_turning_and_mp_sync() -> void:
	var p := PlayerScene.instantiate()
	add_child(p)
	await get_tree().process_frame
	p.set("peer_id", 2)
	p.call("rpc_sync_state", Vector3(2.0, 0.0, 2.0), Vector3(-1.2, 0.0, 0.8), 0.9, true, true, 2, false)
	for _i in range(14):
		await get_tree().process_frame
	var vis := p.get_node_or_null("VisualRoot") as Node3D
	_assert(vis != null, "Remote player missing VisualRoot")
	if vis != null:
		var roll := _measure_torso_roll(vis)
		_assert(float(roll.get("Hips", 1.0)) < 0.25, "Remote prone Hips roll too high: %.3f" % float(roll.get("Hips", 1.0)))
		_assert(float(roll.get("UpperChest", 1.0)) < 0.25, "Remote prone UpperChest roll too high: %.3f" % float(roll.get("UpperChest", 1.0)))
		_assert(absf(vis.rotation.x) < 0.01 and absf(vis.rotation.z) < 0.01, "VisualRoot must not tilt on X/Z when turning")
	p.queue_free()
	await get_tree().process_frame


func _test_presets_on_all_maps() -> void:
	var packed := ResourceLoader.load("res://scenes/maps/dustyard/dustyard.tscn") as PackedScene
	_assert(packed != null, "Failed to load dustyard for preset test")
	if packed == null:
		return
	var map_node := packed.instantiate()
	add_child(map_node)
	for preset_name: String in ["low", "medium", "high"]:
		GraphicsSettings.apply_preset(preset_name)
		GraphicsSettings.apply_map_graphics(map_node, preset_name)
		var we := map_node.get_node_or_null("WorldEnvironment") as WorldEnvironment
		_assert(we != null and we.environment != null, "Missing WorldEnvironment on dustyard")
		if we != null and we.environment != null:
			_assert(we.environment.fog_enabled == (preset_name != "low"), "Fog mismatch on preset %s" % preset_name)
			_assert(we.environment.glow_enabled == (preset_name == "high"), "Glow mismatch on preset %s" % preset_name)
	map_node.queue_free()
	await get_tree().process_frame
