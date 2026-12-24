extends Node

const OUT_SCENE := "res://scenes/maps/city_arena/city_arena.tscn"

const MAT_ASPHALT := preload("res://resources/materials/city_arena/mat_urban_asphalt.tres")
const MAT_SIDEWALK := preload("res://resources/materials/city_arena/mat_sidewalk_paver.tres")
const MAT_BRICK := preload("res://resources/materials/city_arena/mat_urban_brick.tres")
const MAT_PLASTER := preload("res://resources/materials/city_arena/mat_urban_plaster.tres")
const MAT_SHUTTER := preload("res://resources/materials/city_arena/mat_corrugated_shutter.tres")
const MAT_RUBBLE := preload("res://resources/materials/city_arena/mat_rubble_gravel.tres")
const MAT_HAZARD := preload("res://resources/materials/dustyard/mat_hazard_yellow.tres")

const ARENA_SCRIPT := preload("res://scripts/maps/arena_map.gd")
const SPAWN_SCRIPT := preload("res://scripts/maps/spawn_point.gd")
const MATCH_SCRIPT := preload("res://scripts/game_modes/match_manager.gd")
const B := preload("res://tools/phase5_7_prop_builders.gd")

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const BOT_SCENE := preload("res://scenes/bots/enemy_bot.tscn")
const HUD_SCENE := preload("res://scenes/ui/touch_hud.tscn")
const BARRIER_SCENE := preload("res://scenes/maps/dustyard/props/concrete_barrier.tscn")
const CRATE_SCENE := preload("res://scenes/maps/dustyard/props/industrial_crate.tscn")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/maps/city_arena"))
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
		push_error("Failed to pack City Arena: %s" % error_string(err))
		get_tree().quit(1)
		return
	err = ResourceSaver.save(packed, OUT_SCENE)
	if err != OK:
		push_error("Failed to save City Arena: %s" % error_string(err))
		get_tree().quit(1)
		return
	print("[CityArenaBuilder] Saved %s (nav_polys=%d)" % [OUT_SCENE, nav.navigation_mesh.get_polygon_count()])
	get_tree().quit(0)


