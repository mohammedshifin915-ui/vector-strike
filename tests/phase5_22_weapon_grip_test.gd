extends Node

const WeaponRegistryScript = preload("res://scripts/weapons/weapon_registry.gd")
const WeaponSkinRegistryScript = preload("res://scripts/weapons/weapon_skin_registry.gd")
const WeaponGripRegistryScript = preload("res://scripts/weapons/weapon_grip_registry.gd")
const CharacterVisualScript = preload("res://scripts/player/character_visual.gd")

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
	await _test_weapon_models_and_scales()
	await _test_weapon_skins()
	await _test_character_grips_and_sockets()
	await _test_weapon_controller_lifecycle()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_22_WEAPON_GRIP_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_22_WEAPON_GRIP_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _find_first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_first_mesh(child)
		if found != null:
			return found
	return null


func _test_weapon_models_and_scales() -> void:
	var expected := ["assault_rifle", "pistol", "shotgun", "smg_viper", "m80_marksman", "sniper_vanguard"]
	for wid: String in expected:
		var w := WeaponRegistryScript.get_weapon(wid)
		_assert(w != null, "Missing WeaponData for %s" % wid)
		if w == null:
			continue
		_assert(w.model_scale.is_equal_approx(Vector3.ONE), "%s model_scale expected Vector3.ONE, got %s" % [wid, str(w.model_scale)])
		_assert(w.model_rotation_deg.is_equal_approx(Vector3.ZERO), "%s model_rotation_deg expected Vector3.ZERO, got %s" % [wid, str(w.model_rotation_deg)])
		_assert(w.model_scene != null, "%s missing model_scene" % wid)
		if w.model_scene != null:
			var inst := w.model_scene.instantiate()
			_assert(inst != null, "%s failed to instantiate model_scene" % wid)
			var mi := _find_first_mesh(inst)
			_assert(mi != null, "%s model_scene has no MeshInstance3D" % wid)
			if mi != null:
				var aabb := mi.mesh.get_aabb()
				var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
				_assert(max_dim > 0.1 and max_dim < 1.5, "%s mesh max dimension %.3f out of realistic range (0.1..1.5m)" % [wid, max_dim])
			if inst != null:
				inst.queue_free()

	var bot_w := load("res://resources/weapons/weapon_bot_rifle.tres") as WeaponData
	_assert(bot_w != null, "Missing weapon_bot_rifle.tres")
	if bot_w != null:
		_assert(bot_w.model_scale.is_equal_approx(Vector3.ONE), "bot_rifle model_scale expected Vector3.ONE, got %s" % str(bot_w.model_scale))
		_assert(bot_w.model_rotation_deg.is_equal_approx(Vector3.ZERO), "bot_rifle model_rotation_deg expected Vector3.ZERO")


func _test_weapon_skins() -> void:
	var skins := ["obsidian", "crimson", "frost", "desert", "phantom"]
	var w := WeaponRegistryScript.get_weapon("assault_rifle")
	_assert(w != null and w.model_scene != null, "Cannot test skins without assault_rifle model")
	if w == null or w.model_scene == null:
		return
	var inst := w.model_scene.instantiate()
	add_child(inst)
	for sid: String in skins:
		_assert(WeaponSkinRegistryScript.SKINS.has(sid), "Missing skin %s in WeaponSkinRegistry" % sid)
		WeaponSkinRegistryScript.apply_skin_to_model(inst, sid)
	var mi := _find_first_mesh(inst)
	_assert(mi != null and mi.material_override != null, "Skin application did not set material_override")
	inst.queue_free()
	await get_tree().process_frame


func _test_character_grips_and_sockets() -> void:
	var chars := ["op_vanguard_m", "op_ghost_m", "op_atlas_m", "op_valkyrie_f", "op_nova_f", "op_kira_f"]
	for cid: String in chars:
		_assert(WeaponGripRegistryScript.CHARACTER_GRIP_OFFSETS.has(cid), "WeaponGripRegistry missing character %s" % cid)
		var cv := CharacterVisualScript.new() as Node3D
		var sock := Node3D.new()
		sock.name = "WeaponSocket"
		cv.add_child(sock)
		cv.set("weapon_socket", sock)
		add_child(cv)
		cv.call("apply_customization", {"character_id": cid})
		await get_tree().process_frame
		var skels := cv.find_children("", "Skeleton3D", true, false)
		_assert(not skels.is_empty(), "%s missing Skeleton3D" % cid)
		var ws: Node3D = cv.get("weapon_socket") as Node3D
		_assert(ws != null, "%s missing weapon_socket" % cid)
		cv.call("set_weapon_id", "sniper_vanguard")
		cv.call("set_sprint_state", true)
		cv.call("set_reload_state", false)
		cv.call("update_locomotion", 0.016, 4.0, 5.0, true, 0.0, true)
		await get_tree().process_frame
		cv.queue_free()

	for wid: String in ["assault_rifle", "pistol", "shotgun", "smg_viper", "m80_marksman", "sniper_vanguard", "bot_rifle"]:
		_assert(WeaponGripRegistryScript.WEAPON_SPECS.has(wid), "WeaponGripRegistry missing weapon %s" % wid)
		var muzzle := WeaponGripRegistryScript.get_muzzle_offset(wid)
		_assert(muzzle.z < 0.0, "%s muzzle_offset.z should face -Z, got %s" % [wid, str(muzzle)])


func _test_weapon_controller_lifecycle() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var sock := Node3D.new()
	sock.name = "WeaponSocket"
	holder.add_child(sock)

	var wc := WeaponController.new()
	wc.weapon_loadout = [
		WeaponRegistryScript.get_weapon("assault_rifle"),
		WeaponRegistryScript.get_weapon("sniper_vanguard"),
		WeaponRegistryScript.get_weapon("pistol"),
	]
	holder.add_child(wc)
	wc.bind_socket(sock)
	await get_tree().process_frame

	_assert(wc.get_current_weapon() != null, "WeaponController has no active weapon")
	wc.set_weapon_skin("crimson")
	_assert(wc.active_skin_id == "crimson", "WeaponController active_skin_id not updated")

	wc.switch_weapon(1)
	await get_tree().process_frame
	_assert(wc.get_current_weapon().weapon_id == "sniper_vanguard", "Failed to switch to sniper_vanguard")

	var muzzle := wc.get_muzzle_world_position()
	_assert(muzzle.is_finite(), "Muzzle world position is not finite")

	wc.switch_weapon(2)
	await get_tree().process_frame
	_assert(wc.get_current_weapon().weapon_id == "pistol", "Failed to switch to pistol")

	wc.start_reload()
	await get_tree().process_frame

	holder.queue_free()
	await get_tree().process_frame
