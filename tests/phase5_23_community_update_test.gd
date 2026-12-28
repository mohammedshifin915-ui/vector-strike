extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")
const LootManagerScript := preload("res://scripts/loot/loot_manager.gd")
const WeaponRegistryScript := preload("res://scripts/weapons/weapon_registry.gd")
const LanDiscoveryScript := preload("res://scripts/networking/lan_discovery.gd")
const MatchManagerScript := preload("res://scripts/game_modes/match_manager.gd")
const PlayerScene := preload("res://scenes/player/player.tscn")

var _failures: Array[String] = []
var _prev_dedicated: bool = false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: %s" % msg)


func _ready() -> void:
	_prev_dedicated = GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	call_deferred("_run_all")


func _run_all() -> void:
	await _test_map_collisions_and_entrances()
	await _test_prone_collision_blocking()
	await _test_lobby_responsive_layout()
	await _test_loot_medkit_support()
	await _test_health_200()
	await _test_lan_discovery()
	await _test_names_scoreboard_and_tags()

	GameStateManager.is_dedicated_server = _prev_dedicated
	if _failures.is_empty():
		print("PHASE5_23_COMMUNITY_UPDATE_TEST: ALL PASS")
		get_tree().quit(0)
	else:
		print("PHASE5_23_COMMUNITY_UPDATE_TEST: FAILED (%d)" % _failures.size())
		for f in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _test_map_collisions_and_entrances() -> void:
	for map_info: Dictionary in MapRegistryScript.get_all_maps():
		var mid := str(map_info["id"])
		var mpath := str(map_info.get("scene", map_info.get("scene_path", "")))
		var ps := ResourceLoader.load(mpath) as PackedScene
		_assert(ps != null, "Failed to load map %s" % mid)
		if ps == null:
			continue
		var map_node := ps.instantiate() as ArenaMap
		map_node.spawn_local_player_on_ready = false
		add_child(map_node)
		await get_tree().process_frame
		var repair_root := map_node.get_node_or_null("MapCollisionRepairRoot") as StaticBody3D
		_assert(repair_root != null, "%s missing MapCollisionRepairRoot" % mid)
		if mid == "arena_05" and repair_root != null:
			_assert(repair_root.get_child_count() >= 15, "arena_05 expected archway + ramp colliders, got %d" % repair_root.get_child_count())

		# Verify solid wall collision & smooth walkable floor on snow_base CommsBase entrance
		if mid == "arena_02":
			var walker := CharacterBody3D.new()
			walker.collision_layer = 2
			walker.collision_mask = 5
			var cs := CollisionShape3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.4
			cap.height = 1.8
			cs.shape = cap
			cs.position = Vector3(0, 0.9, 0)
			walker.add_child(cs)
			map_node.add_child(walker)
			# 1) Verify solid wall blocks walker at CommsWallS (-50, -33.5)
			walker.global_position = Vector3(-50.0, 0.05, -31.2)
			for _i in range(30):
				walker.velocity = Vector3(0.0, -9.8 * 0.016, -6.0)
				walker.move_and_slide()
				await get_tree().physics_frame
			_assert(walker.global_position.z > -33.2, "arena_02 solid CommsWallS failed to block walker (pos=%s)" % str(walker.global_position))

			# 2) Walk through East doorway (-40.2, 0.05, -40.0) into CommsBase (-44.0, -40.0) without jumping
			walker.global_position = Vector3(-40.2, 0.05, -40.0)
			for _i in range(60):
				walker.velocity = Vector3(-6.0, -9.8 * 0.016, 0.0)
				walker.move_and_slide()
				await get_tree().physics_frame
			_assert(walker.global_position.y >= 0.28 and walker.global_position.x < -43.0, "arena_02 walker failed to walk through East doorway onto CommsBase without jumping (pos=%s)" % str(walker.global_position))
			walker.queue_free()

		map_node.queue_free()
		await get_tree().process_frame


