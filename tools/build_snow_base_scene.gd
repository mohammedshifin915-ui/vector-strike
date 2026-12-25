extends Node

const OUT_SCENE := "res://scenes/maps/snow_base/snow_base.tscn"

const MAT_SNOW := preload("res://resources/materials/snow_base/mat_snow_ground.tres")
const MAT_PACKED := preload("res://resources/materials/snow_base/mat_packed_snow.tres")
const MAT_CONC := preload("res://resources/materials/snow_base/mat_arctic_concrete.tres")
const MAT_METAL := preload("res://resources/materials/snow_base/mat_arctic_metal.tres")
const MAT_ROCK := preload("res://resources/materials/snow_base/mat_arctic_rock.tres")
const MAT_HAZARD := preload("res://resources/materials/dustyard/mat_hazard_yellow.tres")

const ARENA_SCRIPT := preload("res://scripts/maps/arena_map.gd")
const SPAWN_SCRIPT := preload("res://scripts/maps/spawn_point.gd")
const GFX_SCRIPT := preload("res://scripts/core/graphics_settings.gd")
const MATCH_SCRIPT := preload("res://scripts/game_modes/match_manager.gd")
const ENV_SCRIPT := preload("res://scripts/maps/snow_base_environment.gd")
const B := preload("res://tools/phase5_7_prop_builders.gd")

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const BOT_SCENE := preload("res://scenes/bots/enemy_bot.tscn")
const HUD_SCENE := preload("res://scenes/ui/touch_hud.tscn")
const CONTAINER_SCENE := preload("res://scenes/maps/dustyard/props/shipping_container.tscn")
const CRATE_SCENE := preload("res://scenes/maps/dustyard/props/industrial_crate.tscn")
const BARRIER_SCENE := preload("res://scenes/maps/dustyard/props/concrete_barrier.tscn")

var _mat_warm_window: StandardMaterial3D
var _mat_dark_trim: StandardMaterial3D
var _mat_vehicle_olive: StandardMaterial3D
var _mat_lamp_glow: StandardMaterial3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/maps/snow_base"))
	_init_shared_materials()
	var map_root := _build_scene()
	add_child(map_root)
	await get_tree().process_frame
	var nav := map_root.get_node("NavigationRegion3D") as NavigationRegion3D
	nav.bake_navigation_mesh(false)
	await get_tree().process_frame
	var hud_node := map_root.get_node_or_null("TouchHUD") as CanvasLayer
	if hud_node != null:
		hud_node.visible = true
	var packed := PackedScene.new()
	var err := packed.pack(map_root)
	map_root.queue_free()
	if err != OK:
		push_error("Failed to pack Snow Base: %s" % error_string(err))
		get_tree().quit(1)
		return
	err = ResourceSaver.save(packed, OUT_SCENE)
	if err != OK:
		push_error("Failed to save Snow Base: %s" % error_string(err))
		get_tree().quit(1)
		return
	print("[SnowBaseBuilder] Saved %s (nav_polys=%d)" % [OUT_SCENE, nav.navigation_mesh.get_polygon_count()])
	get_tree().quit(0)


func _init_shared_materials() -> void:
	_mat_warm_window = StandardMaterial3D.new()
	_mat_warm_window.albedo_color = Color(1.0, 0.78, 0.42, 1.0)
	_mat_warm_window.emission_enabled = true
	_mat_warm_window.emission = Color(1.0, 0.72, 0.30, 1.0)
	_mat_warm_window.emission_energy_multiplier = 1.6
	_mat_warm_window.roughness = 0.25

	_mat_dark_trim = StandardMaterial3D.new()
	_mat_dark_trim.albedo_color = Color(0.16, 0.19, 0.23, 1.0)
	_mat_dark_trim.metallic = 0.45
	_mat_dark_trim.roughness = 0.65

	_mat_vehicle_olive = StandardMaterial3D.new()
	_mat_vehicle_olive.albedo_color = Color(0.24, 0.29, 0.25, 1.0)
	_mat_vehicle_olive.metallic = 0.25
	_mat_vehicle_olive.roughness = 0.72

	_mat_lamp_glow = StandardMaterial3D.new()
	_mat_lamp_glow.albedo_color = Color(1.0, 0.90, 0.70, 1.0)
	_mat_lamp_glow.emission_enabled = true
	_mat_lamp_glow.emission = Color(1.0, 0.85, 0.55, 1.0)
	_mat_lamp_glow.emission_energy_multiplier = 2.4


