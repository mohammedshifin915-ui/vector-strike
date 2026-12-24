extends Node

const WeaponRegistryScript = preload("res://scripts/weapons/weapon_registry.gd")
const LootManagerScript = preload("res://scripts/loot/loot_manager.gd")
const MapRegistryScript = preload("res://scripts/maps/map_registry.gd")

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
	await _test_weapon_registry()
	await _test_weapon_inventory_and_replacement()
	await _test_death_loot_pickup_and_guards()
	await _test_live_map_loot_and_hud()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_8_LOOT_WEAPONS_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_8_LOOT_WEAPONS_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_weapon_registry() -> void:
	var ids := WeaponRegistryScript.get_all_weapon_ids()
	_assert(ids.size() == 6, "Expected 6 weapons in registry (got %d)" % ids.size())
	for wid: String in ["assault_rifle", "pistol", "shotgun", "smg_viper", "m80_marksman", "sniper_vanguard"]:
		_assert(WeaponRegistryScript.is_valid_weapon(wid), "Missing weapon %s" % wid)
		var w := WeaponRegistryScript.get_weapon(wid)
		_assert(w != null, "Failed to load %s" % wid)
		if w != null:
			_assert(w.model_scene != null, "%s missing model_scene" % wid)
			_assert(w.fire_sfx != null, "%s missing fire_sfx" % wid)
			_assert(w.reload_sfx != null, "%s missing reload_sfx" % wid)
			_assert(w.hud_icon != null, "%s missing hud_icon" % wid)


func _test_weapon_inventory_and_replacement() -> void:
	var wc := WeaponController.new()
	wc.weapon_loadout = [
		WeaponRegistryScript.get_weapon("assault_rifle"),
		WeaponRegistryScript.get_weapon("pistol"),
	]
	add_child(wc)
	await get_tree().process_frame

	# 1. Existing weapon -> replenish reserve
	var before_res := wc._reserve_ammo[0]
	var r_ammo := wc.apply_loot_item("assault_rifle", 15, 30)
	_assert(str(r_ammo["action"]) == "ammo", "Owned weapon loot should replenish ammo")
	_assert(wc._reserve_ammo[0] == before_res + 45, "Reserve ammo should increase by 45")

	# 2. Under MAX_SLOTS (3) -> add new weapon
	var r_add := wc.apply_loot_item("smg_viper", 30, 90)
	_assert(str(r_add["action"]) == "added" and wc.weapon_loadout.size() == 3, "SMG should be added to slot 2")
	_assert(wc.get_current_weapon().weapon_id == "smg_viper", "Should equip newly added SMG")

	# 3. At MAX_SLOTS (3) -> replace active slot
	var r_rep := wc.apply_loot_item("sniper_vanguard", 5, 20)
	_assert(str(r_rep["action"]) == "replaced" and wc.weapon_loadout.size() == 3, "Sniper should replace active slot at capacity")
	_assert(wc.get_current_weapon().weapon_id == "sniper_vanguard", "Active weapon should now be VANGUARD-50")
	wc.queue_free()


func _test_death_loot_pickup_and_guards() -> void:
	var arena := Node3D.new()
	add_child(arena)
	var lm := LootManagerScript.new()
	lm.name = "LootManager"
	arena.add_child(lm)

	var p_scene := load("res://scenes/player/player.tscn") as PackedScene
	var victim := p_scene.instantiate() as PlayerController
	victim.peer_id = 55
	victim.is_bot = true
	arena.add_child(victim)
	victim.global_position = Vector3(4, 0, 4)
	victim.weapon_controller.apply_synced_inventory([
		{"weapon_id": "m80_marksman", "mag_ammo": 12, "reserve_ammo": 45}
	], 0)

	var looter := p_scene.instantiate() as PlayerController
	looter.peer_id = 1
	arena.add_child(looter)
	looter.global_position = Vector3(4.5, 0, 4.5)
	await get_tree().process_frame

	# Spawn death loot + duplicate drop guard
	var drop := lm.spawn_death_loot(victim)
	_assert(drop != null, "spawn_death_loot should create a LootDrop")
	var dup_drop := lm.spawn_death_loot(victim)
	_assert(dup_drop == null, "Duplicate death loot for same death must be blocked")

	# Distance guard
	looter.global_position = Vector3(30, 0, 30)
	_assert(not lm.request_pickup(looter, drop.loot_id, 0), "Pickup beyond MAX_PICKUP_DIST must fail")

	# Valid pickup + duplicate pickup prevention
	looter.global_position = Vector3(4.5, 0, 4.5)
	_assert(lm.request_pickup(looter, drop.loot_id, 0), "Valid pickup should succeed")
	_assert(looter.weapon_controller.get_current_weapon().weapon_id == "m80_marksman", "Looter should receive M80 MARKSMAN")
	_assert(not lm.request_pickup(looter, drop.loot_id, 0), "Duplicate pickup of same item must fail")

	# Lifetime expiration test
	lm.clear_death_guard(55)
	var drop2 := lm.spawn_death_loot(victim)
	_assert(drop2 != null, "After clear_death_guard, next death can drop loot")
	drop2.time_remaining = 0.01
	drop2._process(0.05)
	await get_tree().process_frame
	_assert(not lm._drops.has(drop2.loot_id), "Expired loot drop must be removed")

	arena.queue_free()


func _test_live_map_loot_and_hud() -> void:
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy

	for combo in [
		{"map_id": "arena_03", "mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH},
		{"map_id": "arena_04", "mode": NetworkProtocol.GameMode.DEATHMATCH},
	]:
		GameStateManager.set_selected_map(str(combo["map_id"]))
		GameStateManager.set_match_settings({
			"game_mode": int(combo["mode"]),
			"duration_sec": 180.0,
			"kill_limit": 25,
			"bot_count": 3,
			"bot_difficulty": "MEDIUM",
			"friendly_fire": false,
		})
		GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
		await SceneManager.change_scene(MapRegistryScript.get_map_scene(str(combo["map_id"])))
		await get_tree().process_frame
		await get_tree().process_frame

		var cur := get_tree().current_scene as ArenaMap
		_assert(cur != null and cur.loot_manager != null, "%s: LootManager must exist" % combo["map_id"])
		var hud := cur.get_node_or_null("TouchHUD") as TouchHUD
		_assert(hud != null and hud._loot_panel != null and hud._weapon_icon != null, "%s: TouchHUD loot panel & weapon icon must exist" % combo["map_id"])
