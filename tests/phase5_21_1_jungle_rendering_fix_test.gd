extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_21_1Test] FAIL: " + msg)


func _has_visible_mesh(root: Node) -> bool:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).is_visible_in_tree():
			return true
		for c in cur.get_children():
			stack.append(c)
	return false


func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_state := GameStateManager.current_state
	var prev_settings := GameStateManager.match_settings.duplicate(true)
	GameStateManager.is_dedicated_server = false
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)

	# 1. Verify Jungle Ruins root, geometry, player spawn, visible model, and active camera
	var jr_packed := ResourceLoader.load(MapRegistryScript.get_map_scene("arena_05")) as PackedScene
	_assert(jr_packed != null, "Failed to load arena_05 scene")
	if jr_packed != null:
		var inst := jr_packed.instantiate()
		add_child(inst)
		await get_tree().process_frame
		await get_tree().process_frame

		_assert(inst.get("map_id") == "arena_05", "JungleRuins map_id must be arena_05 (got %s)" % str(inst.get("map_id")))
		_assert(inst.get("player_scene") != null, "JungleRuins player_scene must not be null")
		_assert(inst.get("bot_scene") != null, "JungleRuins bot_scene must not be null")
		_assert((inst as Node3D).is_visible_in_tree(), "JungleRuins root must be visible")

		for req_node: String in ["WorldEnvironment", "SunLight", "NavigationRegion3D", "Trees", "RiverWater", "PerimeterBounds", "SpawnPoints", "TouchHUD"]:
			var n := inst.get_node_or_null(req_node)
			_assert(n != null, "Missing required node: %s" % req_node)
			if n is Node3D:
				_assert((n as Node3D).is_visible_in_tree(), "%s must be visible" % req_node)

		var local_player := PlayerManager.get_local_player()
		_assert(local_player != null, "Local player did not spawn on Jungle Ruins")
		if local_player != null:
			_assert(local_player.is_visible_in_tree(), "Local player must be visible")
			_assert(_has_visible_mesh(local_player), "Local player character visual has no visible MeshInstance3D")
			_assert(local_player.global_position.y >= -0.5 and local_player.global_position.y < 10.0, "Player spawn Y out of range: %.2f" % local_player.global_position.y)

		var active_cam := get_viewport().get_camera_3d()
		_assert(active_cam != null and active_cam.current, "No active Camera3D in viewport when Jungle Ruins starts")

		inst.queue_free()
		PlayerManager.clear_active_players()
		await get_tree().process_frame

	# 2. Verify all 5 map previews load and render in MapSelectMenu
	for mid: String in ["arena_01", "arena_02", "arena_03", "arena_04", "arena_05"]:
		var meta := MapRegistryScript.get_map_info(mid)
		var prev_path := str(meta.get("preview", ""))
		_assert(ResourceLoader.exists(prev_path), "Preview resource missing for %s: %s" % [mid, prev_path])
		var tex := ResourceLoader.load(prev_path) as Texture2D
		_assert(tex != null and tex.get_width() >= 320 and tex.get_height() >= 180, "Invalid preview texture for %s" % mid)

	var ms_packed := ResourceLoader.load("res://scenes/ui/map_select_menu.tscn") as PackedScene
	_assert(ms_packed != null, "Failed to load map_select_menu.tscn")
	if ms_packed != null:
		var ms := ms_packed.instantiate()
		add_child(ms)
		await get_tree().process_frame
		for mid: String in ["arena_01", "arena_02", "arena_03", "arena_04", "arena_05"]:
			_assert(ms.select_map(mid), "MapSelectMenu failed to select %s" % mid)
			var card_name: String = ms.get("CARD_MAP").get(mid, "")
			var grid := ms.get_node_or_null("RootPanel/VBox/CardsGrid")
			var card: Node = grid.get_node_or_null(card_name) if grid != null else null
			var prev_rect: TextureRect = card.get_node_or_null("VBox/Preview") as TextureRect if card != null else null
			_assert(prev_rect != null and prev_rect.texture != null, "MapSelectMenu preview TextureRect empty for %s" % mid)
		ms.queue_free()
		await get_tree().process_frame

	GameStateManager.set_match_settings(prev_settings)
	GameStateManager.transition_to(prev_state)
	GameStateManager.is_dedicated_server = prev_ds

	print("PHASE5_21_1_JUNGLE_RENDERING_FIX_TEST: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