func _build_scene() -> Node3D:
	var root := Node3D.new()
	root.name = "CityArena"
	root.set_script(ARENA_SCRIPT)
	root.map_id = "arena_03"
	root.map_display_name = "CITY ARENA"
	root.player_scene = PLAYER_SCENE
	root.bot_scene = BOT_SCENE
	root.offline_bot_count = 6
	var wps: Array[Vector3] = [
		Vector3(-56, 0.5, 0), Vector3(-28, 0.5, -24), Vector3(-28, 0.5, 24),
		Vector3(0, 0.5, -42), Vector3(0, 0.5, 0), Vector3(0, 0.5, 42),
		Vector3(28, 0.5, -24), Vector3(28, 0.5, 24), Vector3(56, 0.5, 0),
		Vector3(-18, 4.3, -46), Vector3(44, 0.5, -36), Vector3(-44, 0.5, 36),
	]
	root.bot_waypoints = wps

	var trim_mat := B.make_mat(Color(0.24, 0.26, 0.30), 0.78, 0.1)
	var glass_mat := B.make_mat(Color(0.18, 0.29, 0.38), 0.12, 0.45)
	var road_paint := B.make_mat(Color(0.86, 0.84, 0.76), 0.85, 0.0)
	var yellow_paint := B.make_mat(Color(0.88, 0.68, 0.18), 0.8, 0.0)
	var pole_mat := B.make_mat(Color(0.22, 0.24, 0.27), 0.55, 0.65)
	var lamp_mat := B.make_mat(Color(1.0, 0.92, 0.74), 0.2, 0.0, 1.4)
	var car_blue := B.make_mat(Color(0.18, 0.30, 0.48), 0.35, 0.4)
	var car_red := B.make_mat(Color(0.52, 0.16, 0.16), 0.38, 0.35)
	var car_taxi := B.make_mat(Color(0.82, 0.62, 0.14), 0.40, 0.25)
	var car_white := B.make_mat(Color(0.76, 0.77, 0.75), 0.45, 0.2)

	# Lighting & Urban Sky
	var env_node := WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.50, 0.82)
	sky_mat.sky_horizon_color = Color(0.68, 0.76, 0.84)
	sky_mat.ground_bottom_color = Color(0.22, 0.22, 0.24)
	sky_mat.ground_horizon_color = Color(0.54, 0.56, 0.58)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.54
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.76, 0.82)
	env.fog_density = 0.0022
	env_node.environment = env
	root.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-42, 32, 0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.96, 0.90)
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

	# Ground Asphalt Base (180x150)
	var ground := StaticBody3D.new()
	ground.name = "UrbanGround"
	ground.collision_layer = 1
	nav.add_child(ground)
	B.add_box_mesh(ground, Vector3(180, 1, 150), Vector3(0, -0.5, 0), MAT_ASPHALT)
	B.add_box_collider(ground, Vector3(180, 1, 150), Vector3(0, -0.5, 0))

	# Sidewalk Quadrants (raised 0.18m curbs)
	var quads := [
		[Vector3(-48, 0.09, -40), Vector3(68, 0.18, 56)],
		[Vector3(48, 0.09, -40), Vector3(68, 0.18, 56)],
		[Vector3(-48, 0.09, 40), Vector3(68, 0.18, 56)],
		[Vector3(48, 0.09, 40), Vector3(68, 0.18, 56)],
	]
	for q in quads:
		B.add_box_mesh(ground, q[1], q[0], MAT_SIDEWALK)
		B.add_box_collider(ground, q[1], q[0])

	# Road markings (lane dashes & crosswalks)
	for x in range(-76, 80, 12):
		if abs(x) > 10:
			B.add_box_mesh(ground, Vector3(5.0, 0.02, 0.35), Vector3(float(x), 0.015, 0.0), yellow_paint)
	for z in range(-64, 68, 12):
		if abs(z) > 10:
			B.add_box_mesh(ground, Vector3(0.35, 0.02, 5.0), Vector3(0.0, 0.015, float(z)), road_paint)
	for s in range(-4, 5):
		B.add_box_mesh(ground, Vector3(3.2, 0.02, 0.55), Vector3(-11.5, 0.018, float(s) * 1.5), road_paint)
		B.add_box_mesh(ground, Vector3(3.2, 0.02, 0.55), Vector3(11.5, 0.018, float(s) * 1.5), road_paint)

	# Perimeter Urban Walls (8m high) + Distant Skyline Silhouettes
	var perim := StaticBody3D.new()
	perim.name = "PerimeterBounds"
	perim.collision_layer = 1
	root.add_child(perim)
	var walls := [
		[Vector3(0, 4, -76), Vector3(182, 8, 2)],
		[Vector3(0, 4, 76), Vector3(182, 8, 2)],
		[Vector3(-91, 4, 0), Vector3(2, 8, 152)],
		[Vector3(91, 4, 0), Vector3(2, 8, 152)],
	]
	for w in walls:
		B.add_box_mesh(perim, w[1], w[0], MAT_BRICK)
		B.add_box_collider(perim, w[1], w[0])

	var skyline_mat := B.make_mat(Color(0.28, 0.31, 0.36), 0.9, 0.0)
	for i in range(10):
		var sx := -110.0 + float(i) * 24.0
		B.add_box_mesh(root, Vector3(16, 22 + (i % 3) * 10, 14), Vector3(sx, 11, -105), skyline_mat)
		B.add_box_mesh(root, Vector3(16, 20 + ((i + 1) % 3) * 9, 14), Vector3(sx, 10, 105), skyline_mat)

	# Detailed City Buildings
	B.add_detailed_building(nav, "WestApartmentA", Vector3(-62, 0.18, -32), Vector3(18, 11.5, 14), 0.0, MAT_BRICK, trim_mat, glass_mat, MAT_SHUTTER, true)
	B.add_detailed_building(nav, "WestStorefrontB", Vector3(-56, 0.18, 34), Vector3(16, 8.2, 13), 0.0, MAT_PLASTER, trim_mat, glass_mat, MAT_SHUTTER, false)
	B.add_detailed_building(nav, "EastOfficeTower", Vector3(60, 0.18, -30), Vector3(18, 14.2, 15), 180.0, MAT_PLASTER, trim_mat, glass_mat, MAT_SHUTTER, true)
	B.add_detailed_building(nav, "EastCommercialB", Vector3(58, 0.18, 34), Vector3(17, 9.5, 14), 180.0, MAT_BRICK, trim_mat, glass_mat, MAT_SHUTTER, true)
	B.add_detailed_building(nav, "NorthMidOffice", Vector3(26, 0.18, -48), Vector3(14, 10.2, 12), 0.0, MAT_PLASTER, trim_mat, glass_mat, MAT_SHUTTER, false)
	B.add_detailed_building(nav, "SouthCornerShop", Vector3(-26, 0.18, 48), Vector3(14, 7.6, 12), 180.0, MAT_BRICK, trim_mat, glass_mat, MAT_SHUTTER, false)

	# North-West Accessible Parking Deck (2-tier with ramp & pillars)
	var deck := StaticBody3D.new()
	deck.name = "ParkingStructure"
	deck.collision_layer = 1
	deck.position = Vector3(-24, 0.18, -46)
	nav.add_child(deck)
	B.add_box_mesh(deck, Vector3(22, 0.5, 14), Vector3(0, 3.8, 0), MAT_SIDEWALK)
	B.add_box_collider(deck, Vector3(22, 0.5, 14), Vector3(0, 3.8, 0))
	for px in [-9.5, 0.0, 9.5]:
		for pz in [-5.8, 5.8]:
			B.add_box_mesh(deck, Vector3(0.85, 3.8, 0.85), Vector3(px, 1.9, pz), trim_mat)
			B.add_box_collider(deck, Vector3(0.85, 3.8, 0.85), Vector3(px, 1.9, pz))
	B.add_box_mesh(deck, Vector3(22, 0.9, 0.25), Vector3(0, 4.45, -6.8), trim_mat)
	B.add_box_collider(deck, Vector3(22, 0.9, 0.25), Vector3(0, 4.45, -6.8))
	B.add_box_mesh(deck, Vector3(10.0, 0.35, 3.4), Vector3(14.5, 1.9, 4.5), MAT_SIDEWALK, Vector3(0, 0, -21.0))
	B.add_box_collider(deck, Vector3(10.0, 0.35, 3.4), Vector3(14.5, 1.9, 4.5), Vector3(0, 0, -21.0))

	# Central Urban Security Checkpoint Booth
	var cp := StaticBody3D.new()
	cp.name = "CentralCheckpoint"
	cp.collision_layer = 1
	cp.position = Vector3(0, 0.0, 0)
	nav.add_child(cp)
	B.add_box_mesh(cp, Vector3(4.2, 2.8, 3.4), Vector3(0, 1.4, 0), MAT_PLASTER)
	B.add_box_collider(cp, Vector3(4.2, 2.8, 3.4), Vector3(0, 1.4, 0))
	B.add_box_mesh(cp, Vector3(6.4, 0.3, 5.4), Vector3(0, 2.95, 0), trim_mat)
	B.add_box_mesh(cp, Vector3(3.2, 1.1, 3.5), Vector3(0, 1.65, 0), glass_mat)

	# Rubble / Damaged Corner (South-East)
	var rubble := StaticBody3D.new()
	rubble.name = "DamagedRubble"
	rubble.collision_layer = 1
	rubble.position = Vector3(26, 0.18, 42)
	nav.add_child(rubble)
	B.add_box_mesh(rubble, Vector3(7.5, 1.4, 5.5), Vector3(0, 0.7, 0), MAT_RUBBLE, Vector3(4, 12, -3))
	B.add_box_collider(rubble, Vector3(7.5, 1.4, 5.5), Vector3(0, 0.7, 0))

	# Detailed Abandoned Vehicles (Cars & Vans)
	B.add_detailed_car(nav, "Car_WestAve", Vector3(-36, 0.0, 4.2), 82.0, car_blue, false)
	B.add_detailed_car(nav, "Van_CenterN", Vector3(-4.5, 0.0, -18.0), 12.0, car_white, true)
	B.add_detailed_car(nav, "Taxi_CenterS", Vector3(5.0, 0.0, 18.5), 172.0, car_taxi, false)
	B.add_detailed_car(nav, "Car_EastAve", Vector3(35, 0.0, -4.5), -96.0, car_red, false)
	B.add_detailed_car(nav, "Van_Parking", Vector3(-26, 4.23, -46), 0.0, car_blue, true)
	B.add_detailed_car(nav, "Car_SouthRoad", Vector3(16, 0.0, 32), 42.0, car_taxi, false)

	# Streetlights along main avenues
	for sx in [-45.0, -18.0, 18.0, 45.0]:
		B.add_streetlight(nav, Vector3(sx, 0.18, -11.5), 0.0, pole_mat, lamp_mat)
		B.add_streetlight(nav, Vector3(sx, 0.18, 11.5), 180.0, pole_mat, lamp_mat)

	# Concrete Barriers & Industrial Crates
	var barrier_spots := [
		[Vector3(-14, 0, -4), 90.0], [Vector3(14, 0, 4), 90.0],
		[Vector3(-4, 0, 12), 0.0], [Vector3(4, 0, -12), 0.0],
		[Vector3(-42, 0.18, -18), 35.0], [Vector3(42, 0.18, 18), -35.0],
	]
	for bspot in barrier_spots:
		var bar := BARRIER_SCENE.instantiate() as Node3D
		bar.position = bspot[0]
		bar.rotation_degrees = Vector3(0, bspot[1], 0)
		nav.add_child(bar)

	for cpos in [Vector3(-22, 0.18, 22), Vector3(22, 0.18, -22), Vector3(-50, 0.18, 4), Vector3(50, 0.18, -4)]:
		var cr := CRATE_SCENE.instantiate() as Node3D
		cr.position = cpos
		nav.add_child(cr)

	# MultiMesh Urban Bollards (low draw calls)
	var mm_node := MultiMeshInstance3D.new()
	mm_node.name = "UrbanBollards"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.13
	b_cyl.bottom_radius = 0.15
	b_cyl.height = 0.95
	mm.mesh = b_cyl
	mm.instance_count = 16
	var idx := 0
	for bx in [-13.5, 13.5]:
		for bz in [-26.0, -20.0, 20.0, 26.0, -34.0, 34.0, -42.0, 42.0]:
			mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(bx, 0.65, bz)))
			idx += 1
	mm_node.multimesh = mm
	mm_node.material_override = MAT_HAZARD
	root.add_child(mm_node)

	# 12 Balanced SpawnPoints (6 BLUE West, 6 RED East)
	var spawns := Node3D.new()
	spawns.name = "SpawnPoints"
	root.add_child(spawns)
	var blue_pts := [
		Vector3(-74, 0.3, -18), Vector3(-74, 0.3, 0), Vector3(-74, 0.3, 18),
		Vector3(-54, 0.3, -52), Vector3(-54, 0.3, 52), Vector3(-42, 0.3, 0),
	]
	var red_pts := [
		Vector3(74, 0.3, -18), Vector3(74, 0.3, 0), Vector3(74, 0.3, 18),
		Vector3(54, 0.3, -52), Vector3(54, 0.3, 52), Vector3(42, 0.3, 0),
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
		_set_owner_recursive(c, owner_node)