func _test_prone_collision_blocking() -> void:
	var ps := ResourceLoader.load("res://scenes/maps/snow_base/snow_base.tscn") as PackedScene
	var map_node := ps.instantiate() as ArenaMap
	map_node.spawn_local_player_on_ready = false
	add_child(map_node)
	await get_tree().process_frame

	var p := PlayerScene.instantiate() as PlayerController
	p.peer_id = 77
	map_node.add_child(p)
	p.global_position = Vector3(-50.0, 0.05, -31.2)
	await get_tree().process_frame
	_assert(p._prone_collider != null and p._prone_collider.disabled, "ProneBodyCollider should be disabled when standing")
	_assert(p.request_posture(PlayerController.Posture.PRONE, true), "Player should enter PRONE")
	_assert(not p._prone_collider.disabled, "ProneBodyCollider must be enabled when PRONE")

	# Crawl toward solid CommsWallS (-50, -33.5); prone body (~0.71m half-length) must stop before wall face
	for _i in range(45):
		p.velocity = Vector3(0.0, -9.8 * 0.016, -2.5)
		p.move_and_slide()
		await get_tree().physics_frame
	_assert(p.global_position.z > -33.1, "Prone player penetrated solid CommsWallS (z=%.3f)" % p.global_position.z)

	map_node.queue_free()
	await get_tree().process_frame


func _test_lobby_responsive_layout() -> void:
	var lobby_ps := ResourceLoader.load("res://scenes/ui/lobby_menu.tscn") as PackedScene
	for sz: Vector2 in [Vector2(1280, 720), Vector2(800, 480)]:
		var host_ctrl := Control.new()
		host_ctrl.position = Vector2.ZERO
		host_ctrl.size = sz
		add_child(host_ctrl)
		var lobby := lobby_ps.instantiate() as Control
		host_ctrl.add_child(lobby)
		await get_tree().process_frame
		await get_tree().process_frame
		for btn_name: String in ["ReadyButton", "StartButton", "BackButton"]:
			var btn := lobby.get_node_or_null("RootPanel/VBox/ActionRow/" + btn_name) as Control
			_assert(btn != null and btn.visible, "Missing %s in LobbyMenu" % btn_name)
			if btn != null:
				var r := btn.get_global_rect()
				_assert(r.position.y >= 0.0 and r.end.y <= sz.y + 1.0, "%s clipped at %s (rect=%s)" % [btn_name, str(sz), str(r)])
		host_ctrl.queue_free()
		await get_tree().process_frame


func _test_loot_medkit_support() -> void:
	var lm := LootManagerScript.new()
	add_child(lm)

	var victim := PlayerScene.instantiate() as PlayerController
	victim.peer_id = 50
	add_child(victim)
	await get_tree().process_frame
	victim.medkit_count = 2
	var drop := lm.spawn_death_loot(victim)
	_assert(drop != null, "Expected death loot drop")
	if drop != null:
		var found_mk := -1
		for item: Dictionary in drop.get_available_items():
			if str(item.get("item_type", "")) == "medkit":
				found_mk = int(item.get("index", -1))
				_assert(int(item.get("count", 0)) == 2, "Expected 2 medkits in drop")
		_assert(found_mk >= 0, "Expected medkit item in death loot")

		var picker := PlayerScene.instantiate() as PlayerController
		picker.peer_id = 51
		add_child(picker)
		await get_tree().process_frame
		picker.medkit_count = 1
		picker.global_position = drop.global_position

		var ok1 := lm.request_pickup(picker, drop.loot_id, found_mk)
		_assert(ok1, "First medkit pickup should succeed")
		_assert(picker.medkit_count == 3, "Expected picker medkit_count=3, got %d" % picker.medkit_count)
		var ok2 := lm.request_pickup(picker, drop.loot_id, found_mk)
		_assert(not ok2, "Duplicate medkit pickup must be rejected")
		picker.queue_free()

	# Victim with 0 medkits must NOT create a fake medkit drop
	var victim_empty := PlayerScene.instantiate() as PlayerController
	victim_empty.peer_id = 52
	add_child(victim_empty)
	await get_tree().process_frame
	victim_empty.medkit_count = 0
	var drop2 := lm.spawn_death_loot(victim_empty)
	_assert(drop2 != null, "Expected weapon-only loot drop")
	if drop2 != null:
		for item: Dictionary in drop2.get_available_items():
			_assert(str(item.get("item_type", "weapon")) != "medkit", "Must not create fake medkit drop when victim has 0 medkits")

	victim.queue_free()
	victim_empty.queue_free()
	lm.queue_free()
	await get_tree().process_frame


