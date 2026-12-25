extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")
const HoloViewScript := preload("res://scripts/replay/holo_battlefield_view.gd")

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_21Test] FAIL: " + msg)


func _find_first(root: Node, cls_name: String) -> Node:
	if root.get_class() == cls_name:
		return root
	for c in root.get_children():
		var f := _find_first(c, cls_name)
		if f != null:
			return f
	return null


func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_preset := str(ConfigManager.get_value("graphics", "preset", "medium"))
	var prev_settings := GameStateManager.match_settings.duplicate(true)
	GameStateManager.is_dedicated_server = false
	GraphicsSettings.reset_thermal_state()

	# 1. MapRegistry & Existing Maps Preserved
	for mid: String in ["arena_01", "arena_02", "arena_03", "arena_04", "arena_05"]:
		_assert(MapRegistryScript.is_valid_map(mid), "MapRegistry missing %s" % mid)
		var scene_p := MapRegistryScript.get_map_scene(mid)
		_assert(ResourceLoader.exists(scene_p), "Scene missing for %s: %s" % [mid, scene_p])
	var info5 := MapRegistryScript.get_map_info("arena_05")
	_assert(str(info5.get("name", "")) == "JUNGLE RUINS", "arena_05 name mismatch")
	_assert(ResourceLoader.exists(str(info5.get("preview", ""))), "arena_05 preview image missing")

	# 2. Verify all 3D models & PBR textures load
	var glbs := [
		"tree_rainforest_tall.glb", "tree_rainforest_lod.glb",
		"tree_broad_canopy.glb", "tree_broad_lod.glb",
		"tree_palm.glb", "tree_palm_lod.glb",
		"tree_ancient_twisted.glb", "tree_fallen.glb", "tree_sapling.glb",
		"foliage_fern.glb", "foliage_bush.glb", "vine_hanging.glb",
		"rock_mossy.glb", "ruin_pillar.glb", "ruin_archway.glb",
		"military_crate.glb", "radio_console.glb",
	]
	for g: String in glbs:
		_assert(ResourceLoader.load("res://assets/models/jungle_ruins/" + g) != null, "Failed loading GLB: %s" % g)

	var texs := [
		"tex_jungle_ground_albedo.png", "tex_jungle_ground_normal.png", "tex_jungle_ground_roughness.png",
		"tex_jungle_soil_albedo.png", "tex_jungle_grass_albedo.png", "tex_moss_rock_albedo.png",
		"tex_tree_bark_albedo.png", "tex_tropical_leaf_albedo.png", "tex_ancient_stone_albedo.png",
		"tex_weathered_concrete_albedo.png", "tex_rusted_metal_albedo.png", "tex_wooden_bridge_albedo.png",
		"tex_riverbed_albedo.png", "tex_water_normal.png",
	]
	for t: String in texs:
		_assert(ResourceLoader.load("res://assets/textures/jungle_ruins/" + t) != null, "Failed loading texture: %s" % t)

	# 3. Instantiate Jungle Ruins and verify Sky, NavMesh, Spawns, Minimap, Presets & LOD
	var packed := ResourceLoader.load(MapRegistryScript.get_map_scene("arena_05")) as PackedScene
	_assert(packed != null, "Failed to load jungle_ruins.tscn")
	if packed != null:
		var inst := packed.instantiate()
		add_child(inst)
		await get_tree().process_frame
		await get_tree().process_frame

		var we := _find_first(inst, "WorldEnvironment") as WorldEnvironment
		_assert(we != null and we.environment != null, "Missing WorldEnvironment")
		if we != null and we.environment != null:
			_assert(we.environment.background_mode == Environment.BG_SKY, "Sky background_mode != BG_SKY")
			_assert(we.environment.fog_sky_affect < 0.2, "fog_sky_affect too high")
			var psky := we.environment.sky.sky_material as ProceduralSkyMaterial
			_assert(psky != null and psky.sky_cover != null, "Missing ProceduralSkyMaterial or sky_cover")

		var nav := inst.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
		_assert(nav != null and nav.navigation_mesh != null, "Missing NavigationRegion3D/NavigationMesh")
		if nav != null and nav.navigation_mesh != null:
			_assert(nav.navigation_mesh.get_polygon_count() > 0, "NavigationMesh has 0 polygons")

		var spawns_node := inst.get_node_or_null("SpawnPoints")
		_assert(spawns_node != null and spawns_node.get_child_count() >= 12, "Expected >= 12 SpawnPoints")

		var jenv := inst.get_node_or_null("JungleRuinsEnvironment")
		_assert(jenv != null, "Missing JungleRuinsEnvironment")
		if jenv != null:
			for preset: String in ["low", "medium", "high"]:
				ConfigManager.set_value("graphics", "preset", preset, false)
				GraphicsSettings.apply_map_graphics(inst, preset)
				jenv.apply_preset_lod(preset)
				_assert(GraphicsSettings.get_effective_preset() == preset, "Preset auto-switched on %s" % preset)
				_assert(jenv._lod_trees.size() > 0 and jenv._high_detail_trees.size() > 0, "Tree LOD arrays empty")
				if not jenv._lod_trees.is_empty():
					_assert(jenv._lod_trees[0].visible == (preset == "low"), "LOD tree visibility mismatch for %s" % preset)
					_assert(jenv._high_detail_trees[0].visible == (preset != "low"), "High tree visibility mismatch for %s" % preset)

		var hud := inst.get_node_or_null("TouchHUD") as TouchHUD
		_assert(hud != null and hud.minimap != null and hud.minimap.visible, "TouchHUD or minimap missing")

		inst.queue_free()
		PlayerManager.clear_active_players()
		await get_tree().process_frame

	# 4. Verify TDM and DEATHMATCH (FFA) loading on arena_05
	for mode_val: int in [NetworkProtocol.GameMode.TEAM_DEATHMATCH, NetworkProtocol.GameMode.DEATHMATCH]:
		GameStateManager.set_match_settings({"game_mode": mode_val, "bot_count": 4, "duration_sec": 120.0, "kill_limit": 10})
		var m_inst := packed.instantiate()
		add_child(m_inst)
		await get_tree().process_frame
		_assert(m_inst.get_node_or_null("TouchHUD") != null, "Mode %d: TouchHUD missing" % mode_val)
		m_inst.queue_free()
		PlayerManager.clear_active_players()
		await get_tree().process_frame

	# 5. Verify MapSelectMenu & HoloBattlefieldView support arena_05
	var ms_packed := ResourceLoader.load("res://scenes/ui/map_select_menu.tscn") as PackedScene
	_assert(ms_packed != null, "Failed to load map_select_menu.tscn")
	if ms_packed != null:
		var ms := ms_packed.instantiate()
		add_child(ms)
		await get_tree().process_frame
		_assert(ms.select_map("arena_05"), "MapSelectMenu failed to select arena_05")
		_assert(ms.get_selected_map_id() == "arena_05", "MapSelectMenu selected_map_id != arena_05")
		ms.queue_free()
		await get_tree().process_frame

	var holo_desc: Dictionary = HoloViewScript._get_or_extract_map_geometry("arena_05")
	_assert(not holo_desc.is_empty() and not (holo_desc.get("blocks", []) as Array).is_empty(), "HoloBattlefieldView failed to extract arena_05 geometry")

	# Restore config & state
	GameStateManager.set_match_settings(prev_settings)
	ConfigManager.set_value("graphics", "preset", prev_preset, false)
	GraphicsSettings.apply_from_config()
	GameStateManager.is_dedicated_server = prev_ds

	print("PHASE5_21_JUNGLE_RUINS_TEST: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
