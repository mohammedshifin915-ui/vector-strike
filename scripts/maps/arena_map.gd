class_name ArenaMap
extends Node3D
## Manages map metadata, spawn point selection, offline bots, and online peer spawning.

signal map_ready(map_id: String)

const SpawnPointScript := preload("res://scripts/maps/spawn_point.gd")
const MatchManagerScript := preload("res://scripts/game_modes/match_manager.gd")
const LootManagerScript := preload("res://scripts/loot/loot_manager.gd")
const WeaponRegistryScript := preload("res://scripts/weapons/weapon_registry.gd")
const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const CosmeticRegistryScript := preload("res://scripts/characters/cosmetic_registry.gd")
const MapCollisionRepairScript := preload("res://scripts/maps/map_collision_repair.gd")
const VfxPoolScript := preload("res://scripts/vfx/vfx_pool.gd")

@export var map_id: String = "arena_01"
@export var map_display_name: String = "DUSTYARD"
@export var player_scene: PackedScene
@export var bot_scene: PackedScene
@export var offline_bot_count: int = 12
@export var spawn_local_player_on_ready: bool = true
@export var bot_waypoints: Array[Vector3] = []

@onready var spawn_container: Node3D = get_node_or_null("SpawnPoints")

var _spawn_points: Array[Marker3D] = []
var match_manager: MatchManager
var loot_manager: LootManager


func _ready() -> void:
	InputManager.reset_inputs()
	MapCollisionRepairScript.apply_to_map(self)
	_collect_spawn_points()
	_ensure_match_manager()
	_ensure_loot_manager()
	_apply_match_settings()

	if NetworkManager.is_online_match():
		_setup_online_match()
	elif spawn_local_player_on_ready and not GameStateManager.is_dedicated_server:
		var local_team := 1 if _is_tdm() else 0
		if PlayerManager.get_local_player() == null and player_scene != null:
			spawn_player(1, local_team)
		if bot_scene != null and GameStateManager.current_state == GameStateManager.State.PLAYING_OFFLINE:
			_spawn_offline_bots()

	if match_manager != null and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		match_manager.start_match()
		MatchReplayManager.begin_recording(map_id, map_display_name, int(match_manager.game_mode), NetworkManager.is_online_match())
		for p_node: Node in PlayerManager.get_all_players():
			if p_node is PlayerController:
				var pc := p_node as PlayerController
				var entry: Dictionary = match_manager.scores.get(pc.peer_id, {})
				MatchReplayManager.register_player_actor(pc, str(entry.get("name", "")))

	if not GameStateManager.is_dedicated_server:
		GraphicsSettings.apply_map_graphics(self)
		VfxPoolScript.get_or_create(self)
		_setup_ambient_particles()

	map_ready.emit(map_id)


func _setup_ambient_particles() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# snow_base (arena_02) and jungle_ruins (arena_05) already have dedicated weather particles.
	if map_id == "arena_02" or map_id == "arena_05":
		return
	var preset := GraphicsSettings.get_configured_preset()
	if preset == "low":
		return
	if get_node_or_null("AmbientWindParticles") != null:
		return
	var ratio := float(GraphicsSettings.PRESETS.get(preset, {}).get("particle_ratio", 0.7))
	var wind := CPUParticles3D.new()
	wind.name = "AmbientWindParticles"
	wind.amount = maxi(12, roundi(28.0 * ratio))
	wind.lifetime = 3.6
	wind.preprocess = 1.5
	wind.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wind.emission_box_extents = Vector3(28.0, 6.0, 28.0)
	wind.direction = Vector3(1.0, -0.08, 0.35).normalized()
	wind.spread = 18.0
	wind.initial_velocity_min = 2.2
	wind.initial_velocity_max = 4.4
	wind.gravity = Vector3.ZERO
	wind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mote := BoxMesh.new()
	mote.size = Vector3(0.08, 0.08, 0.08)
	wind.mesh = mote
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.86, 0.78, 0.62, 0.38) if map_id == "arena_01" else Color(0.78, 0.82, 0.86, 0.34)
	wind.material_override = mat
	wind.position = Vector3(0.0, 5.5, 0.0)
	add_child(wind)


