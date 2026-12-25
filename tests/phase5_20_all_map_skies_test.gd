extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_20Test] FAIL: " + msg)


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

	var map_ids := ["arena_01", "arena_02", "arena_03", "arena_04"]
	var top_colors: Dictionary = {}
	var horizon_colors: Dictionary = {}

	# 1. Verify sky & atmosphere configuration + LOW/MEDIUM/HIGH presets on all 4 maps
	for mid: String in map_ids:
		var scene_path := MapRegistryScript.get_map_scene(mid)
		var mps := ResourceLoader.load(scene_path) as PackedScene
		_assert(mps != null, "%s: failed to load %s" % [mid, scene_path])
		if mps == null:
			continue

		var inst := mps.instantiate()
		add_child(inst)
		await get_tree().process_frame

		var we := _find_first(inst, "WorldEnvironment") as WorldEnvironment
		_assert(we != null and we.environment != null, "%s: missing WorldEnvironment" % mid)
		if we != null and we.environment != null:
			var env := we.environment
			_assert(env.background_mode == Environment.BG_SKY, "%s: background_mode must be BG_SKY (2)" % mid)
			_assert(env.sky != null and env.sky.sky_material is ProceduralSkyMaterial, "%s: missing ProceduralSkyMaterial" % mid)
			_assert(env.fog_sky_affect < 0.2, "%s: fog_sky_affect (%.3f) must be < 0.2 so fog does not wash out sky" % [mid, env.fog_sky_affect])
			_assert(env.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "%s: tonemap_mode must be FILMIC (2)" % mid)

			if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
				var psky := env.sky.sky_material as ProceduralSkyMaterial
				_assert(psky.sky_cover != null, "%s: ProceduralSkyMaterial must have sky_cover cloud texture" % mid)
				top_colors[mid] = psky.sky_top_color
				horizon_colors[mid] = psky.sky_horizon_color

			for preset: String in ["low", "medium", "high"]:
				ConfigManager.set_value("graphics", "preset", preset, false)
				GraphicsSettings.apply_map_graphics(inst, preset)
				_assert(GraphicsSettings.get_effective_preset() == preset, "%s/%s: preset must not auto-switch" % [mid, preset])
				_assert(env.background_mode == Environment.BG_SKY, "%s/%s: background_mode changed unexpectedly" % [mid, preset])
				_assert(env.fog_sky_affect < 0.2, "%s/%s: fog_sky_affect changed unexpectedly" % [mid, preset])
				if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
					var psky_p := env.sky.sky_material as ProceduralSkyMaterial
					_assert(psky_p.sky_cover != null, "%s/%s: sky_cover lost after preset apply" % [mid, preset])

		inst.queue_free()
		PlayerManager.clear_active_players()
		await get_tree().process_frame

	# Verify each map has its own distinct sky palette
	if top_colors.size() == 4:
		_assert(top_colors["arena_01"] != top_colors["arena_02"] or horizon_colors["arena_01"] != horizon_colors["arena_02"], "Dustyard and Snow Base must have distinct skies")
		_assert(top_colors["arena_02"] != top_colors["arena_03"] or horizon_colors["arena_02"] != horizon_colors["arena_03"], "Snow Base and City Arena must have distinct skies")
		_assert(top_colors["arena_03"] != top_colors["arena_04"] or horizon_colors["arena_03"] != horizon_colors["arena_04"], "City Arena and Military Base must have distinct skies")
		_assert(top_colors["arena_01"] != top_colors["arena_04"] or horizon_colors["arena_01"] != horizon_colors["arena_04"], "Dustyard and Military Base must have distinct skies")

	# 2. Verify TDM & FFA (DEATHMATCH) mode loading with skies + HUD intact across all 4 maps
	for mode_val: int in [NetworkProtocol.GameMode.TEAM_DEATHMATCH, NetworkProtocol.GameMode.DEATHMATCH]:
		GameStateManager.set_match_settings({
			"game_mode": mode_val,
			"bot_count": 2,
			"duration_sec": 120.0,
			"kill_limit": 10,
		})
		for mid: String in map_ids:
			var mps2 := ResourceLoader.load(MapRegistryScript.get_map_scene(mid)) as PackedScene
			_assert(mps2 != null, "%s (mode %d): failed to load" % [mid, mode_val])
			if mps2 == null:
				continue
			var inst2 := mps2.instantiate()
			add_child(inst2)
			await get_tree().process_frame

			var we2 := _find_first(inst2, "WorldEnvironment") as WorldEnvironment
			var hud2 := inst2.get_node_or_null("TouchHUD")
			_assert(we2 != null and we2.environment != null and we2.environment.background_mode == Environment.BG_SKY, "%s (mode %d): sky missing" % [mid, mode_val])
			_assert(hud2 != null, "%s (mode %d): TouchHUD missing" % [mid, mode_val])

			inst2.queue_free()
			PlayerManager.clear_active_players()
			await get_tree().process_frame

	# Restore config & state
	GameStateManager.set_match_settings(prev_settings)
	ConfigManager.set_value("graphics", "preset", prev_preset, false)
	GraphicsSettings.apply_from_config()
	GameStateManager.is_dedicated_server = prev_ds

	print("PHASE5_20_ALL_MAP_SKIES_TEST: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
