extends Node3D

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_5MapSelectTest] FAIL: " + msg)


func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	await get_tree().process_frame

	await _test_map_registry_and_rejection()
	await _test_map_select_ui_and_menu_flow()
	await _test_offline_both_maps_spawn()
	await _test_lan_lobby_map_authority()

	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_5MapSelectTest] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_map_registry_and_rejection() -> void:
	_assert(MapRegistryScript.is_valid_map("arena_01") and MapRegistryScript.is_valid_map("arena_02"), "Both arena_01 and arena_02 valid")
	_assert(not MapRegistryScript.is_valid_map("arena_99") and not MapRegistryScript.is_valid_map(""), "Unknown map IDs rejected")
	_assert(MapRegistryScript.get_map_scene("arena_01") == "res://scenes/maps/dustyard/dustyard.tscn", "arena_01 resolves dustyard.tscn")
	_assert(MapRegistryScript.get_map_scene("arena_02") == "res://scenes/maps/snow_base/snow_base.tscn", "arena_02 resolves snow_base.tscn")
	_assert(MapRegistryScript.get_map_scene("arena_99").is_empty(), "Unknown map ID returns empty scene path")
	_assert(not GameStateManager.set_selected_map("arena_99"), "GameStateManager rejects unknown map ID")
	_assert(GameStateManager.set_selected_map("arena_02") and GameStateManager.selected_map_id == "arena_02", "GameStateManager retains arena_02")


func _test_map_select_ui_and_menu_flow() -> void:
	var mm_scene := ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene
	var mm := mm_scene.instantiate()
	add_child(mm)
	await get_tree().process_frame
	_assert(mm.MAP_SELECT_SCENE == "res://scenes/ui/map_select_menu.tscn", "MainMenu targets map_select_menu.tscn")
	_assert(mm.play_button != null and mm.play_button.text == "PLAY", "MainMenu PlayButton text is 'PLAY' (got '%s')" % (mm.play_button.text if mm.play_button != null else ""))
	mm.queue_free()

	var ms_scene := ResourceLoader.load("res://scenes/ui/map_select_menu.tscn") as PackedScene
	var ms := ms_scene.instantiate()
	add_child(ms)
	await get_tree().process_frame

	_assert(ms.dustyard_preview.texture != null and ms.snowbase_preview.texture != null, "Both map preview images loaded")
	_assert(ms.select_map("arena_01") and ms.get_selected_map_id() == "arena_01", "Selecting DUSTYARD retains arena_01")
	_assert(ms.select_map("arena_02") and ms.get_selected_map_id() == "arena_02", "Selecting SNOW BASE retains arena_02")
	_assert(not ms.select_map("invalid_map") and ms.get_selected_map_id() == "arena_02", "Unknown map selection rejected without overwriting")
	_assert(ms.back_button != null and ms.play_button != null, "Back and Play buttons present")
	ms.queue_free()


func _test_offline_both_maps_spawn() -> void:
	var prev_state := GameStateManager.current_state
	GameStateManager.current_state = GameStateManager.State.PLAYING_OFFLINE

	for mid: String in ["arena_01", "arena_02"]:
		PlayerManager.clear_active_players()
		var scene_path := MapRegistryScript.get_map_scene(mid)
		var map := (ResourceLoader.load(scene_path) as PackedScene).instantiate() as ArenaMap
		add_child(map)
		await get_tree().physics_frame
		await get_tree().process_frame
		_assert(map.map_id == mid, "Loaded map_id matches %s" % mid)
		var local_p := PlayerManager.get_local_player()
		_assert(local_p != null, "Local player spawns on %s" % mid)
		var hud := map.get_node_or_null("TouchHUD") as TouchHUD
		_assert(hud != null and hud.visible, "TouchHUD is present and visible on %s" % mid)
		_assert(hud._bound_player == local_p, "TouchHUD bound to local player on %s" % mid)
		_assert(hud.joystick != null and hud.fire_button != null and hud.medkit_button != null and hud.reticle != null and hud.hp_bar != null, "All primary HUD controls initialized on %s" % mid)
		var bot_count := 0
		for p in PlayerManager.get_all_players():
			if p is PlayerController and (p as PlayerController).is_bot:
				bot_count += 1
		_assert(bot_count == 12, "12 bots spawn on %s (got %d)" % [mid, bot_count])
		get_tree().paused = false
		map.queue_free()
		await get_tree().process_frame

	PlayerManager.clear_active_players()
	GameStateManager.current_state = prev_state


func _test_lan_lobby_map_authority() -> void:
	var err_bad := NetworkManager.host_room(7840, 2, "VS-BAD", "TEST", "127.0.0.1", "arena_99")
	_assert(err_bad == ERR_INVALID_PARAMETER, "NetworkManager.host_room rejects unknown map ID")

	var lobby_scene := ResourceLoader.load("res://scenes/ui/lobby_menu.tscn") as PackedScene
	var lobby := lobby_scene.instantiate()
	add_child(lobby)
	await get_tree().process_frame

	_assert(lobby.map_option != null and lobby.map_option.item_count >= 2, "Lobby has DUSTYARD and SNOW BASE options")
	lobby.map_option.select(1) # SNOW BASE
	var err_ok := NetworkManager.host_room(7841, 2, "VS-SB", "TEST", "127.0.0.1", lobby._get_selected_map_id())
	_assert(err_ok == OK and str(NetworkManager.room_info.get("map_id", "")) == "arena_02", "Host room stores authoritative arena_02")
	_assert(not NetworkManager.set_host_map("bad_map") and str(NetworkManager.room_info.get("map_id", "")) == "arena_02", "set_host_map rejects unknown map ID")

	NetworkManager.shutdown_server()
	lobby.queue_free()
	await get_tree().process_frame
