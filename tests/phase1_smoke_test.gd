extends Node
## Headless smoke test validating Phase 1 core scripts, autoloads, scenes, and physics.

func _ready() -> void:
	var errors: Array[String] = []

	var required_scripts := [
		"res://autoload/config_manager.gd",
		"res://autoload/game_state_manager.gd",
		"res://autoload/scene_manager.gd",
		"res://autoload/input_manager.gd",
		"res://autoload/audio_manager.gd",
		"res://autoload/player_manager.gd",
		"res://scripts/core/graphics_settings.gd",
		"res://scripts/core/object_pool.gd",
		"res://scripts/core/main.gd",
		"res://scripts/player/player_controller.gd",
		"res://scripts/camera/third_person_camera.gd",
		"res://scripts/ui/virtual_joystick.gd",
		"res://scripts/ui/touch_look_area.gd",
		"res://scripts/ui/touch_hud.gd",
		"res://scripts/networking/network_protocol.gd",
		"res://scripts/networking/dedicated_server_manager.gd",
		"res://scripts/networking/client_network_manager.gd",
		"res://scripts/networking/supabase_client.gd",
		"res://scripts/matchmaking/matchmaking_service.gd",
		"res://scripts/game_modes/match_manager.gd",
		"res://scripts/bots/bot_config.gd",
		"res://scripts/bots/bot_perception.gd",
		"res://scripts/bots/bot_controller.gd",
		"res://scripts/maps/spawn_point.gd",
		"res://scripts/maps/arena_map.gd",
		"res://scripts/player/character_visual.gd",
		"res://scripts/weapons/weapon_data.gd",
		"res://scripts/weapons/weapon_controller.gd",
		"res://scripts/combat/health_component.gd",
		"res://scripts/combat/combat_resolver.gd",
	]

	for path in required_scripts:
		var res := ResourceLoader.load(path)
		if res == null:
			errors.append("Failed to load script: %s" % path)
		elif res is GDScript and not (res as GDScript).can_instantiate():
			errors.append("Script failed to compile: %s" % path)

	var required_scenes := [
		"res://scenes/main/main.tscn",
		"res://scenes/player/player.tscn",
		"res://scenes/bots/enemy_bot.tscn",
		"res://scenes/ui/touch_hud.tscn",
		"res://scenes/maps/arena_prototype.tscn",
		"res://scenes/maps/dustyard/dustyard_greybox.tscn",
		"res://scenes/maps/dustyard/dustyard.tscn",
		"res://scenes/maps/dustyard/props/shipping_container.tscn",
		"res://scenes/maps/dustyard/props/industrial_crate.tscn",
		"res://scenes/maps/dustyard/props/generator_unit.tscn",
		"res://scenes/maps/dustyard/props/concrete_barrier.tscn",
	]

	for scene_path in required_scenes:
		var packed := ResourceLoader.load(scene_path) as PackedScene
		if packed == null:
			errors.append("Failed to load scene: %s" % scene_path)
		else:
			var inst := packed.instantiate()
			if inst == null:
				errors.append("Failed to instantiate scene: %s" % scene_path)
			else:
				if scene_path.ends_with("player.tscn"):
					add_child(inst)
					var wpn := inst.get_node_or_null("WeaponController")
					var hp := inst.get_node_or_null("HealthComponent")
					if wpn == null or wpn.weapon_loadout.size() != 3:
						errors.append("Player missing 3-weapon loadout.")
					else:
						wpn.switch_weapon(1)
						if wpn.get_current_weapon().weapon_id != "pistol":
							errors.append("Weapon switching to pistol failed.")
					if hp == null:
						errors.append("Player missing HealthComponent.")
					else:
						hp.take_damage(35.0, 99)
						if not is_equal_approx(hp.current_health, 65.0):
							errors.append("HealthComponent damage calculation failed.")
					remove_child(inst)
				elif scene_path.ends_with("dustyard.tscn"):
					var spawns := inst.get_node_or_null("SpawnPoints")
					if spawns == null or spawns.get_child_count() < 12:
						errors.append("DUSTYARD missing expected 12 SpawnPoints.")
					var nav_region := inst.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
					if nav_region == null:
						errors.append("DUSTYARD missing NavigationRegion3D.")
					else:
						for zone_name in ["WarehouseZone", "ContainerYard", "CentralYard", "GeneratorStation", "LoadingDock", "PerimeterBounds"]:
							if nav_region.get_node_or_null(zone_name) == null:
								errors.append("DUSTYARD missing zone: %s" % zone_name)
						var ground_mesh := nav_region.get_node_or_null("DesertGround/MeshInstance3D") as MeshInstance3D
						if ground_mesh == null or not (ground_mesh.mesh is BoxMesh) or (ground_mesh.mesh as BoxMesh).size != Vector3(180, 1, 150):
							errors.append("DUSTYARD ground size is not 180x150.")
						add_child(inst)
						nav_region.bake_navigation_mesh(false)
						if nav_region.navigation_mesh == null or nav_region.navigation_mesh.get_polygon_count() == 0:
							errors.append("DUSTYARD NavigationMesh baked 0 polygons.")
						remove_child(inst)
				inst.free()

	if not NetworkProtocol.is_valid_move_input(Vector2(0.5, -0.5)):
		errors.append("NetworkProtocol.is_valid_move_input failed valid case.")
	if NetworkProtocol.is_valid_move_input(Vector2(5.0, 5.0)):
		errors.append("NetworkProtocol.is_valid_move_input accepted out-of-range vector.")

	if errors.is_empty():
		print("[Phase1SmokeTest] ALL CHECKS PASSED (%d scripts, %d scenes)." % [required_scripts.size(), required_scenes.size()])
		get_tree().quit(0)
	else:
		for err in errors:
			push_error("[Phase1SmokeTest] " + err)
		get_tree().quit(1)