func _build_scene() -> Node3D:
	var root := Node3D.new()
	root.name = "SnowBase"
	root.set_script(ARENA_SCRIPT)
	root.set("map_id", "arena_02")
	root.set("map_display_name", "SNOW BASE")
	root.set("player_scene", PLAYER_SCENE)
	root.set("bot_scene", BOT_SCENE)
	root.set("offline_bot_count", 12)
	var wps: Array[Vector3] = [
		Vector3(-8, 0, 22), Vector3(-8, 0, -22), Vector3(18, 0, 0),
		Vector3(-48, 0, -20), Vector3(-48, 0, -40), Vector3(48, 0, -34),
		Vector3(50, 0, 32), Vector3(-50, 0, 34), Vector3(18, 0, 44),
		Vector3(18, 0, -44), Vector3(-28, 0, 36), Vector3(36, 0, 4),
	]
	root.set("bot_waypoints", wps)

	# WorldEnvironment & Winter Sky
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.34, 0.54, 1.0)
	sky_mat.sky_horizon_color = Color(0.70, 0.79, 0.89, 1.0)
	sky_mat.sky_curve = 0.09
	sky_mat.ground_bottom_color = Color(0.45, 0.52, 0.60, 1.0)
	sky_mat.ground_horizon_color = Color(0.70, 0.79, 0.89, 1.0)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.76, 0.84, 0.96, 1.0)
	env.ambient_light_sky_contribution = 0.68
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.tonemap_white = 1.25
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.74, 0.82, 0.92, 1.0)
	env.fog_density = 0.22
	env.fog_sky_affect = 0.08
	env.fog_depth_begin = 58.0
	env.fog_depth_end = 250.0
	we.environment = env
	_add(root, we)

	var sun := DirectionalLight3D.new()
	sun.name = "WinterSun"
	sun.rotation_degrees = Vector3(-34.0, 42.0, 0.0)
	sun.light_color = Color(0.95, 0.97, 1.0, 1.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 130.0
	_add(root, sun)

	# NavigationRegion3D holds all colliding geometry
	var nav := NavigationRegion3D.new()
	nav.name = "NavigationRegion3D"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.45
	nav_mesh.agent_height = 1.8
	nav_mesh.agent_max_climb = 0.45
	nav_mesh.agent_max_slope = 45.0
	nav.navigation_mesh = nav_mesh
	_add(root, nav)

	# Ground (180 x 150)
	_add_static_box(nav, "SnowGround", Vector3(0, -0.5, 0), Vector3(180, 1, 150), MAT_SNOW)

	# Perimeter Bounds (180 x 150)
	var bounds := Node3D.new()
	bounds.name = "PerimeterBounds"
	_add(nav, bounds)
	_add_static_box(bounds, "WallNorth", Vector3(0, 3.5, -75.75), Vector3(183, 7, 1.5), MAT_ROCK)
	_add_static_box(bounds, "WallSouth", Vector3(0, 3.5, 75.75), Vector3(183, 7, 1.5), MAT_ROCK)
	_add_static_box(bounds, "WallWest", Vector3(-90.75, 3.5, 0), Vector3(1.5, 7, 150), MAT_ROCK)
	_add_static_box(bounds, "WallEast", Vector3(90.75, 3.5, 0), Vector3(1.5, 7, 150), MAT_ROCK)

	# Build 6 distinct areas
	_build_main_military_complex(nav)
	_build_comms_station(nav)
	_build_vehicle_maintenance_area(nav)
	_build_arctic_research_facility(nav)
	_build_storage_supply_zone(nav)
	_build_perimeter_details(nav)

	# NavigationMesh will be baked once added to SceneTree

	# 12 Spawn Points across all 6 zones
	_build_spawn_points(root)

	# Client-only winter environment dressing & snowfall
	var env_art := Node3D.new()
	env_art.name = "SnowBaseEnvironment"
	env_art.set_script(ENV_SCRIPT)
	_add(root, env_art)

	# Core systems
	var mm := Node.new()
	mm.name = "MatchManager"
	mm.set_script(MATCH_SCRIPT)
	_add(root, mm)

	var gfx := Node.new()
	gfx.name = "GraphicsSettings"
	gfx.set_script(GFX_SCRIPT)
	_add(root, gfx)

	var hud := HUD_SCENE.instantiate()
	_add(root, hud)

	_set_owner_recursive(root, root)
	return root


func _build_main_military_complex(parent: Node3D) -> void:
	var z := Node3D.new()
	z.name = "Zone_MainMilitaryComplex"
	_add(parent, z)
	var cx := -8.0
	var cz := 0.0
	# Concrete foundation plinth
	_add_static_box(z, "Foundation", Vector3(cx, 0.15, cz), Vector3(26, 0.3, 22), MAT_CONC)
	# Outer walls with North & South wide entrances (doorways 6m wide) and East/West side doors
	_add_static_box(z, "WallNorthL", Vector3(cx - 8.0, 2.8, cz - 10.0), Vector3(10, 5.2, 0.9), MAT_CONC)
	_add_static_box(z, "WallNorthR", Vector3(cx + 8.0, 2.8, cz - 10.0), Vector3(10, 5.2, 0.9), MAT_CONC)
	_add_static_box(z, "WallSouthL", Vector3(cx - 8.0, 2.8, cz + 10.0), Vector3(10, 5.2, 0.9), MAT_CONC)
	_add_static_box(z, "WallSouthR", Vector3(cx + 8.0, 2.8, cz + 10.0), Vector3(10, 5.2, 0.9), MAT_CONC)
	_add_static_box(z, "WallWestN", Vector3(cx - 12.5, 2.8, cz - 6.0), Vector3(0.9, 5.2, 8), MAT_CONC)
	_add_static_box(z, "WallWestS", Vector3(cx - 12.5, 2.8, cz + 6.0), Vector3(0.9, 5.2, 8), MAT_CONC)
	_add_static_box(z, "WallEastN", Vector3(cx + 12.5, 2.8, cz - 6.0), Vector3(0.9, 5.2, 8), MAT_CONC)
	_add_static_box(z, "WallEastS", Vector3(cx + 12.5, 2.8, cz + 6.0), Vector3(0.9, 5.2, 8), MAT_CONC)
	# Doorway lintels
	_add_static_box(z, "LintelN", Vector3(cx, 4.65, cz - 10.0), Vector3(6, 1.5, 0.9), MAT_METAL)
	_add_static_box(z, "LintelS", Vector3(cx, 4.65, cz + 10.0), Vector3(6, 1.5, 0.9), MAT_METAL)
	# Multi-tiered pitched roof + snow cap
	_add_static_box(z, "RoofDeck", Vector3(cx, 5.65, cz), Vector3(27.2, 0.5, 23.2), MAT_METAL)
	_add_static_box(z, "RoofUpper", Vector3(cx, 6.45, cz), Vector3(18.0, 1.1, 14.0), MAT_METAL)
	_add_static_box(z, "RoofSnowCap", Vector3(cx, 7.12, cz), Vector3(18.2, 0.28, 14.2), MAT_SNOW)
	_add_static_box(z, "RoofSnowRim", Vector3(cx, 5.98, cz), Vector3(27.4, 0.22, 23.4), MAT_SNOW)
	# Warm glowing exterior observation windows + structural buttresses
	for wx: float in [-8.0, 8.0]:
		_add_visual_box(z, "WinN_%s" % wx, Vector3(cx + wx, 3.1, cz - 10.52), Vector3(4.2, 1.5, 0.12), _mat_warm_window)
		_add_visual_box(z, "WinS_%s" % wx, Vector3(cx + wx, 3.1, cz + 10.52), Vector3(4.2, 1.5, 0.12), _mat_warm_window)
	# Exterior HVAC & pipes
	_add_static_box(z, "HVACUnit", Vector3(cx - 10.0, 6.4, cz + 8.0), Vector3(2.8, 1.4, 2.2), _mat_dark_trim)
	_add_visual_box(z, "PipeRun", Vector3(cx - 13.1, 3.6, cz), Vector3(0.25, 0.25, 16.0), _mat_dark_trim)
	# Interior tactical cover + Arctic command facility furniture
	_add_static_box(z, "InnerCoverA", Vector3(cx - 4.5, 0.9, cz), Vector3(3.2, 1.3, 1.2), MAT_METAL)
	_add_static_box(z, "InnerCoverB", Vector3(cx + 4.5, 0.9, cz), Vector3(3.2, 1.3, 1.2), MAT_METAL)
	var main_int := StaticBody3D.new()
	main_int.name = "MainComplexInterior"
	main_int.position = Vector3(cx, 0.15, cz)
	_add(z, main_int)
	B.add_interior_furniture(main_int, 22.0, 5.2, 18.0, MAT_CONC, MAT_METAL, "arctic")
	# Foundation snowdrifts
	_add_visual_box(z, "DriftN", Vector3(cx - 8.0, 0.22, cz - 11.0), Vector3(9.0, 0.45, 1.4), MAT_SNOW)
	_add_visual_box(z, "DriftS", Vector3(cx + 8.0, 0.22, cz + 11.0), Vector3(9.0, 0.45, 1.4), MAT_SNOW)


func _build_comms_station(parent: Node3D) -> void:
	var z := Node3D.new()
	z.name = "Zone_CommsStation"
	_add(parent, z)
	var cx := -50.0
	var cz := -40.0
	# Comms bunker with doorway facing East toward main road
	_add_static_box(z, "CommsBase", Vector3(cx, 0.15, cz), Vector3(16, 0.3, 14), MAT_CONC)
	_add_static_box(z, "CommsWallN", Vector3(cx, 2.3, cz - 6.5), Vector3(16, 4.2, 0.8), MAT_CONC)
	_add_static_box(z, "CommsWallS", Vector3(cx, 2.3, cz + 6.5), Vector3(16, 4.2, 0.8), MAT_CONC)
	_add_static_box(z, "CommsWallW", Vector3(cx - 7.5, 2.3, cz), Vector3(0.8, 4.2, 14), MAT_CONC)
	_add_static_box(z, "CommsWallEN", Vector3(cx + 7.5, 2.3, cz - 4.2), Vector3(0.8, 4.2, 4.8), MAT_CONC)
	_add_static_box(z, "CommsWallES", Vector3(cx + 7.5, 2.3, cz + 4.2), Vector3(0.8, 4.2, 4.8), MAT_CONC)
	_add_static_box(z, "CommsRoof", Vector3(cx, 4.6, cz), Vector3(16.8, 0.5, 14.8), MAT_METAL)
	_add_static_box(z, "CommsSnowCap", Vector3(cx, 4.95, cz), Vector3(16.9, 0.22, 14.9), MAT_SNOW)
	_add_visual_box(z, "CommsWindow", Vector3(cx, 2.6, cz + 6.96), Vector3(5.0, 1.3, 0.12), _mat_warm_window)
	# Tall lattice-style antenna tower + radar dish
	var tx := cx - 4.0
	var tz := cz - 2.0
	_add_static_box(z, "TowerBase", Vector3(tx, 5.8, tz), Vector3(3.0, 2.0, 3.0), _mat_dark_trim)
	_add_static_box(z, "TowerMast", Vector3(tx, 12.5, tz), Vector3(1.1, 13.0, 1.1), MAT_METAL)
	_add_visual_box(z, "TowerCross1", Vector3(tx, 11.0, tz), Vector3(3.6, 0.28, 0.28), MAT_HAZARD)
	_add_visual_box(z, "TowerCross2", Vector3(tx, 15.5, tz), Vector3(2.6, 0.24, 0.24), MAT_HAZARD)
	_add_visual_box(z, "TowerBeacon", Vector3(tx, 19.3, tz), Vector3(0.55, 0.55, 0.55), _mat_lamp_glow)
	# Satellite dish & utility cabinets
	_add_static_box(z, "SatPedestal", Vector3(cx + 3.0, 5.6, cz - 3.0), Vector3(1.2, 1.6, 1.2), _mat_dark_trim)
	_add_static_box(z, "UtilityCab1", Vector3(cx + 10.5, 1.1, cz - 4.0), Vector3(1.8, 2.2, 1.4), MAT_METAL)
	_add_static_box(z, "UtilityCab2", Vector3(cx + 10.5, 1.1, cz + 4.0), Vector3(1.8, 2.2, 1.4), MAT_METAL)
	var comms_int := StaticBody3D.new()
	comms_int.name = "CommsInterior"
	comms_int.position = Vector3(cx, 0.15, cz)
	_add(z, comms_int)
	B.add_interior_furniture(comms_int, 13.0, 4.2, 11.0, MAT_CONC, MAT_METAL, "arctic")


func _build_vehicle_maintenance_area(parent: Node3D) -> void:
	var z := Node3D.new()
	z.name = "Zone_VehicleMaintenance"
	_add(parent, z)
	var cx := 50.0
	var cz := -40.0
	# Open-bay hangar (South & West open bays for drive-through combat)
	_add_static_box(z, "HangarFloor", Vector3(cx, 0.12, cz), Vector3(28, 0.25, 22), MAT_CONC)
	_add_static_box(z, "HangarWallN", Vector3(cx, 3.4, cz - 10.5), Vector3(28, 6.6, 1.0), MAT_METAL)
	_add_static_box(z, "HangarWallE", Vector3(cx + 13.5, 3.4, cz), Vector3(1.0, 6.6, 22), MAT_METAL)
	_add_static_box(z, "HangarPillarSW", Vector3(cx - 13.2, 3.4, cz + 10.2), Vector3(1.4, 6.6, 1.4), _mat_dark_trim)
	_add_static_box(z, "HangarPillarNW", Vector3(cx - 13.2, 3.4, cz - 10.2), Vector3(1.4, 6.6, 1.4), _mat_dark_trim)
	_add_static_box(z, "HangarPillarMid", Vector3(cx, 3.4, cz + 10.2), Vector3(1.4, 6.6, 1.4), _mat_dark_trim)
	# Rolled-up garage door headers
	_add_static_box(z, "DoorHeader1", Vector3(cx - 6.6, 5.8, cz + 10.2), Vector3(11.6, 1.8, 0.7), MAT_HAZARD)
	_add_static_box(z, "DoorHeader2", Vector3(cx + 6.6, 5.8, cz + 10.2), Vector3(11.6, 1.8, 0.7), MAT_HAZARD)
	_add_static_box(z, "HangarRoof", Vector3(cx, 6.9, cz), Vector3(29.2, 0.6, 23.2), MAT_METAL)
	_add_static_box(z, "HangarSnowCap", Vector3(cx, 7.32, cz), Vector3(29.4, 0.28, 23.4), MAT_SNOW)
	# Parked fictional military snow-transport vehicles (one inside, one on apron)
	_build_snow_transport_vehicle(z, "SnowTruck_Inside", Vector3(cx + 5.0, 0.25, cz - 2.0), 0.15)
	_build_snow_transport_vehicle(z, "SnowTruck_Apron", Vector3(cx - 18.0, 0.0, cz + 14.0), -0.45)


func _build_snow_transport_vehicle(parent: Node3D, vname: String, pos: Vector3, rot_y: float) -> void:
	var v := Node3D.new()
	v.name = vname
	v.position = pos
	v.rotation.y = rot_y
	_add(parent, v)
	_add_static_box(v, "Chassis", Vector3(0, 1.0, 0), Vector3(2.8, 1.2, 6.2), _mat_vehicle_olive)
	_add_static_box(v, "Cab", Vector3(0, 2.0, -1.5), Vector3(2.6, 1.3, 2.2), _mat_vehicle_olive)
	_add_visual_box(v, "Windshield", Vector3(0, 2.1, -2.62), Vector3(2.1, 0.7, 0.1), _mat_warm_window)
	_add_static_box(v, "CargoCanopy", Vector3(0, 2.1, 1.4), Vector3(2.6, 1.4, 3.2), MAT_SNOW)
	for wz: float in [-2.0, 0.4, 2.2]:
		_add_visual_box(v, "WheelL_%s" % wz, Vector3(-1.45, 0.5, wz), Vector3(0.45, 1.0, 1.0), _mat_dark_trim)
		_add_visual_box(v, "WheelR_%s" % wz, Vector3(1.45, 0.5, wz), Vector3(0.45, 1.0, 1.0), _mat_dark_trim)


func _build_arctic_research_facility(parent: Node3D) -> void:
	var z := Node3D.new()
	z.name = "Zone_ArcticResearch"
	_add(parent, z)
	var cx := 50.0
	var cz := 38.0
	_add_static_box(z, "LabPad", Vector3(cx, 0.15, cz), Vector3(26, 0.3, 20), MAT_CONC)
	# Lab building with North & West entrances
	_add_static_box(z, "LabWallS", Vector3(cx, 2.6, cz + 8.5), Vector3(22, 4.8, 0.9), MAT_CONC)
	_add_static_box(z, "LabWallE", Vector3(cx + 10.5, 2.6, cz), Vector3(0.9, 4.8, 18), MAT_CONC)
	_add_static_box(z, "LabWallNL", Vector3(cx - 6.8, 2.6, cz - 8.5), Vector3(8.4, 4.8, 0.9), MAT_CONC)
	_add_static_box(z, "LabWallNR", Vector3(cx + 6.8, 2.6, cz - 8.5), Vector3(8.4, 4.8, 0.9), MAT_CONC)
	_add_static_box(z, "LabWallWN", Vector3(cx - 10.5, 2.6, cz - 5.2), Vector3(0.9, 4.8, 6.6), MAT_CONC)
	_add_static_box(z, "LabWallWS", Vector3(cx - 10.5, 2.6, cz + 5.2), Vector3(0.9, 4.8, 6.6), MAT_CONC)
	_add_static_box(z, "LabRoof", Vector3(cx, 5.25, cz), Vector3(23.2, 0.55, 19.2), MAT_METAL)
	_add_static_box(z, "LabRoofSnow", Vector3(cx, 5.65, cz), Vector3(23.4, 0.28, 19.4), MAT_SNOW)
	_add_visual_box(z, "LabWinN", Vector3(cx - 6.8, 2.8, cz - 9.02), Vector3(4.5, 1.4, 0.12), _mat_warm_window)
	_add_visual_box(z, "LabWinW", Vector3(cx - 11.02, 2.8, cz - 5.2), Vector3(0.12, 1.4, 3.6), _mat_warm_window)
	# Cryo/ventilation tanks & elevated observation deck with ramp
	_add_static_box(z, "CryoTank1", Vector3(cx - 14.5, 1.8, cz + 4.0), Vector3(2.4, 3.6, 2.4), MAT_METAL)
	_add_static_box(z, "CryoTank2", Vector3(cx - 14.5, 1.8, cz + 7.5), Vector3(2.4, 3.6, 2.4), MAT_METAL)
	_add_static_box(z, "ObsDeck", Vector3(cx - 17.5, 1.6, cz - 6.0), Vector3(6.0, 0.4, 10.0), MAT_METAL)
	var ramp := _add_static_box(z, "ObsRamp", Vector3(cx - 17.5, 0.85, cz - 14.2), Vector3(3.6, 0.35, 7.2), MAT_CONC)
	ramp.rotation_degrees.x = 13.5
	var lab_int := StaticBody3D.new()
	lab_int.name = "ResearchLabInterior"
	lab_int.position = Vector3(cx, 0.15, cz)
	_add(z, lab_int)
	B.add_interior_furniture(lab_int, 19.0, 4.8, 15.0, MAT_CONC, MAT_METAL, "arctic")


func _build_storage_supply_zone(parent: Node3D) -> void:
	var z := Node3D.new()
	z.name = "Zone_StorageSupply"
	_add(parent, z)
	var cx := -52.0
	var cz := 38.0
	_add_static_box(z, "SupplyPad", Vector3(cx, 0.12, cz), Vector3(28, 0.25, 24), MAT_CONC)
	# Storage Warehouse (open North & East)
	_add_static_box(z, "StoreWallS", Vector3(cx, 2.6, cz + 10.5), Vector3(20, 4.8, 0.9), MAT_METAL)
	_add_static_box(z, "StoreWallW", Vector3(cx - 9.5, 2.6, cz), Vector3(0.9, 4.8, 22), MAT_METAL)
	_add_static_box(z, "StoreRoof", Vector3(cx, 5.2, cz), Vector3(21, 0.5, 23), MAT_METAL)
	_add_static_box(z, "StoreSnowCap", Vector3(cx, 5.58, cz), Vector3(21.2, 0.26, 23.2), MAT_SNOW)
	# Shipping containers & stacked snow-dusted supply crates
	_add_prop(z, CONTAINER_SCENE, Vector3(cx + 18.0, 0.0, cz - 6.0), 0.1)
	_add_prop(z, CONTAINER_SCENE, Vector3(cx + 18.0, 0.0, cz + 6.0), -0.15)
	_add_prop(z, CRATE_SCENE, Vector3(cx - 3.0, 0.15, cz - 2.0), 0.2)
	_add_prop(z, CRATE_SCENE, Vector3(cx + 4.0, 0.15, cz + 3.0), -0.3)
	_add_prop(z, CRATE_SCENE, Vector3(cx + 12.0, 0.0, cz + 12.0), 0.5)


func _build_perimeter_details(parent: Node3D) -> void:
	var z := Node3D.new()
	z.name = "PerimeterAndCover"
	_add(parent, z)
	# Tactical concrete barriers along plowed roads and center lanes
	for bpos: Vector3 in [
		Vector3(6.0, 0.0, -16.0), Vector3(6.0, 0.0, 16.0),
		Vector3(28.0, 0.0, -14.0), Vector3(28.0, 0.0, 14.0),
		Vector3(-28.0, 0.0, -18.0), Vector3(-28.0, 0.0, 18.0),
		Vector3(-34.0, 0.0, -2.0), Vector3(36.0, 0.0, -2.0),
	]:
		_add_prop(z, BARRIER_SCENE, bpos, 0.0 if absf(bpos.x) > 30.0 else PI * 0.5)

	# Streetlights / Floodlight poles along the main plowed road
	for lpos: Vector3 in [
		Vector3(11.0, 0.0, -24.0), Vector3(11.0, 0.0, 24.0),
		Vector3(-34.0, 0.0, -10.0), Vector3(40.0, 0.0, -10.0),
	]:
		_add_static_box(z, "LightPole_%s_%s" % [lpos.x, lpos.z], lpos + Vector3(0, 3.0, 0), Vector3(0.32, 6.0, 0.32), _mat_dark_trim)
		_add_visual_box(z, "LightHead_%s_%s" % [lpos.x, lpos.z], lpos + Vector3(0, 5.8, 0), Vector3(1.1, 0.3, 0.5), _mat_lamp_glow)

	# Road & Directional Signs
	for spos: Vector3 in [Vector3(25.0, 0.0, -9.0), Vector3(-39.0, 0.0, 5.0)]:
		_add_static_box(z, "SignPost_%s" % spos.x, spos + Vector3(0, 1.4, 0), Vector3(0.2, 2.8, 0.2), _mat_dark_trim)
		_add_visual_box(z, "SignBoard_%s" % spos.x, spos + Vector3(0, 2.4, 0), Vector3(1.6, 0.8, 0.12), MAT_HAZARD)


func _build_spawn_points(root: Node3D) -> void:
	var sp_root := Node3D.new()
	sp_root.name = "SpawnPoints"
	_add(root, sp_root)
	var coords := [
		[Vector3(-8.0, 0.35, -5.0), 0.0, 0],     # Main Complex Interior
		[Vector3(-8.0, 0.0, -24.0), 0.0, 1],     # North of Main Complex
		[Vector3(-8.0, 0.0, 24.0), PI, 2],       # South of Main Complex
		[Vector3(-34.0, 0.0, -40.0), -1.2, 1],   # Comms Station East
		[Vector3(-64.0, 0.0, -22.0), 0.4, 1],    # Comms South Approach
		[Vector3(46.0, 0.25, -44.0), 2.8, 1],    # Maintenance Hangar
		[Vector3(24.0, 0.0, -34.0), -1.5, 1],    # Hangar West Road
		[Vector3(36.0, 0.0, 26.0), 0.8, 2],      # Research West Approach
		[Vector3(64.0, 0.0, 22.0), 2.5, 2],      # Research North-East
		[Vector3(-42.0, 0.0, 24.0), 0.5, 2],     # Supply Zone North
		[Vector3(-66.0, 0.0, 48.0), -0.6, 2],    # Supply Zone South-West
		[Vector3(18.0, 0.0, -2.0), 1.57, 0],     # Central Plowed Crossroads
	]
	for i in range(coords.size()):
		var sp := Marker3D.new()
		sp.name = "Spawn_%02d" % (i + 1)
		sp.set_script(SPAWN_SCRIPT)
		sp.position = coords[i][0]
		sp.rotation.y = float(coords[i][1])
		sp.set("team_id", int(coords[i][2]))
		_add(sp_root, sp)


func _add_static_box(parent: Node3D, node_name: String, pos: Vector3, sz: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	col.shape = bs
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	_add(parent, body)
	return body


func _add_visual_box(parent: Node3D, node_name: String, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(parent, mi)


func _add_prop(parent: Node3D, scene: PackedScene, pos: Vector3, rot_y: float) -> void:
	var p := scene.instantiate() as Node3D
	p.position = pos
	p.rotation.y = rot_y
	_add(parent, p)


func _add(parent: Node, child: Node) -> void:
	parent.add_child(child)


func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	if node != owner_node:
		node.owner = owner_node
	for c in node.get_children():
		# Do not take ownership of instanced sub-scenes' internal nodes
		if c.scene_file_path.is_empty():
			_set_owner_recursive(c, owner_node)
		else:
			c.owner = owner_node
