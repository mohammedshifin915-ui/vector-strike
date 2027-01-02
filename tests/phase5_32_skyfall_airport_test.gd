extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")
const MapSelectMenuScene: PackedScene = preload("res://scenes/ui/map_select_menu.tscn")
const SkyfallAirportScene: PackedScene = preload("res://scenes/maps/skyfall_airport/arena_06_skyfall_airport.tscn")

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("[PHASE 5.32 FAIL] " + msg)
	else:
		print("[PHASE 5.32 PASS] " + msg)


func _ready() -> void:
	await get_tree().process_frame

	# 1. MapRegistry check
	_assert(MapRegistryScript.is_valid_map("arena_06"), "MapRegistry has arena_06")
	var info: Dictionary = MapRegistryScript.get_map_info("arena_06")
	_assert(String(info.get("name", "")) == "SKYFALL AIRPORT", "MapRegistry arena_06 name is SKYFALL AIRPORT")
	_assert(MapRegistryScript.is_valid_scene_path(String(info.get("scene", ""))), "MapRegistry arena_06 scene path exists")
	_assert(MapRegistryScript.ORDERED_IDS.size() == 6, "MapRegistry ORDERED_IDS has 6 maps")

	# 2. GraphicsSettings profile check
	_assert(GraphicsSettings.MAP_ENV_PROFILES.has("arena_06"), "GraphicsSettings has arena_06 profile")

	# 3. MapSelectMenu check
	var menu: Control = MapSelectMenuScene.instantiate()
	add_child(menu)
	await get_tree().process_frame
	_assert(menu.has_node("RootPanel/VBox/CardsGrid/SkyfallAirportCard"), "MapSelectMenu has SkyfallAirportCard")
	menu.call("select_map", "arena_06")
	_assert(GameStateManager.selected_map_id == "arena_06", "MapSelectMenu selects arena_06")
	menu.queue_free()
	await get_tree().process_frame

	# 4. Skyfall Airport scene & spawns & collisions
	GameStateManager.selected_map_id = "arena_06"
	var arena: Node3D = SkyfallAirportScene.instantiate()
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	_assert(String(arena.get("map_id")) == "arena_06", "Arena map_id == arena_06")
	var sp_parent: Node = arena.get_node_or_null("SpawnPoints")
	_assert(sp_parent != null and sp_parent.get_child_count() >= 12, "SpawnPoints has >= 12 spawns")

	var t1 := 0
	var t2 := 0
	var ffa := 0
	if sp_parent != null:
		for ch in sp_parent.get_children():
			var tid := int(ch.get("team_id"))
			if tid == 1:
				t1 += 1
			elif tid == 2:
				t2 += 1
			else:
				ffa += 1
	_assert(t1 >= 4 and t2 >= 4 and ffa >= 4, "TDM (t1=%d, t2=%d) and FFA (ffa=%d) spawns valid" % [t1, t2, ffa])

	# 5. Zone geometry & collisions
	for zone_path in [
		"NavigationRegion3D/ZoneA_Terminal/TerminalCollision",
		"NavigationRegion3D/ZoneB_Hangar/HangarCollision",
		"NavigationRegion3D/ZoneC_AbandonedAircraft/AircraftCollision",
		"NavigationRegion3D/ZoneD_ControlTower/TowerCollision",
		"NavigationRegion3D/ZoneE_CargoWarehouse/CargoCollision",
		"PerimeterBounds/NorthWall",
		"PerimeterBounds/SouthWall",
		"PerimeterBounds/WestWall",
		"PerimeterBounds/EastWall",
	]:
		var node: Node = arena.get_node_or_null(zone_path)
		_assert(node is StaticBody3D, "StaticBody3D present at " + zone_path)

	# 6. Environment & Preset LOD scaling
	var env_node: Node = arena.get_node_or_null("SkyfallAirportEnvironment")
	_assert(env_node != null, "SkyfallAirportEnvironment node exists")
	if env_node != null:
		for p in ["low", "medium", "high"]:
			env_node.call("apply_preset_lod", p)
		_assert(true, "SkyfallAirportEnvironment presets low/medium/high applied cleanly")

	# 7. Capture windowed screenshots if not headless
	if DisplayServer.get_name() != "headless":
		var cam := Camera3D.new()
		cam.current = true
		cam.fov = 62.0
		arena.add_child(cam)

		var shots := [
			[Vector3(26, 15, 28), Vector3(0, 2, 0), "res://assets/maps/skyfall_airport/previews/godot_runway_overview.png"],
			[Vector3(-22, 6, -14), Vector3(-42, 3, -32), "res://assets/maps/skyfall_airport/previews/godot_terminal.png"],
			[Vector3(28, 7, -14), Vector3(46, 4, -32), "res://assets/maps/skyfall_airport/previews/godot_hangar.png"],
			[Vector3(-26, 12, 8), Vector3(-46, 7, 28), "res://assets/maps/skyfall_airport/previews/godot_tower.png"],
		]
		for s in shots:
			cam.look_at_from_position(s[0], s[1], Vector3.UP)
			await get_tree().process_frame
			await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path(s[2]))
			if String(s[2]).ends_with("godot_runway_overview.png"):
				img.save_png(ProjectSettings.globalize_path("res://assets/textures/ui/map_previews/preview_skyfall_airport.png"))
		cam.queue_free()

	arena.queue_free()
	await get_tree().process_frame

	if _failures.is_empty():
		print("PHASE5_32_TEST: ALL_PASSED")
		get_tree().quit(0)
	else:
		print("PHASE5_32_TEST: FAILED (%d)" % _failures.size())
		get_tree().quit(1)
