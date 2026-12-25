extends Node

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
	await _test_map_registry()
	await _test_map_select_menu()
	await _test_lan_host_new_maps()
	await _test_new_maps_with_modes()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_7_MORE_MAPS_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_7_MORE_MAPS_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_map_registry() -> void:
	var maps := MapRegistryScript.get_all_maps()
	_assert(maps.size() >= 4, "MapRegistry should contain at least 4 maps (got %d)" % maps.size())
	for mid in ["arena_01", "arena_02", "arena_03", "arena_04"]:
		_assert(MapRegistryScript.is_valid_map(mid), "MapRegistry missing %s" % mid)
		var meta := MapRegistryScript.get_map_info(mid)
		_assert(ResourceLoader.exists(str(meta.get("scene", ""))), "Scene missing for %s" % mid)
		_assert(ResourceLoader.exists(str(meta.get("preview", ""))), "Preview missing for %s" % mid)


func _test_map_select_menu() -> void:
	var ps := load("res://scenes/ui/map_select_menu.tscn") as PackedScene
	_assert(ps != null, "map_select_menu.tscn must load")
	if ps == null:
		return
	var menu := ps.instantiate()
	add_child(menu)
	await get_tree().process_frame

	for mid in ["arena_01", "arena_02", "arena_03", "arena_04"]:
		_assert(menu.select_map(mid), "MapSelectMenu failed to select %s" % mid)
		_assert(menu.get_selected_map_id() == mid, "Selected map mismatch for %s" % mid)
		_assert(GameStateManager.selected_map_id == mid, "GameStateManager.selected_map_id mismatch for %s" % mid)
		var card_info: Dictionary = menu._cards.get(mid, {})
		_assert(not card_info.is_empty(), "Card entry missing for %s" % mid)
		if not card_info.is_empty():
			var btn := card_info["button"] as Button
			_assert(btn != null and btn.text == "SELECTED", "Select button should show SELECTED for %s" % mid)
			var card := card_info["card"] as PanelContainer
			var prev := card.get_node_or_null("VBox/Preview") as TextureRect
			_assert(prev != null and prev.texture != null, "Preview texture missing for %s" % mid)
	menu.queue_free()


func _test_lan_host_new_maps() -> void:
	var err := NetworkManager.host_room(17790, 4, "P57TEST", "P57 SERVER", "127.0.0.1", "arena_03")
	_assert(err == OK, "host_room failed for arena_03")
	_assert(str(NetworkManager.room_info.get("map_id", "")) == "arena_03", "room_info map_id should be arena_03")
	_assert(NetworkManager.set_host_map("arena_04"), "set_host_map(arena_04) should succeed")
	_assert(str(NetworkManager.room_info.get("map_id", "")) == "arena_04", "room_info map_id should be arena_04")
	NetworkManager.disconnect_from_match(false)


func _test_new_maps_with_modes() -> void:
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy

	var combos := [
		{"map_id": "arena_03", "mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH, "label": "CITY ARENA + TDM"},
		{"map_id": "arena_03", "mode": NetworkProtocol.GameMode.DEATHMATCH, "label": "CITY ARENA + FFA"},
		{"map_id": "arena_04", "mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH, "label": "MILITARY BASE + TDM"},
		{"map_id": "arena_04", "mode": NetworkProtocol.GameMode.DEATHMATCH, "label": "MILITARY BASE + FFA"},
	]
	for combo: Dictionary in combos:
		var mid := str(combo["map_id"])
		var gm := int(combo["mode"])
		var label := str(combo["label"])
		GameStateManager.set_selected_map(mid)
		GameStateManager.set_match_settings({
			"game_mode": gm,
			"duration_sec": 180.0,
			"kill_limit": 25,
			"bot_count": 3,
			"bot_difficulty": "MEDIUM",
			"friendly_fire": false,
		})
		GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
		await SceneManager.change_scene(MapRegistryScript.get_map_scene(mid))
		await get_tree().process_frame
		await get_tree().process_frame

		var cur := get_tree().current_scene as ArenaMap
		_assert(cur != null and cur.map_id == mid, "%s: ArenaMap failed to load" % label)
		var nav := cur.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
		_assert(nav != null and nav.navigation_mesh != null and nav.navigation_mesh.get_polygon_count() > 100, "%s: Baked navmesh missing" % label)
		var spawns := cur.get_node_or_null("SpawnPoints")
		_assert(spawns != null and spawns.get_child_count() >= 12, "%s: Expected >=12 SpawnPoints" % label)
		var hud := cur.get_node_or_null("TouchHUD")
		_assert(hud != null and hud.visible, "%s: TouchHUD must be visible" % label)
		var players := PlayerManager.get_all_players()
		_assert(players.size() == 4, "%s: Expected 4 actors (1 player + 3 bots), got %d" % [label, players.size()])
		if gm == NetworkProtocol.GameMode.TEAM_DEATHMATCH:
			var blue := 0
			var red := 0
			for p in players:
				if p.team_id == 1:
					blue += 1
				elif p.team_id == 2:
					red += 1
			_assert(blue == 2 and red == 2, "%s: Expected 2 BLUE / 2 RED (got %d/%d)" % [label, blue, red])
		else:
			for p in players:
				_assert(p.team_id == 0, "%s: Expected team_id == 0 in FFA" % label)
