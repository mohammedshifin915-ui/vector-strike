extends Node

const OUT_SCENE := "res://scenes/maps/military_base/military_base.tscn"

const MAT_RUNWAY := preload("res://resources/materials/military_base/mat_runway_concrete.tres")
const MAT_GRAVEL := preload("res://resources/materials/military_base/mat_base_gravel.tres")
const MAT_OLIVE := preload("res://resources/materials/military_base/mat_olive_armor.tres")
const MAT_CORR := preload("res://resources/materials/military_base/mat_hangar_corrugated.tres")
const MAT_BUNKER := preload("res://resources/materials/military_base/mat_bunker_concrete.tres")
const MAT_RUST := preload("res://resources/materials/military_base/mat_rusted_steel.tres")
const MAT_HAZARD := preload("res://resources/materials/dustyard/mat_hazard_yellow.tres")

const ARENA_SCRIPT := preload("res://scripts/maps/arena_map.gd")
const SPAWN_SCRIPT := preload("res://scripts/maps/spawn_point.gd")
const MATCH_SCRIPT := preload("res://scripts/game_modes/match_manager.gd")
const B := preload("res://tools/phase5_7_prop_builders.gd")

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const BOT_SCENE := preload("res://scenes/bots/enemy_bot.tscn")
const HUD_SCENE := preload("res://scenes/ui/touch_hud.tscn")
const CONTAINER_SCENE := preload("res://scenes/maps/dustyard/props/shipping_container.tscn")
const BARRIER_SCENE := preload("res://scenes/maps/dustyard/props/concrete_barrier.tscn")
const CRATE_SCENE := preload("res://scenes/maps/dustyard/props/industrial_crate.tscn")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/maps/military_base"))
	var root := _build_scene()
	add_child(root)
	await get_tree().process_frame
	var nav := root.get_node("NavigationRegion3D") as NavigationRegion3D
	nav.bake_navigation_mesh(false)
	await get_tree().process_frame
	var hud := root.get_node_or_null("TouchHUD") as CanvasLayer
	if hud != null:
		hud.visible = true

	_set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.queue_free()
	if err != OK:
		push_error("Failed to pack Military Base: %s" % error_string(err))
		get_tree().quit(1)
		return
	err = ResourceSaver.save(packed, OUT_SCENE)
	if err != OK:
		push_error("Failed to save Military Base: %s" % error_string(err))
		get_tree().quit(1)
		return
	print("[MilitaryBaseBuilder] Saved %s (nav_polys=%d)" % [OUT_SCENE, nav.navigation_mesh.get_polygon_count()])
	get_tree().quit(0)


