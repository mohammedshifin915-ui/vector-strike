extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_15Test] FAIL: " + msg)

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
	var prev_sh := bool(ConfigManager.get_value("graphics", "shadows_enabled", true))
	var prev_sq := str(ConfigManager.get_value("graphics", "shadow_quality", "low"))
	GameStateManager.is_dedicated_server = false
	GraphicsSettings.reset_thermal_state()

	# 1. Test all 12 map + preset combinations
	var map_fog_colors: Dictionary = {}
	for mid: String in ["arena_01", "arena_02", "arena_03", "arena_04"]:
		var mps := ResourceLoader.load(MapRegistryScript.get_map_scene(mid)) as PackedScene
		_assert(mps != null, "Failed to load %s" % mid)
		if mps == null:
			continue
		var inst := mps.instantiate()
		add_child(inst)
		await get_tree().process_frame

		var we := _find_first(inst, "WorldEnvironment") as WorldEnvironment
		var dl := _find_first(inst, "DirectionalLight3D") as DirectionalLight3D
		var hud := inst.get_node_or_null("TouchHUD") as TouchHUD
		_assert(we != null and we.environment != null, "%s: missing WorldEnvironment" % mid)
		_assert(dl != null, "%s: missing DirectionalLight3D" % mid)
		_assert(hud != null and hud.minimap != null and hud.minimap.visible, "%s: HUD/minimap missing" % mid)

		for preset: String in ["low", "medium", "high"]:
			ConfigManager.set_value("graphics", "shadows_enabled", true, false)
			ConfigManager.set_value("graphics", "shadow_quality", "high" if preset == "high" else "low", false)
			ConfigManager.set_value("graphics", "preset", preset, false)
			GraphicsSettings.apply_from_config()

			var vp := get_viewport()
			var expected_scale := float(GraphicsSettings.PRESETS[preset]["render_scale"])
			_assert(absf(vp.scaling_3d_scale - expected_scale) < 0.01, "%s/%s: render_scale mismatch" % [mid, preset])
			_assert(we.environment.fog_enabled == bool(GraphicsSettings.PRESETS[preset]["fog_enabled"]), "%s/%s: fog_enabled mismatch" % [mid, preset])
			_assert(we.environment.glow_enabled == bool(GraphicsSettings.PRESETS[preset]["glow_enabled"]), "%s/%s: glow_enabled mismatch" % [mid, preset])
			_assert(dl.shadow_enabled == (preset != "low"), "%s/%s: shadow_enabled mismatch" % [mid, preset])

		map_fog_colors[mid] = we.environment.fog_light_color
		inst.queue_free()
		PlayerManager.clear_active_players()
		await get_tree().process_frame

	# Verify distinct map fog/atmosphere colors (not one generic environment)
	_assert(map_fog_colors["arena_01"] != map_fog_colors["arena_02"], "Dustyard and Snow Base should have distinct atmosphere colors")
	_assert(map_fog_colors["arena_03"] != map_fog_colors["arena_04"], "City Arena and Military Base should have distinct atmosphere colors")

	# 2. Verify NO automatic preset switching under sustained FPS drops (Phase 5.15.1)
	for preset_check: String in ["low", "medium", "high"]:
		ConfigManager.set_value("graphics", "preset", preset_check, false)
		GraphicsSettings.reset_thermal_state()
		GraphicsSettings.warning_trigger_sec = 0.25
		GraphicsSettings.warning_clear_sec = 0.40
		var locked_scale := get_viewport().scaling_3d_scale
		for _i in range(20):
			GraphicsSettings.record_frame_sample(0.06) # ~16.6 FPS
		_assert(GraphicsSettings.get_effective_preset() == preset_check, "%s: preset must NOT auto-switch during FPS drops" % preset_check)
		_assert(absf(get_viewport().scaling_3d_scale - locked_scale) < 0.001, "%s: render_scale must NOT change mid-match" % preset_check)
		if preset_check != "low":
			_assert(GraphicsSettings.thermal_warning_active, "%s: advisory thermal warning should activate on sustained low FPS" % preset_check)
		for _i in range(90):
			GraphicsSettings.record_frame_sample(0.016)
		_assert(not GraphicsSettings.thermal_warning_active, "%s: advisory warning should clear when FPS stabilizes" % preset_check)
	GraphicsSettings.reset_thermal_state()

	# 3. SettingsMenu UI & persistence
	var sm := (ResourceLoader.load("res://scenes/ui/settings_menu.tscn") as PackedScene).instantiate() as Control
	add_child(sm)
	await get_tree().process_frame
	sm._quality_option.selected = 0 # low
	sm._on_apply_graphics_pressed()
	_assert(str(ConfigManager.get_value("graphics", "preset", "")) == "low", "SettingsMenu should persist LOW preset")
	_assert(sm._status_label.text.contains("LOW"), "SettingsMenu should display active preset")
	sm.queue_free()
	await get_tree().process_frame

	# Restore original config
	ConfigManager.set_value("graphics", "preset", prev_preset, false)
	ConfigManager.set_value("graphics", "shadows_enabled", prev_sh, false)
	ConfigManager.set_value("graphics", "shadow_quality", prev_sq, true)
	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_15Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