func _is_tdm() -> bool:
	return match_manager != null and match_manager.game_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH


func _apply_match_settings() -> void:
	if match_manager == null:
		return
	var cfg: Dictionary = NetworkManager.room_info if NetworkManager.is_online_match() else GameStateManager.match_settings
	var mode_val := int(cfg.get("game_mode", NetworkProtocol.GameMode.DEATHMATCH))
	var dur := float(cfg.get("duration_sec", 180.0))
	var klimit := int(cfg.get("kill_limit", 25))
	var ff := bool(cfg.get("friendly_fire", false))
	match_manager.configure(mode_val, dur, klimit, ff)


func _ensure_match_manager() -> void:
	match_manager = get_node_or_null("MatchManager") as MatchManager
	if match_manager == null:
		match_manager = MatchManagerScript.new()
		match_manager.name = "MatchManager"
		add_child(match_manager)


func _ensure_loot_manager() -> void:
	loot_manager = get_node_or_null("LootManager") as LootManager
	if loot_manager == null:
		loot_manager = LootManagerScript.new()
		loot_manager.name = "LootManager"
		add_child(loot_manager)


func _register_actor_for_match(actor: PlayerController, display_name: String) -> void:
	if match_manager == null or actor == null:
		return
	match_manager.register_participant(actor.peer_id, display_name, actor.team_id)
	MatchReplayManager.register_player_actor(actor, display_name)
	if (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()) and actor.health_component != null:
		if not actor.health_component.died.is_connected(_on_actor_died):
			actor.health_component.died.connect(_on_actor_died)


func _on_actor_died(victim_id: int, attacker_id: int) -> void:
	if match_manager != null:
		match_manager.record_kill(attacker_id, victim_id)


func _exit_tree() -> void:
	if MatchReplayManager.is_recording and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		MatchReplayManager.abort_recording()
	if NetworkManager.peer_joined.is_connected(_on_online_peer_joined):
		NetworkManager.peer_joined.disconnect(_on_online_peer_joined)
	if NetworkManager.peer_left.is_connected(_on_online_peer_left):
		NetworkManager.peer_left.disconnect(_on_online_peer_left)
	if NetworkManager.host_disconnected.is_connected(_on_host_disconnected):
		NetworkManager.host_disconnected.disconnect(_on_host_disconnected)


func _setup_online_match() -> void:
	if multiplayer.is_server():
		if not NetworkManager.peer_joined.is_connected(_on_online_peer_joined):
			NetworkManager.peer_joined.connect(_on_online_peer_joined)
		if not NetworkManager.peer_left.is_connected(_on_online_peer_left):
			NetworkManager.peer_left.connect(_on_online_peer_left)
		for peer_id: int in NetworkManager.room_players.keys():
			_server_spawn_peer(peer_id)
		client_notify_server_map_ready.rpc()
	else:
		if not NetworkManager.host_disconnected.is_connected(_on_host_disconnected):
			NetworkManager.host_disconnected.connect(_on_host_disconnected)
		server_request_spawn.rpc_id(1)


@rpc("authority", "call_remote", "reliable")
func client_notify_server_map_ready() -> void:
	if is_inside_tree() and multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_request_spawn.rpc_id(1)


func _on_host_disconnected(_reason: String) -> void:
	InputManager.reset_inputs()
	GameStateManager.set_paused(false)
	GameStateManager.transition_to(GameStateManager.State.LOBBY)
	if is_inside_tree() and get_tree().current_scene == self:
		SceneManager.change_scene(NetworkManager.LOBBY_SCENE)


func _on_online_peer_joined(peer_id: int) -> void:
	if multiplayer.is_server():
		_server_spawn_peer(peer_id)


func _on_online_peer_left(peer_id: int) -> void:
	if multiplayer.is_server():
		MatchReplayManager.record_disconnect_event(peer_id)
		rpc_despawn_player.rpc(peer_id)


