extends Node

const CharacterRegistryScript = preload("res://scripts/characters/character_registry.gd")
const CosmeticRegistryScript = preload("res://scripts/characters/cosmetic_registry.gd")
const WeaponRegistryScript = preload("res://scripts/weapons/weapon_registry.gd")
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
	await _test_registries_and_persistence()
	await _test_character_menu_preview_and_rotation()
	await _test_weapon_scales_and_attachments()
	await _test_in_match_and_multiplayer_sync()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_9_CHARACTER_SYSTEM_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_9_CHARACTER_SYSTEM_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_registries_and_persistence() -> void:
	var chars := CharacterRegistryScript.get_all_characters()
	_assert(chars.size() == 4, "Expected 4 characters (2 Male, 2 Female)")
	var males := 0
	var females := 0
	for c in chars:
		if str(c["gender"]) == "MALE":
			males += 1
		elif str(c["gender"]) == "FEMALE":
			females += 1
		_assert(ResourceLoader.exists(str(c["model_path"])), "Model missing for %s" % c["id"])
	_assert(males == 2 and females == 2, "Expected 2 Male and 2 Female characters")

	var custom := {
		"character_id": "op_valkyrie_f",
		"outfit_id": "outfit_desert_tac",
		"head": "cap_operator",
		"face": "glasses_tactical",
		"back": "pack_assault",
		"vest": "vest_light",
	}
	PlayerManager.set_character_loadout(custom, true)
	var reloaded := PlayerManager.load_character_loadout()
	_assert(reloaded["character_id"] == "op_valkyrie_f", "Character persistence failed")
	_assert(reloaded["outfit_id"] == "outfit_desert_tac", "Outfit persistence failed")
	_assert(reloaded["head"] == "cap_operator" and reloaded["face"] == "glasses_tactical", "Accessory persistence failed")

	# Removal check
	custom["head"] = "none"
	custom["back"] = "none"
	PlayerManager.set_character_loadout(custom, true)
	reloaded = PlayerManager.load_character_loadout()
	_assert(reloaded["head"] == "none" and reloaded["back"] == "none", "Accessory removal must persist")


func _test_character_menu_preview_and_rotation() -> void:
	var ps := load("res://scenes/ui/character_menu.tscn") as PackedScene
	_assert(ps != null, "character_menu.tscn must load")
	if ps == null:
		return
	var menu := ps.instantiate()
	add_child(menu)
	await get_tree().process_frame

	menu.select_character("op_nova_f")
	_assert(str(menu._draft_loadout["character_id"]) == "op_nova_f", "CharacterMenu female selection failed")
	if menu._preview_visual != null:
		var y0: float = menu._preview_visual.rotation.y
		menu.rotate_preview(0.75)
		_assert(absf(menu._preview_visual.rotation.y - (y0 + 0.75)) < 0.01, "3D preview rotation failed")
		_assert(menu._preview_visual.find_child("HeadCosmetics", true, false) != null or str(menu._draft_loadout["head"]) == "none", "HeadCosmetics attachment check")
	menu.queue_free()


func _test_weapon_scales_and_attachments() -> void:
	var sniper := WeaponRegistryScript.get_weapon("sniper_vanguard")
	_assert(sniper != null, "sniper_vanguard must load")
	if sniper != null:
		_assert(sniper.model_scale.x <= 25.0, "Sniper Vanguard must not be oversized (scale=%s)" % sniper.model_scale)
		_assert(sniper.model_rotation_deg == Vector3.ZERO, "Sniper Vanguard forward orientation must be Vector3.ZERO")

	var p_scene := load("res://scenes/player/player.tscn") as PackedScene
	var p := p_scene.instantiate() as PlayerController
	add_child(p)
	await get_tree().process_frame
	for wid: String in WeaponRegistryScript.get_all_weapon_ids():
		var res := p.weapon_controller.apply_loot_item(wid, 5, 10)
		_assert(str(res["action"]) != "none", "Weapon %s failed to equip" % wid)
		_assert(p.weapon_controller._active_model != null, "Weapon %s visual model missing in RightHand socket" % wid)
	p.queue_free()


func _test_in_match_and_multiplayer_sync() -> void:
	PlayerManager.set_character_loadout({
		"character_id": "op_valkyrie_f",
		"outfit_id": "outfit_arctic_ops",
		"head": "helmet_heavy",
		"face": "mask_stealth",
		"back": "pack_comms",
		"vest": "vest_plate",
	}, true)

	# Multiplayer room registration customization check
	var err := NetworkManager.host_room(17792, 4, "P59TEST", "P59 SERVER", "127.0.0.1", "arena_01")
	_assert(err == OK, "host_room failed")
	var host_cust: Dictionary = NetworkManager.room_players[1].get("customization", {})
	_assert(str(host_cust.get("character_id", "")) == "op_valkyrie_f", "Host customization must sync in room_players")
	NetworkManager.disconnect_from_match(false)

	# Live match check in TDM & FFA
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	for gm in [NetworkProtocol.GameMode.TEAM_DEATHMATCH, NetworkProtocol.GameMode.DEATHMATCH]:
		GameStateManager.set_selected_map("arena_01")
		GameStateManager.set_match_settings({"game_mode": gm, "bot_count": 2})
		GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
		await SceneManager.change_scene(MapRegistryScript.get_map_scene("arena_01"))
		await get_tree().process_frame
		await get_tree().process_frame
		var lp := PlayerManager.get_local_player() as PlayerController
		_assert(lp != null and str(lp.customization.get("character_id", "")) == "op_valkyrie_f", "Local player must wear selected character in match")
		_assert(lp.visual_root != null and lp.visual_root.find_child("HeadCosmetics", true, false) != null, "HeadCosmetics BoneAttachment3D missing in match")
		_assert(lp.visual_root != null and lp.visual_root.find_child("TorsoCosmetics", true, false) != null, "TorsoCosmetics BoneAttachment3D missing in match")
