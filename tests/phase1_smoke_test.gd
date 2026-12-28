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
				if scene_path.ends_with("player.tscn") or scene_path.ends_with("enemy_bot.tscn"):
					add_child(inst)
					var vis := inst.get_node_or_null("VisualRoot") as Node3D
					var skel := _find_type(vis, "Skeleton3D") as Skeleton3D
					if skel == null:
						errors.append("%s missing Skeleton3D." % scene_path)
					else:
						var s_scale := skel.global_transform.basis.get_scale()
						if not s_scale.is_equal_approx(Vector3.ONE):
							errors.append("%s Skeleton3D scale %s != (1,1,1)." % [scene_path, s_scale])
						var h_idx := skel.find_bone("Head")
						var f_idx := skel.find_bone("LeftFoot")
						if h_idx == -1 or f_idx == -1:
							errors.append("%s missing Head/LeftFoot bones." % scene_path)
						else:
							var span := (skel.global_transform * skel.get_bone_global_pose(h_idx)).origin.y - (skel.global_transform * skel.get_bone_global_pose(f_idx)).origin.y
							if span < 1.3 or span > 1.9:
								errors.append("%s humanoid span %.2fm out of [1.3, 1.9]." % [scene_path, span])
					var wpn := inst.get_node_or_null("WeaponController")
					if wpn == null or wpn.weapon_loadout.is_empty():
						errors.append("%s missing WeaponController loadout." % scene_path)
					else:
						for slot in range(wpn.weapon_loadout.size()):
							wpn.switch_weapon(slot)
							var active := wpn.get("_active_model") as Node3D
							if active != null:
								var wa := _compute_world_aabb(active)
								var max_d := maxf(wa.size.x, maxf(wa.size.y, wa.size.z))
								if max_d < 0.15 or max_d > 1.2:
									errors.append("%s weapon slot %d max_dim=%.2fm out of [0.15, 1.2]." % [scene_path, slot, max_d])
						if scene_path.ends_with("player.tscn"):
							if wpn.weapon_loadout.size() != 3:
								errors.append("Player missing 3-weapon loadout.")
							wpn.switch_weapon(1)
							if wpn.get_current_weapon().weapon_id != "pistol":
								errors.append("Weapon switching to pistol failed.")
					var hp := inst.get_node_or_null("HealthComponent")
					if hp == null:
						errors.append("%s missing HealthComponent." % scene_path)
					elif scene_path.ends_with("player.tscn"):
						hp.take_damage(35.0, 99)
						if not is_equal_approx(hp.current_health, 165.0):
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


func _find_type(node: Node, type_name: String) -> Node:
	if node == null:
		return null
	if node.is_class(type_name):
		return node
	for c in node.get_children():
		var found := _find_type(c, type_name)
		if found != null:
			return found
	return null


func _compute_world_aabb(root: Node3D) -> AABB:
	var combined := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).visible:
			var mi := cur as MeshInstance3D
			var world_aabb := mi.global_transform * mi.get_aabb()
			if first:
				combined = world_aabb
				first = false
			else:
				combined = combined.merge(world_aabb)
		for c in cur.get_children():
			stack.append(c)
	return combined
