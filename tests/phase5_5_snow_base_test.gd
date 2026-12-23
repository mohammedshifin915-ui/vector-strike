extends Node3D

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_5SnowBaseTest] FAIL: " + msg)


func _ready() -> void:
	await get_tree().process_frame
	await _test_dedicated_server_mode()
	await _test_client_snow_base_full()
	print("[Phase5_5SnowBaseTest] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_dedicated_server_mode() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = true
	var scene := ResourceLoader.load("res://scenes/maps/snow_base/snow_base.tscn") as PackedScene
	var map := scene.instantiate() as ArenaMap
	map.spawn_local_player_on_ready = false
	add_child(map)
	await get_tree().process_frame

	var env_art := map.get_node_or_null("SnowBaseEnvironment")
	_assert(env_art != null, "SnowBaseEnvironment node exists")
	_assert(env_art.get_child_count() == 0, "Dedicated server skips snow particles & visual dressing (children=%d)" % env_art.get_child_count())
	map.queue_free()
	await get_tree().process_frame
	GameStateManager.is_dedicated_server = prev_ds


func _test_client_snow_base_full() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_state := GameStateManager.current_state
	GameStateManager.is_dedicated_server = false
	GameStateManager.current_state = GameStateManager.State.PLAYING_OFFLINE

	var scene := ResourceLoader.load("res://scenes/maps/snow_base/snow_base.tscn") as PackedScene
	var map := scene.instantiate() as ArenaMap
	add_child(map)
	await get_tree().physics_frame
	await get_tree().process_frame

	_assert(map.map_id == "arena_02" and map.map_display_name == "SNOW BASE", "Map ID is arena_02 and name is SNOW BASE")
	_assert(map.get_node_or_null("WorldEnvironment") != null, "Winter WorldEnvironment present")

	var env_art := map.get_node_or_null("SnowBaseEnvironment")
	_assert(env_art != null and env_art.get_node_or_null("SnowfallParticles") != null, "Client creates SnowfallParticles")
	_assert(env_art.get_node_or_null("SnowyPineTrees") != null, "Client creates SnowyPineTrees MultiMesh")

	var nav := map.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	_assert(nav != null and nav.navigation_mesh != null and nav.navigation_mesh.get_polygon_count() > 100, "NavigationMesh baked (>100 polys, got %d)" % (nav.navigation_mesh.get_polygon_count() if nav != null and nav.navigation_mesh != null else 0))

	# Verify PerimeterBounds & major zone buildings have collision
	_assert(nav.get_node_or_null("PerimeterBounds") != null and nav.get_node("PerimeterBounds").get_child_count() == 4, "PerimeterBounds has 4 boundary walls")
	for zname: String in ["Zone_MainMilitaryComplex", "Zone_CommsStation", "Zone_VehicleMaintenance", "Zone_ArcticResearch", "Zone_StorageSupply"]:
		_assert(nav.get_node_or_null(zname) != null, "Zone %s exists" % zname)

	# Verify all 12 spawn points are clear of geometry & above ground
	var spawns_root := map.get_node_or_null("SpawnPoints")
	_assert(spawns_root != null and spawns_root.get_child_count() == 12, "12 SpawnPoints present")
	var space := get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.6
	for sp in spawns_root.get_children():
		if sp is Node3D:
			var pos := (sp as Node3D).global_position
			var ground_q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 1.0, 0), pos + Vector3(0, -1.5, 0), 1)
			var ghit := space.intersect_ray(ground_q)
			_assert(not ghit.is_empty(), "Spawn %s has solid ground below" % sp.name)
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = cap
			sq.collision_mask = 1
			sq.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0, 1.05, 0))
			_assert(space.intersect_shape(sq, 1).is_empty(), "Spawn %s is clear of building/prop collision" % sp.name)

	# Verify local player & 12 bots spawned with Snow Base waypoints + MatchManager active
	var local_p := PlayerManager.get_local_player() as PlayerController
	_assert(local_p != null, "Local player spawned on SNOW BASE")
	var bots := 0
	var has_sb_wp := false
	for p in PlayerManager.get_all_players():
		if p is PlayerController and (p as PlayerController).is_bot:
			bots += 1
			var bc := (p as Node).get_node_or_null("BotController") as BotController
			if bc != null and bc.waypoints.size() >= 10:
				has_sb_wp = true
	_assert(bots == 12 and has_sb_wp, "12 bots spawned with Snow Base waypoints (bots=%d)" % bots)

	var mm := map.match_manager
	_assert(mm != null and mm.current_phase == NetworkProtocol.MatchPhase.IN_PROGRESS, "MatchManager starts IN_PROGRESS")
	mm.end_match()
	_assert(mm.current_phase == NetworkProtocol.MatchPhase.POST_MATCH, "MatchManager reaches POST_MATCH")

	get_tree().paused = false
	map.queue_free()
	GameStateManager.current_state = prev_state
	GameStateManager.is_dedicated_server = prev_ds