@rpc("any_peer", "call_remote", "reliable")
func server_request_spawn() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	for existing_id: int in NetworkManager.room_players.keys():
		var existing_node := PlayerManager.get_player(existing_id) as PlayerController
		if existing_node != null:
			var yaw := existing_node.visual_root.rotation.y if existing_node.visual_root != null else 0.0
			rpc_spawn_player.rpc_id(sender_id, existing_id, existing_node.global_position, yaw, existing_node.team_id, existing_node.customization)
	if PlayerManager.get_player(sender_id) == null:
		_server_spawn_peer(sender_id)
	if match_manager != null:
		match_manager.sync_state_to_peer(sender_id)


func _server_spawn_peer(peer_id: int) -> void:
	if PlayerManager.get_player(peer_id) != null:
		return
	var avoid: Array[Vector3] = []
	for existing in PlayerManager.get_all_players():
		if existing is Node3D:
			avoid.append((existing as Node3D).global_position)
	var pdata: Dictionary = NetworkManager.room_players.get(peer_id, {})
	var team_id := int(pdata.get("team_id", 0)) if _is_tdm() else 0
	var cust: Dictionary = pdata.get("customization", {})
	var spawn_xform := get_spawn_transform(team_id, avoid)
	rpc_spawn_player.rpc(peer_id, spawn_xform.origin, spawn_xform.basis.get_euler().y, team_id, cust)


@rpc("authority", "call_local", "reliable")
func rpc_spawn_player(peer_id: int, pos: Vector3, yaw: float, team_id: int = 0, cust: Dictionary = {}) -> void:
	if PlayerManager.get_player(peer_id) != null or player_scene == null:
		return
	var player := player_scene.instantiate() as PlayerController
	if player == null:
		return
	player.peer_id = peer_id
	player.team_id = team_id
	player.name = "Player_%d" % peer_id
	player.transform = Transform3D(Basis.IDENTITY, pos)
	add_child(player)
	player.set_team(team_id)
	player.apply_spawn_orientation(yaw)
	var resolved_cust := cust if not cust.is_empty() else (NetworkManager.room_players.get(peer_id, {}).get("customization", {}) as Dictionary)
	if not resolved_cust.is_empty():
		player.apply_customization(resolved_cust)
	var pname := PlayerManager.sanitize_display_name(str(NetworkManager.room_players.get(peer_id, {}).get("name", "Pilot %d" % peer_id)))
	player.set_display_name(pname)
	_register_actor_for_match(player, pname)


@rpc("authority", "call_local", "reliable")
func rpc_despawn_player(peer_id: int) -> void:
	var node := PlayerManager.get_player(peer_id)
	if node != null:
		PlayerManager.unregister_player(peer_id, node)
		node.queue_free()