func _build_scene() -> Node3D:
	var root := Node3D.new()
	root.name = "MilitaryBase"
	root.set_script(ARENA_SCRIPT)
	root.map_id = "arena_04"
	root.map_display_name = "MILITARY BASE"
	root.player_scene = PLAYER_SCENE
	root.bot_scene = BOT_SCENE
	root.offline_bot_count = 6
	var wps: Array[Vector3] = [
		Vector3(-58, 0.5, 0), Vector3(-34, 0.5, -28), Vector3(-34, 0.5, 28),
		Vector3(0, 0.5, -42), Vector3(0, 0.5, 0), Vector3(0, 0.5, 42),
		Vector3(34, 0.5, -28), Vector3(34, 0.5, 28), Vector3(58, 0.5, 0),
		Vector3(-24, 4.7, -44), Vector3(24, 4.7, -44), Vector3(0, 0.5, 24),
	]
	root.bot_waypoints = wps

	var trim_mat := B.make_mat(Color(0.22, 0.24, 0.25), 0.72, 0.25)
	var steel_mat := B.make_mat(Color(0.25, 0.28, 0.30), 0.45, 0.75)
	var wood_mat := B.make_mat(Color(0.42, 0.32, 0.20), 0.88, 0.0)
	var glass_mat := B.make_mat(Color(0.16, 0.24, 0.28), 0.14, 0.4)
	var paint_white := B.make_mat(Color(0.84, 0.84, 0.80), 0.85, 0.0)
	var paint_yellow := B.make_mat(Color(0.86, 0.68, 0.18), 0.82, 0.0)
	var lamp_mat := B.make_mat(Color(1.0, 0.92, 0.75), 0.2, 0.0, 1.5)
	var sandbag_mat := B.make_mat(Color(0.56, 0.50, 0.38), 0.95, 0.0)

	# Lighting & Tactical Daylight Atmosphere
	var env_node := WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.44, 0.72)
	sky_mat.sky_horizon_color = Color(0.64, 0.72, 0.78)
	sky_mat.ground_bottom_color = Color(0.20, 0.21, 0.18)
	sky_mat.ground_horizon_color = Color(0.48, 0.50, 0.46)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.52
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.72, 0.76)
	env.fog_density = 0.0020
	env_node.environment = env
	root.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_energy = 1.12
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	root.add_child(sun)

	var nav := NavigationRegion3D.new()
	nav.name = "NavigationRegion3D"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.6
	nav_mesh.agent_height = 1.8
	nav_mesh.agent_max_slope = 45.0
	nav.navigation_mesh = nav_mesh
	root.add_child(nav)

	# Ground Gravel Base (180x150) + Central Concrete Runway Apron
	var ground := StaticBody3D.new()
	ground.name = "BaseGround"
	ground.collision_layer = 1
	nav.add_child(ground)
	B.add_box_mesh(ground, Vector3(180, 1, 150), Vector3(0, -0.5, 0), MAT_GRAVEL)
	B.add_box_collider(ground, Vector3(180, 1, 150), Vector3(0, -0.5, 0))
	B.add_box_mesh(ground, Vector3(148, 0.06, 38), Vector3(0, 0.03, 0), MAT_RUNWAY)
	B.add_box_mesh(ground, Vector3(32, 0.06, 118), Vector3(0, 0.03, 0), MAT_RUNWAY)

	# Runway dashes & Helipad H marking (South-Center apron)
	for rx in range(-66, 70, 10):
		if abs(rx) > 18:
			B.add_box_mesh(ground, Vector3(4.5, 0.02, 0.4), Vector3(float(rx), 0.07, 0.0), paint_yellow)
	B.add_box_mesh(ground, Vector3(1.0, 0.02, 8.0), Vector3(-2.6, 0.07, 28.0), paint_white)
	B.add_box_mesh(ground, Vector3(1.0, 0.02, 8.0), Vector3(2.6, 0.07, 28.0), paint_white)
	B.add_box_mesh(ground, Vector3(5.2, 0.02, 1.0), Vector3(0.0, 0.07, 28.0), paint_white)

	# Perimeter Reinforced Walls + Distant Hills
	var perim := StaticBody3D.new()
	perim.name = "PerimeterBounds"
	perim.collision_layer = 1
	root.add_child(perim)
	for w in [
		[Vector3(0, 4, -76), Vector3(182, 8, 2)],
		[Vector3(0, 4, 76), Vector3(182, 8, 2)],
		[Vector3(-91, 4, 0), Vector3(2, 8, 152)],
		[Vector3(91, 4, 0), Vector3(2, 8, 152)],
	]:
		B.add_box_mesh(perim, w[1], w[0], MAT_BUNKER)
		B.add_box_collider(perim, w[1], w[0])

	var hill_mat := B.make_mat(Color(0.28, 0.30, 0.25), 0.95, 0.0)
	for i in range(8):
		var hx := -115.0 + float(i) * 32.0
		B.add_cyl_mesh(root, 26.0, 22.0 + float(i % 3) * 8.0, Vector3(hx, 9.0, -112), hill_mat, Vector3.ZERO, 6.0)
		B.add_cyl_mesh(root, 24.0, 20.0 + float((i + 1) % 3) * 8.0, Vector3(hx, 8.0, 112), hill_mat, Vector3.ZERO, 5.0)

	# Central Drive-Through Military Hangar (Open East/West Bays, Gabled Roof + Trusses)
	var hangar := StaticBody3D.new()
	hangar.name = "CentralHangar"
	hangar.collision_layer = 1
	hangar.position = Vector3(0, 0.0, 0)
	nav.add_child(hangar)
	for sz in [-9.5, 9.5]:
		B.add_box_mesh(hangar, Vector3(26.0, 7.2, 1.0), Vector3(0, 3.6, sz), MAT_CORR)
		B.add_box_collider(hangar, Vector3(26.0, 7.2, 1.0), Vector3(0, 3.6, sz))
		for bx in [-10.0, -3.5, 3.5, 10.0]:
			B.add_box_mesh(hangar, Vector3(1.1, 7.4, 1.5), Vector3(bx, 3.7, sz), MAT_BUNKER)
	# Gabled pitched roof slopes
	B.add_box_mesh(hangar, Vector3(27.0, 0.45, 11.2), Vector3(0, 8.6, -5.2), MAT_OLIVE, Vector3(-16, 0, 0))
	B.add_box_mesh(hangar, Vector3(27.0, 0.45, 11.2), Vector3(0, 8.6, 5.2), MAT_OLIVE, Vector3(16, 0, 0))
	B.add_box_collider(hangar, Vector3(27.0, 0.6, 20.0), Vector3(0, 8.8, 0))
	# Interior steel trusses & hazard headers
	for tx in [-11.5, -4.0, 4.0, 11.5]:
		B.add_box_mesh(hangar, Vector3(0.45, 0.45, 19.0), Vector3(tx, 7.1, 0), steel_mat)
	for ex in [-12.8, 12.8]:
		B.add_box_mesh(hangar, Vector3(0.5, 1.2, 19.0), Vector3(ex, 6.6, 0), MAT_HAZARD)
	B.add_interior_furniture(hangar, 22.0, 6.8, 16.0, trim_mat, steel_mat, "military")

	# West HQ & Barracks (MilitaryHQ accessible with Operations Room interior)
	B.add_accessible_building(nav, "MilitaryHQ", Vector3(-62, 0.0, -28), Vector3(18, 5.6, 14), 0.0, MAT_BUNKER, trim_mat, glass_mat, MAT_OLIVE, MAT_RUNWAY, "military", true)
	B.add_detailed_building(nav, "WestBarracks", Vector3(-60, 0.0, 28), Vector3(17, 7.2, 12), 0.0, MAT_CORR, trim_mat, glass_mat, MAT_OLIVE, false)

	# East Motor Pool & Command Storage (EastCommand accessible with Command Room interior)
	B.add_accessible_building(nav, "EastCommand", Vector3(62, 0.0, -28), Vector3(18, 5.6, 14), 180.0, MAT_BUNKER, trim_mat, glass_mat, MAT_OLIVE, MAT_RUNWAY, "military", true)
	B.add_detailed_building(nav, "EastStorageBay", Vector3(60, 0.0, 28), Vector3(17, 7.6, 12), 180.0, MAT_CORR, trim_mat, glass_mat, MAT_OLIVE, false)

	# South Communications Center (accessible Comms Room + Radar Dish)
	B.add_accessible_building(nav, "CommsBunker", Vector3(0, 0.0, 52), Vector3(18, 5.2, 12), 180.0, MAT_BUNKER, steel_mat, glass_mat, MAT_OLIVE, MAT_RUNWAY, "military", true)
	B.add_cyl_mesh(nav, 0.45, 5.5, Vector3(4.5, 8.2, 52), steel_mat, Vector3.ZERO, 0.25)
	B.add_cyl_mesh(nav, 2.2, 0.45, Vector3(4.5, 10.9, 51.0), MAT_OLIVE, Vector3(-55, 0, 0), 0.4)

	# North Fuel Depot (3 Cylindrical Tanks) + 2 Elevated Guard Towers
	B.add_fuel_tank(nav, "FuelTank_1", Vector3(-6, 0.0, -48), 90.0, MAT_RUST, steel_mat)
	B.add_fuel_tank(nav, "FuelTank_2", Vector3(6, 0.0, -48), 90.0, MAT_OLIVE, steel_mat)
	B.add_fuel_tank(nav, "FuelTank_3", Vector3(0, 0.0, -56), 90.0, MAT_RUST, steel_mat)

	B.add_guard_tower(nav, "GuardTower_NW", Vector3(-24, 0.0, -44), 0.0, steel_mat, wood_mat, lamp_mat)
	B.add_guard_tower(nav, "GuardTower_NE", Vector3(24, 0.0, -44), 180.0, steel_mat, wood_mat, lamp_mat)

	# Detailed Military Vehicles (Cargo Trucks & Armored APCs)
	B.add_military_vehicle(nav, "Truck_West", Vector3(-34, 0.0, -12), 18.0, MAT_OLIVE, false)
	B.add_military_vehicle(nav, "APC_CenterN", Vector3(-16, 0.0, -24), 78.0, MAT_OLIVE, true)
	B.add_military_vehicle(nav, "APC_CenterS", Vector3(16, 0.0, 24), -102.0, MAT_OLIVE, true)
	B.add_military_vehicle(nav, "Truck_East", Vector3(34, 0.0, 12), -162.0, MAT_OLIVE, false)

	# Shipping Containers, Concrete Barriers, Sandbags & Crates
	for cspot in [
		[Vector3(-32, 0, 22), 0.0], [Vector3(32, 0, -22), 180.0],
		[Vector3(-44, 0, -48), 90.0], [Vector3(44, 0, 48), 90.0],
	]:
		var cont := CONTAINER_SCENE.instantiate() as Node3D
		cont.position = cspot[0]
		cont.rotation_degrees = Vector3(0, cspot[1], 0)
		nav.add_child(cont)

	for bspot in [
		[Vector3(-20, 0, 4), 90.0], [Vector3(20, 0, -4), 90.0],
		[Vector3(-8, 0, 18), 15.0], [Vector3(8, 0, -18), 15.0],
	]:
		var bar := BARRIER_SCENE.instantiate() as Node3D
		bar.position = bspot[0]
		bar.rotation_degrees = Vector3(0, bspot[1], 0)
		nav.add_child(bar)

	# MultiMesh Sandbag Defensive Wall Blocks (Android-friendly)
	var mm_node := MultiMeshInstance3D.new()
	mm_node.name = "SandbagPositions"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sb_mesh := BoxMesh.new()
	sb_mesh.size = Vector3(1.1, 0.45, 0.6)
	mm.mesh = sb_mesh
	mm.instance_count = 16
	var sidx := 0
	for base_x in [-26.0, 26.0]:
		for row in range(2):
			for col in range(4):
				mm.set_instance_transform(sidx, Transform3D(Basis.IDENTITY, Vector3(base_x, 0.25 + float(row) * 0.42, -6.0 + float(col) * 1.15)))
				sidx += 1
	mm_node.multimesh = mm
	mm_node.material_override = sandbag_mat
	root.add_child(mm_node)

	for cpos in [Vector3(-4, 0, -3), Vector3(4, 0, 3), Vector3(-48, 0, 2), Vector3(48, 0, -2)]:
		var cr := CRATE_SCENE.instantiate() as Node3D
		cr.position = cpos
		nav.add_child(cr)

	# 12 Balanced SpawnPoints (6 BLUE West, 6 RED East)
	var spawns := Node3D.new()
	spawns.name = "SpawnPoints"
	root.add_child(spawns)
	var blue_pts := [
		Vector3(-76, 0.3, -14), Vector3(-76, 0.3, 0), Vector3(-76, 0.3, 14),
		Vector3(-52, 0.3, -52), Vector3(-52, 0.3, 52), Vector3(-42, 0.3, 0),
	]
	var red_pts := [
		Vector3(76, 0.3, -14), Vector3(76, 0.3, 0), Vector3(76, 0.3, 14),
		Vector3(52, 0.3, -52), Vector3(52, 0.3, 52), Vector3(42, 0.3, 0),
	]
	for i in range(blue_pts.size()):
		var sp := Marker3D.new()
		sp.name = "BlueSpawn_%d" % (i + 1)
		sp.set_script(SPAWN_SCRIPT)
		sp.team_id = 1
		sp.position = blue_pts[i]
		sp.rotation_degrees = Vector3(0, -90, 0)
		spawns.add_child(sp)
	for i in range(red_pts.size()):
		var sp := Marker3D.new()
		sp.name = "RedSpawn_%d" % (i + 1)
		sp.set_script(SPAWN_SCRIPT)
		sp.team_id = 2
		sp.position = red_pts[i]
		sp.rotation_degrees = Vector3(0, 90, 0)
		spawns.add_child(sp)

	var mmgr := Node.new()
	mmgr.name = "MatchManager"
	mmgr.set_script(MATCH_SCRIPT)
	root.add_child(mmgr)

	var hud := HUD_SCENE.instantiate()
	hud.name = "TouchHUD"
	root.add_child(hud)
	return root


func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		if c.scene_file_path.is_empty():
			_set_owner_recursive(c, owner_node)
