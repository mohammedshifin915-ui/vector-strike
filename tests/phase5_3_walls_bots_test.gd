extends Node

const DUSTYARD_SCENE := preload("res://scenes/maps/dustyard/dustyard.tscn")

var _failures: Array[String] = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase53Test] Starting Phase 5.3 Boundary Walls & Moving Bots suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase53Test] ALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase53Test] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	GameStateManager.is_dedicated_server = false
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	NetworkManager.disconnect_from_match(false)

	var map_inst := DUSTYARD_SCENE.instantiate()
	add_child(map_inst)
	await get_tree().process_frame

	# 1 & 2. Full 8m perimeter wall geometry & collision alignment
	for wall_name: String in ["WallNorth", "WallSouth", "WallWest", "WallEast"]:
		var wall := map_inst.get_node_or_null("NavigationRegion3D/PerimeterBounds/" + wall_name) as StaticBody3D
		_assert(wall != null, "%s must exist" % wall_name)
		var col := wall.get_node_or_null("CollisionShape3D") as CollisionShape3D
		var mi := wall.get_node_or_null("MeshInstance3D") as MeshInstance3D
		_assert(col != null and mi != null, "%s needs CollisionShape3D and MeshInstance3D" % wall_name)
		var col_box := col.shape as BoxShape3D
		var mesh_box := mi.mesh as BoxMesh
		_assert(col_box != null and mesh_box != null, "%s must use BoxShape3D and BoxMesh" % wall_name)
		_assert(is_equal_approx(mesh_box.size.y, 8.0), "%s mesh height must be 8.0m (got %.2f)" % [wall_name, mesh_box.size.y])
		_assert(mesh_box.size.is_equal_approx(col_box.size), "%s mesh size must match collision size" % wall_name)

	# 3. Default bot count = 12 & non-overlapping spawn distribution
	_assert(int(ConfigManager.get_value("gameplay", "offline_bot_count", 0)) == 12, "Default offline_bot_count must be 12")
	var bots: Array[PlayerController] = []
	for c in map_inst.get_children():
		if c is PlayerController and (c as PlayerController).is_bot:
			bots.append(c as PlayerController)
	_assert(bots.size() == 12, "DUSTYARD offline must spawn 12 bots (found %d)" % bots.size())

	var all_actors := PlayerManager.get_all_players()
	_assert(all_actors.size() == 13, "PlayerManager should track 1 player + 12 bots = 13 (found %d)" % all_actors.size())

	var min_spawn_sep := 999.0
	for i in range(all_actors.size()):
		for j in range(i + 1, all_actors.size()):
			var d := (all_actors[i] as Node3D).global_position.distance_to((all_actors[j] as Node3D).global_position)
			min_spawn_sep = minf(min_spawn_sep, d)
	_assert(min_spawn_sep >= 1.5, "Spawns must not overlap (min separation %.2fm)" % min_spawn_sep)

	# 4 & 5. Record bot start positions, simulate ~2.2s, verify active movement across map
	var start_positions: Dictionary = {}
	for b: PlayerController in bots:
		start_positions[b.peer_id] = b.global_position

	for _f in range(132):
		await get_tree().physics_frame

	var moved_count := 0
	for b: PlayerController in bots:
		if b.global_position.distance_to(start_positions[b.peer_id]) >= 1.5:
			moved_count += 1
	_assert(moved_count >= 10, "At least 10/12 bots must actively move >= 1.5m (moved=%d)" % moved_count)

	# 6. Bot stuck recovery check
	var test_bot := bots[0]
	var ai := test_bot.get_node_or_null("BotController") as BotController
	_assert(ai != null, "Bot must have BotController")
	var wp_before := ai._waypoint_index
	ai._enter_recover_stuck()
	_assert(ai.current_state == BotController.AIState.RECOVER_STUCK, "_enter_recover_stuck must enter RECOVER_STUCK")
	_assert(ai._waypoint_index != wp_before, "Stuck recovery must advance waypoint index")

	# 7. Lifecycle cleanup
	map_inst.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_assert(PlayerManager.get_all_players().is_empty(), "All bots and player must unregister on map cleanup")
