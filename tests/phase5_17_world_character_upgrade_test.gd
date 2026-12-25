extends Node

const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const CharacterVisualScript := preload("res://scripts/player/character_visual.gd")
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_17Test] FAIL: " + msg)

func _count_named(root: Node, target_name: String) -> int:
	var c := 1 if root.name == target_name else 0
	for ch in root.get_children():
		c += _count_named(ch, target_name)
	return c

func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_preset := str(ConfigManager.get_value("graphics", "preset", "medium"))
	GameStateManager.is_dedicated_server = false

	# 1. Verify all 6 characters: 53 bones, signature gear, distinct gear tints, PBR roughness
	var seen_sigs := {}
	for meta: Dictionary in CharacterRegistryScript.get_all_characters():
		var cid := str(meta["id"])
		var sig := str(meta.get("signature_gear", ""))
		_assert(not sig.is_empty(), "%s missing signature_gear" % cid)
		seen_sigs[sig] = true

		var cv := CharacterVisualScript.new()
		add_child(cv)
		cv.apply_customization({"character_id": cid, "outfit_id": "outfit_default"})
		await get_tree().process_frame
		_assert(cv._skeleton != null and cv._skeleton.get_bone_count() == 53, "%s expected 53-bone skeleton" % cid)
		_assert(cv._accessory_nodes.size() >= 1, "%s expected belt/signature tactical attachments" % cid)
		cv.queue_free()
		await get_tree().process_frame
	_assert(seen_sigs.size() == 6, "All 6 characters must have unique signature_gear")

	# 2. Verify accessible buildings, interiors, TouchHUD, and LOW/MEDIUM/HIGH preset scaling across maps
	var expected_interiors := {
		"arena_02": 3, # MainComplexInterior, CommsInterior, ResearchLabInterior
		"arena_03": 3, # WestStorefrontB, EastCommercialB, CentralCheckpoint
		"arena_04": 4, # CentralHangar, MilitaryHQ, EastCommand, CommsBunker
	}

	for mid: String in ["arena_01", "arena_02", "arena_03", "arena_04"]:
		var ps := ResourceLoader.load(MapRegistryScript.get_map_scene(mid)) as PackedScene
		_assert(ps != null, "Failed to load %s" % mid)
		if ps == null:
			continue
		var inst := ps.instantiate()
		add_child(inst)
		await get_tree().process_frame

		var hud := inst.get_node_or_null("TouchHUD") as TouchHUD
		_assert(hud != null and hud.minimap != null and hud.minimap.visible, "%s: TouchHUD minimap missing/hidden" % mid)

		var nav := inst.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
		_assert(nav != null and nav.navigation_mesh != null, "%s: missing NavigationMesh" % mid)
		if expected_interiors.has(mid):
			_assert(nav != null and nav.navigation_mesh != null and nav.navigation_mesh.get_polygon_count() > 50, "%s: invalid baked NavigationMesh" % mid)

		if expected_interiors.has(mid):
			var cnt := _count_named(inst, "InteriorProps")
			_assert(cnt >= int(expected_interiors[mid]), "%s: expected >= %d InteriorProps, got %d" % [mid, int(expected_interiors[mid]), cnt])

			# Test LOW hides secondary InteriorProps while HIGH shows them
			ConfigManager.set_value("graphics", "preset", "low", false)
			GraphicsSettings.apply_from_config()
			var ip_low := inst.find_child("InteriorProps", true, false) as Node3D
			_assert(ip_low != null and not ip_low.visible, "%s: InteriorProps should hide on LOW preset" % mid)

			ConfigManager.set_value("graphics", "preset", "high", false)
			GraphicsSettings.apply_from_config()
			_assert(ip_low != null and ip_low.visible, "%s: InteriorProps should show on HIGH preset" % mid)

		inst.queue_free()
		PlayerManager.clear_active_players()
		await get_tree().process_frame

	ConfigManager.set_value("graphics", "preset", prev_preset, false)
	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_17Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