func _spawn_offline_bots() -> void:
	var cfg_count := int(GameStateManager.match_settings.get("bot_count", ConfigManager.get_value("gameplay", "offline_bot_count", offline_bot_count)))
	var target_count := clampi(cfg_count, 0, 16)
	var avoid: Array[Vector3] = []
	for existing in PlayerManager.get_all_players():
		if existing is Node3D:
			avoid.append((existing as Node3D).global_position)

	var diff_str := str(GameStateManager.match_settings.get("bot_difficulty", ConfigManager.get_value("gameplay", "bot_difficulty", "medium")))
	var diff := BotConfig.from_string(diff_str)
	var tdm := _is_tdm()
	var blue_count := 1 if tdm else 0 # Local player is on BLUE (1)
	var red_count := 0
	for i in range(target_count):
		var bot_peer_id := 100 + i
		var bot := bot_scene.instantiate() as PlayerController
		if bot == null:
			continue
		var bot_team := 0
		if tdm:
			if blue_count <= red_count:
				bot_team = 1
				blue_count += 1
			else:
				bot_team = 2
				red_count += 1
		# Distribute bots across all 12 spawn points while avoiding players and other bots.
		var spawn_xform := get_spawn_transform(bot_team, avoid)
		for existing_pos: Vector3 in avoid:
			if spawn_xform.origin.distance_to(existing_pos) < 2.2:
				var angle := float(i) * 1.15
				spawn_xform.origin += Vector3(cos(angle) * 2.4, 0.0, sin(angle) * 2.4)
				break
		bot.peer_id = bot_peer_id
		bot.is_bot = true
		bot.team_id = bot_team
		bot.name = "Bot_%d" % (i + 1)
		bot.transform = Transform3D(Basis.IDENTITY, spawn_xform.origin)
		add_child(bot)
		bot.set_team(bot_team)
		var bot_ctrl := bot.get_node_or_null("BotController") as BotController
		if bot_ctrl != null:
			if not bot_waypoints.is_empty():
				bot_ctrl.waypoints = bot_waypoints.duplicate()
			bot_ctrl.apply_config(BotConfig.create_preset(diff))
		bot.apply_spawn_orientation(spawn_xform.basis.get_euler().y)
		var char_ids := CharacterRegistryScript.ORDERED_IDS
		var outfit_keys := CosmeticRegistryScript.OUTFITS.keys()
		bot.apply_customization({
			"character_id": char_ids[i % char_ids.size()],
			"outfit_id": outfit_keys[i % outfit_keys.size()],
			"head": "helmet_tactical" if i % 2 == 0 else "cap_operator",
			"face": "none",
			"back": "none",
			"vest": "vest_plate",
		})
		if bot.weapon_controller != null:
			var bot_wids := ["assault_rifle", "smg_viper", "m80_marksman", "shotgun", "sniper_vanguard"]
			var wid: String = bot_wids[i % bot_wids.size()]
			var w := WeaponRegistryScript.get_weapon(wid)
			if w != null:
				bot.weapon_controller.apply_synced_inventory([{"weapon_id": w.weapon_id, "mag_ammo": w.magazine_size, "reserve_ammo": w.starting_reserve}], 0)
		var bname := "Bot #%d" % (i + 1)
		bot.set_display_name(bname)
		_register_actor_for_match(bot, bname)
		avoid.append(bot.global_position)


func get_spawn_points(team_id: int = 0) -> Array[Marker3D]:
	if team_id == 0:
		return _spawn_points
	var filtered: Array[Marker3D] = []
	for sp in _spawn_points:
		if int(sp.get("team_id")) == team_id or int(sp.get("team_id")) == 0:
			filtered.append(sp)
	return filtered if not filtered.is_empty() else _spawn_points


func get_spawn_transform(team_id: int = 0, avoid_positions: Array[Vector3] = []) -> Transform3D:
	var candidates := get_spawn_points(team_id)
	if candidates.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0))

	if avoid_positions.is_empty():
		var idx := randi() % candidates.size()
		return candidates[idx].call("get_safe_spawn_transform")

	var best_spawn: Marker3D = candidates[0]
	var best_min_dist := -1.0
	for sp in candidates:
		var min_dist := INF
		for pos in avoid_positions:
			min_dist = minf(min_dist, sp.global_position.distance_squared_to(pos))
		if min_dist > best_min_dist:
			best_min_dist = min_dist
			best_spawn = sp
	return best_spawn.call("get_safe_spawn_transform")


func spawn_player(peer_id: int, team_id: int = 0) -> PlayerController:
	if player_scene == null:
		push_warning("ArenaMap: player_scene is not assigned.")
		return null

	var avoid: Array[Vector3] = []
	for existing in PlayerManager.get_all_players():
		if existing is Node3D:
			avoid.append((existing as Node3D).global_position)

	var player := player_scene.instantiate() as PlayerController
	if player == null:
		return null
	var spawn_xform := get_spawn_transform(team_id, avoid)
	player.peer_id = peer_id
	player.team_id = team_id
	player.name = "Player_%d" % peer_id
	player.transform = Transform3D(Basis.IDENTITY, spawn_xform.origin)
	add_child(player)
	player.set_team(team_id)
	player.apply_spawn_orientation(spawn_xform.basis.get_euler().y)
	player.apply_customization(PlayerManager.get_character_loadout())
	var local_name := PlayerManager.get_display_name()
	player.set_display_name(local_name)
	_register_actor_for_match(player, local_name)
	return player


func _collect_spawn_points() -> void:
	_spawn_points.clear()
	if spawn_container == null:
		return
	for child in spawn_container.get_children():
		if is_instance_of(child, SpawnPointScript):
			_spawn_points.append(child as Marker3D)