func _test_health_200() -> void:
	var p := PlayerScene.instantiate() as PlayerController
	p.peer_id = 60
	add_child(p)
	await get_tree().process_frame
	_assert(is_equal_approx(p.health_component.max_health, 200.0), "Expected max_health=200, got %.1f" % p.health_component.max_health)
	_assert(is_equal_approx(p.health_component.current_health, 200.0), "Expected initial current_health=200, got %.1f" % p.health_component.current_health)

	p.health_component._protection_timer = 0.0
	p.health_component.take_damage(120.0, 99)
	_assert(not p.health_component.is_dead, "Player should survive 120 damage with 200 HP")
	_assert(is_equal_approx(p.health_component.current_health, 80.0), "Expected 80 HP after 120 damage, got %.1f" % p.health_component.current_health)

	p.health_component.heal(150.0)
	_assert(is_equal_approx(p.health_component.current_health, 200.0), "Healing must clamp to 200 HP, got %.1f" % p.health_component.current_health)

	p.health_component.take_damage(200.0, 99)
	_assert(p.health_component.is_dead, "Player should die after 200 damage")
	p.health_component.reset_health()
	_assert(not p.health_component.is_dead and is_equal_approx(p.health_component.current_health, 200.0), "Respawn must restore 200 HP")
	p.queue_free()
	await get_tree().process_frame


func _test_lan_discovery() -> void:
	var test_port := 17778
	var listener := LanDiscoveryScript.new()
	add_child(listener)
	var err := listener.start_listening(test_port)
	_assert(err == OK, "LanDiscovery listener failed to bind port %d (%d)" % [test_port, err])

	# Simulate 2 distinct LAN hosts broadcasting + stale expiry + closing packet
	var p1 := JSON.stringify({
		"magic": LanDiscoveryScript.MAGIC,
		"host_uid": "host_A",
		"room_id": "VS-1001",
		"server_name": "ALPHA ROOM",
		"port": 7777,
		"map_id": "arena_01",
		"map_name": "DUSTYARD",
		"game_mode": 1,
		"current_players": 1,
		"max_players": 4,
		"in_match": false,
		"closing": false,
	})
	var p2 := JSON.stringify({
		"magic": LanDiscoveryScript.MAGIC,
		"host_uid": "host_B",
		"room_id": "VS-2002",
		"server_name": "BRAVO ROOM",
		"port": 7779,
		"map_id": "arena_02",
		"map_name": "SNOW BASE",
		"game_mode": 0,
		"current_players": 2,
		"max_players": 8,
		"in_match": false,
		"closing": false,
	})
	_assert(listener.process_raw_packet(p1, "192.168.1.10", 100.0), "Failed to process host_A packet")
	_assert(listener.process_raw_packet(p2, "192.168.1.11", 100.0), "Failed to process host_B packet")
	_assert(listener.get_discovered_rooms().size() == 2, "Expected 2 distinct LAN rooms")

	# Stale expiry removes host_A if not refreshed after STALE_TIMEOUT_SEC
	listener.process_raw_packet(p2, "192.168.1.11", 105.0)
	listener._prune_stale_rooms(105.0)
	_assert(listener.get_discovered_rooms().size() == 1, "Stale room host_A should expire")

	# Closing packet removes host_B immediately
	var p2_close := JSON.stringify({"magic": LanDiscoveryScript.MAGIC, "host_uid": "host_B", "port": 7779, "closing": true})
	listener.process_raw_packet(p2_close, "192.168.1.11", 105.5)
	_assert(listener.get_discovered_rooms().is_empty(), "Closing packet should remove host_B")

	listener.stop_listening()
	listener.queue_free()

	# Real UDP socket loopback discovery test
	var udp_port := 17779
	var host_disc := LanDiscoveryScript.new()
	var client_disc := LanDiscoveryScript.new()
	add_child(host_disc)
	add_child(client_disc)
	_assert(client_disc.start_listening(udp_port) == OK, "Client failed to bind UDP %d" % udp_port)
	host_disc.start_hosting_broadcast({"room_id": "VS-UDP1", "server_name": "UDP TEST", "port": 7777, "map_id": "arena_01", "map_name": "DUSTYARD", "game_mode": 1, "max_players": 4, "lan_ip": "192.168.1.50"}, 1, udp_port)
	for _i in range(25):
		await get_tree().create_timer(0.05).timeout
		if not client_disc.get_discovered_rooms().is_empty():
			break
	var udp_rooms := client_disc.get_discovered_rooms()
	_assert(udp_rooms.size() == 1 and str(udp_rooms[0].get("room_id", "")) == "VS-UDP1", "Real UDP LAN discovery failed to receive room (got %d)" % udp_rooms.size())
	_assert(not str(udp_rooms[0].get("host_ip", "")).begins_with("::ffff:"), "host_ip must not have ::ffff: prefix")
	host_disc.stop_hosting_broadcast()
	client_disc.stop_listening()
	host_disc.queue_free()
	client_disc.queue_free()
	await get_tree().process_frame


