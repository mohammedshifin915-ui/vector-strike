extends Node

const LOBBY_SCENE := preload("res://scenes/ui/lobby_menu.tscn")
const DUSTYARD_SCENE := preload("res://scenes/maps/dustyard/dustyard.tscn")
const SupabaseServerReporterScript := preload("res://scripts/networking/supabase_server_reporter.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var root := get_tree().root
	get_parent().call_deferred("remove_child", self)
	root.call_deferred("add_child", self)
	print("[Phase49Test] Starting Phase 4.9 Deployment Readiness & UX test suite...")
	await get_tree().process_frame
	await _run_tests()
	if _failures.is_empty():
		print("[Phase49Test] ALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			push_error("[Phase49Test] FAIL: %s" % f)
		get_tree().quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _run_tests() -> void:
	# 1. Server reporter client-safety & upsert configuration
	GameStateManager.is_dedicated_server = false
	var reporter: Node = SupabaseServerReporterScript.new()
	add_child(reporter)
	await get_tree().process_frame
	_assert(not reporter.is_reporter_enabled(), "SupabaseServerReporter must remain disabled on clients")
	reporter.queue_free()

	var reporter_src := FileAccess.get_file_as_string("res://scripts/networking/supabase_server_reporter.gd")
	_assert(reporter_src.contains("on_conflict=join_code"), "register_lobby must upsert on join_code")
	_assert(reporter_src.contains("resolution=merge-duplicates"), "register_lobby must use merge-duplicates header")

	# 2. LobbyMenu loading, empty-room, error/retry & LAN fallback
	var lobby := LOBBY_SCENE.instantiate()
	add_child(lobby)
	await get_tree().process_frame

	lobby._on_rooms_listed([])
	_assert(lobby.online_rooms_list.item_count == 1, "Empty rooms list should show 1 helper item")
	_assert(lobby.online_rooms_list.get_item_text(0).contains("No active online servers"), "Empty state text should explain LAN fallback")
	_assert(lobby.join_selected_button.disabled, "Join Selected must stay disabled on empty list")
	_assert(lobby.refresh_rooms_button.text == "REFRESH", "Refresh button should reset to REFRESH")

	lobby._on_room_lookup_failed("Matchmaking server unavailable (HTTP 0).")
	_assert(lobby.refresh_rooms_button.text == "RETRY", "Lookup failure should switch button to RETRY")
	_assert(lobby.status_label.text.contains("LAN IP join still available"), "Error status should remind user LAN IP works")
	_assert(not lobby.create_button.disabled and not lobby.join_button.disabled, "LAN Create/Join buttons must stay enabled if online discovery fails")

	lobby.queue_free()
	await get_tree().process_frame

	# 3. DUSTYARD West/East flank barriers + 12 spawns + navmesh
	var map_inst := DUSTYARD_SCENE.instantiate()
	add_child(map_inst)
	await get_tree().process_frame
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/WestFlankBarrier") != null, "WestFlankBarrier must exist")
	_assert(map_inst.get_node_or_null("NavigationRegion3D/CentralYard/EastFlankBarrier") != null, "EastFlankBarrier must exist")
	_assert(map_inst._spawn_points.size() == 12, "DUSTYARD must preserve 12 spawn points")
	map_inst.queue_free()
	await get_tree().process_frame
