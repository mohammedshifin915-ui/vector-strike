extends Node3D

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_12Test] FAIL: " + msg)

func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_bot_cnt := int(GameStateManager.match_settings.get("bot_count", 12))
	GameStateManager.is_dedicated_server = false
	GameStateManager.match_settings["bot_count"] = 0

	var hud := (ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene).instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame

	_assert(hud.minimap != null, "TacticalMinimap missing from TouchHUD")
	_assert(hud.damage_direction != null, "DamageDirectionIndicator missing from TouchHUD")
	var wp := hud.get_node_or_null("Root/WeaponPanel") as Control
	_assert(wp != null and not wp.get_global_rect().intersects(hud.minimap.get_global_rect()), "WeaponPanel overlaps TacticalMinimap")

	# Test all 4 maps for their own TouchHUD minimap/damage_direction/non-overlap and obstacle/bounds extraction
	for mid in ["arena_01", "arena_02", "arena_03", "arena_04"]:
		var mps := ResourceLoader.load(MapRegistryScript.get_map_scene(mid)) as PackedScene
		_assert(mps != null, "Failed to load %s" % mid)
		if mps != null:
			var inst := mps.instantiate()
			add_child(inst)
			await get_tree().process_frame
			var map_hud := inst.get_node_or_null("TouchHUD") as TouchHUD
			_assert(map_hud != null, "%s: TouchHUD missing from map scene" % mid)
			_assert(map_hud != null and map_hud.minimap != null, "%s: TacticalMinimap missing from map TouchHUD" % mid)
			_assert(map_hud != null and map_hud.minimap != null and map_hud.minimap.visible, "%s: TacticalMinimap not visible on map TouchHUD" % mid)
			_assert(map_hud != null and map_hud.damage_direction != null, "%s: DamageDirectionIndicator missing from map TouchHUD" % mid)
			var map_wp := map_hud.get_node_or_null("Root/WeaponPanel") as Control if map_hud != null else null
			_assert(map_wp != null and map_hud.minimap != null and not map_wp.get_global_rect().intersects(map_hud.minimap.get_global_rect()), "%s: WeaponPanel overlaps TacticalMinimap" % mid)
			hud.minimap.configure_for_map(inst)
			_assert(hud.minimap._obstacles.size() > 0, "%s: expected simplified obstacles > 0" % mid)
			_assert(hud.minimap.map_bounds.size.x >= 80.0 and hud.minimap.map_bounds.size.y >= 80.0, "%s: invalid map_bounds %s" % [mid, hud.minimap.map_bounds])
			inst.queue_free()
			PlayerManager.clear_active_players()
			await get_tree().process_frame

	# Test player movement, gunfire direction & edge clamping, team filtering, and damage direction
	var ps := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var local_p := ps.instantiate() as PlayerController
	local_p.peer_id = 1
	local_p.team_id = 1
	local_p.global_position = Vector3(10.0, 0.0, 10.0)
	add_child(local_p)

	var enemy_p := ps.instantiate() as PlayerController
	enemy_p.peer_id = 2
	enemy_p.team_id = 2
	enemy_p.global_position = Vector3(25.0, 0.0, 10.0)
	add_child(enemy_p)

	await get_tree().process_frame
	hud.minimap.bind_player(local_p)
	hud.damage_direction.bind_player(local_p)

	# In-range enemy gunfire (15m East)
	PlayerManager.gunfire_detected.emit(2, Vector3(25.0, 0.0, 10.0), 2)
	_assert(hud.minimap._gunfire_pings.size() == 1, "Enemy gunfire ping not recorded")
	var in_info: Dictionary = hud.minimap.world_to_minimap(Vector3(25.0, 0.0, 10.0))
	_assert(not bool(in_info["edge_clamped"]), "15m ping should be inside radar")

	# Out-of-range enemy gunfire (90m North) -> clamped to edge
	var edge_info: Dictionary = hud.minimap.world_to_minimap(Vector3(10.0, 0.0, -80.0))
	_assert(bool(edge_info["edge_clamped"]), "90m ping should clamp to radar edge")

	# Teammate gunfire ignored in TDM
	PlayerManager.gunfire_detected.emit(3, Vector3(12.0, 0.0, 10.0), 1)
	_assert(hud.minimap._gunfire_pings.size() == 1, "Teammate gunfire should be ignored in TDM")

	# Fade out after ping_duration_sec
	hud.minimap._process(2.0)
	_assert(hud.minimap._gunfire_pings.is_empty(), "Gunfire ping did not fade out")

	# Damage direction indicator
	hud._on_player_damaged(22.0, 2)
	_assert(hud.damage_direction._indicators.size() == 1, "DamageDirectionIndicator did not record attacker")
	hud.damage_direction._process(1.0)
	_assert(hud.damage_direction._indicators.is_empty(), "DamageDirectionIndicator did not fade out")

	# Settings toggle
	ConfigManager.set_value("gameplay", "minimap_enabled", false, false)
	_assert(not hud.minimap.visible, "Minimap should hide when minimap_enabled=false")
	ConfigManager.set_value("gameplay", "minimap_enabled", true, false)
	_assert(hud.minimap.visible, "Minimap should show when minimap_enabled=true")

	GameStateManager.is_dedicated_server = prev_ds
	GameStateManager.match_settings["bot_count"] = prev_bot_cnt
	print("[Phase5_12Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