func _test_names_scoreboard_and_tags() -> void:
	_assert(PlayerManager.sanitize_display_name("   \n\t  ") == "Guest Pilot", "Empty/control name must fall back to Guest Pilot")
	_assert(PlayerManager.sanitize_display_name("  Ace\u0007Pilot  ") == "AcePilot", "Control characters must be stripped")
	var saved := PlayerManager.set_display_name("  CommanderX  ", true)
	_assert(saved == "CommanderX", "Expected saved name CommanderX, got %s" % saved)
	_assert(PlayerManager.load_display_name() == "CommanderX", "Custom name did not persist in ConfigManager")

	var mm := MatchManagerScript.new()
	add_child(mm)
	mm.configure(NetworkProtocol.GameMode.TEAM_DEATHMATCH, 180.0, 25, false)
	mm.register_participant(1, "CommanderX", 1)
	mm.register_participant(2, "AllyTwo", 1)
	mm.register_participant(3, "EnemyThree", 2)
	var board := mm.get_sorted_scoreboard()
	_assert(board.size() == 3, "Expected 3 scoreboard entries")
	var names := []
	for e: Dictionary in board:
		names.append(str(e.get("name", "")))
	_assert("CommanderX" in names and "AllyTwo" in names and "EnemyThree" in names, "Scoreboard missing player names")

	# TDM Name Tag Visibility
	var prev_mode := int(GameStateManager.match_settings.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH))
	GameStateManager.match_settings["game_mode"] = NetworkProtocol.GameMode.TEAM_DEATHMATCH
	var local_p := PlayerScene.instantiate() as PlayerController
	local_p.peer_id = 1
	local_p.team_id = 1
	add_child(local_p)
	local_p.set_display_name("CommanderX")

	var mate_p := PlayerScene.instantiate() as PlayerController
	mate_p.peer_id = 2
	mate_p.team_id = 1
	add_child(mate_p)
	mate_p.set_display_name("AllyTwo")

	var enemy_p := PlayerScene.instantiate() as PlayerController
	enemy_p.peer_id = 3
	enemy_p.team_id = 2
	add_child(enemy_p)
	enemy_p.set_display_name("EnemyThree")

	await get_tree().process_frame
	local_p.refresh_name_tag_visibility()
	mate_p.refresh_name_tag_visibility()
	enemy_p.refresh_name_tag_visibility()

	_assert(local_p._name_tag == null or not local_p._name_tag.visible, "TDM: Local player must NOT see own name tag")
	_assert(mate_p._name_tag != null and mate_p._name_tag.visible and mate_p._name_tag.text == "AllyTwo", "TDM: Teammate name tag must be visible")
	_assert(enemy_p._name_tag == null or not enemy_p._name_tag.visible, "TDM: Enemy name tag must NOT be visible")

	# FFA Name Tag Visibility (nobody sees any tag)
	GameStateManager.match_settings["game_mode"] = NetworkProtocol.GameMode.DEATHMATCH
	mm.configure(NetworkProtocol.GameMode.DEATHMATCH, 180.0, 25, false)
	local_p.set_team(0)
	mate_p.set_team(0)
	enemy_p.set_team(0)
	await get_tree().process_frame
	_assert(local_p._name_tag == null or not local_p._name_tag.visible, "FFA: Local player must NOT see name tag")
	_assert(mate_p._name_tag == null or not mate_p._name_tag.visible, "FFA: Other player must NOT see name tag")
	_assert(enemy_p._name_tag == null or not enemy_p._name_tag.visible, "FFA: Enemy must NOT see name tag")

	GameStateManager.match_settings["game_mode"] = prev_mode

	local_p.queue_free()
	mate_p.queue_free()
	enemy_p.queue_free()
	mm.queue_free()
	await get_tree().process_frame
