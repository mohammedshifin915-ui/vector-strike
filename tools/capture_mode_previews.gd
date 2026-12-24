extends Node

const MapRegistryScript = preload("res://scripts/maps/map_registry.gd")
const OUT_DIR := "res://assets/textures/ui/mode_previews"
const TDM_OUT := "res://assets/textures/ui/mode_previews/preview_tdm.png"
const FFA_OUT := "res://assets/textures/ui/mode_previews/preview_ffa.png"


func _ready() -> void:
	GameStateManager.is_dedicated_server = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	call_deferred("_run")


func _run() -> void:
	await _capture_tdm()
	await _capture_ffa()
	print("MODE_PREVIEWS_CAPTURED: OK")
	get_tree().quit(0)


func _find_open_anchor(map: ArenaMap) -> Vector3:
	var sp_root := map.get_node_or_null("SpawnPoints")
	if sp_root != null and sp_root.get_child_count() > 0:
		# Pick a mid-arena spawn point if available
		var idx := mini(2, sp_root.get_child_count() - 1)
		var node := sp_root.get_child(idx) as Node3D
		if node != null:
			return node.global_position
	return map.get_spawn_transform(1).origin


func _pick_clear_camera(map: ArenaMap, focus: Vector3) -> Vector3:
	var space := map.get_world_3d().direct_space_state
	var candidates := [
		Vector3(0.0, 3.6, 10.5),
		Vector3(8.5, 3.8, 7.5),
		Vector3(-8.5, 3.8, 7.5),
		Vector3(0.0, 4.2, -10.5),
		Vector3(10.5, 3.6, 0.0),
		Vector3(-10.5, 3.6, 0.0),
	]
	for offset: Vector3 in candidates:
		var cand := focus + offset
		var q := PhysicsRayQueryParameters3D.create(focus + Vector3(0, 1.2, 0), cand, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return cand
	return focus + Vector3(0.0, 5.5, 8.0)


func _capture_tdm() -> void:
	GameStateManager.set_selected_map("arena_01")
	GameStateManager.set_match_settings({
		"game_mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH,
		"duration_sec": 180.0,
		"kill_limit": 25,
		"bot_count": 0,
		"bot_difficulty": "medium",
		"friendly_fire": false,
	})
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)

	var map_scene := load(MapRegistryScript.get_map_scene("arena_01")) as PackedScene
	var map := map_scene.instantiate() as ArenaMap
	add_child(map)
	await get_tree().process_frame
	await get_tree().process_frame

	var hud := map.get_node_or_null("TouchHUD")
	if hud != null:
		hud.visible = false
	var local_p := PlayerManager.get_local_player() as PlayerController
	if local_p != null:
		local_p.visible = false
		local_p.global_position = Vector3(0, -80, 0)

	var anchor := Vector3(0.0, 0.2, 11.5)
	var b1_pos := anchor + Vector3(-4.2, 0.3, 1.5)
	var b2_pos := anchor + Vector3(-6.0, 0.3, -1.5)
	var r1_pos := anchor + Vector3(4.2, 0.3, -1.2)
	var r2_pos := anchor + Vector3(6.0, 0.3, 1.8)

	var b1 := _spawn_actor(map, -201, 1, b1_pos, r1_pos)
	var b2 := _spawn_actor(map, -202, 1, b2_pos, r2_pos)
	var r1 := _spawn_actor(map, -203, 2, r1_pos, b1_pos)
	var r2 := _spawn_actor(map, -204, 2, r2_pos, b2_pos)

	for p in [b1, b2, r1, r2]:
		var tm := p.get_node_or_null("TeamMarker") as MeshInstance3D
		if tm != null:
			tm.scale = Vector3.ONE * 1.9
			tm.position.y = 2.2

	var cam := Camera3D.new()
	cam.fov = 56.0
	add_child(cam)
	cam.global_position = _pick_clear_camera(map, anchor)
	cam.look_at(anchor + Vector3(0.0, 1.1, 0.0), Vector3.UP)
	cam.current = true

	var overlay := _build_preview_overlay("BLUE 14  -  11 RED", "TEAM DEATHMATCH  •  RED vs BLUE", Color(0.22, 0.62, 1.0), Color(1.0, 0.34, 0.30))
	add_child(overlay)

	for i in range(8):
		await get_tree().physics_frame
		await get_tree().process_frame

	var img := get_viewport().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	img.save_png(ProjectSettings.globalize_path(TDM_OUT))

	remove_child(overlay)
	overlay.free()
	remove_child(cam)
	cam.free()
	remove_child(map)
	map.free()
	PlayerManager.clear_active_players()
	await get_tree().process_frame


func _capture_ffa() -> void:
	GameStateManager.set_selected_map("arena_02")
	GameStateManager.set_match_settings({
		"game_mode": NetworkProtocol.GameMode.DEATHMATCH,
		"duration_sec": 180.0,
		"kill_limit": 25,
		"bot_count": 0,
		"bot_difficulty": "medium",
		"friendly_fire": false,
	})
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)

	var map_scene := load(MapRegistryScript.get_map_scene("arena_02")) as PackedScene
	var map := map_scene.instantiate() as ArenaMap
	add_child(map)
	await get_tree().process_frame
	await get_tree().process_frame

	var hud := map.get_node_or_null("TouchHUD")
	if hud != null:
		hud.visible = false
	var local_p := PlayerManager.get_local_player() as PlayerController
	if local_p != null:
		local_p.visible = false
		local_p.global_position = Vector3(0, -80, 0)

	var anchor := Vector3(0.0, 0.2, 11.5)
	var p1_pos := anchor + Vector3(-4.0, 0.3, 3.2)
	var p2_pos := anchor + Vector3(4.0, 0.3, 2.8)
	var p3_pos := anchor + Vector3(3.2, 0.3, -3.4)
	var p4_pos := anchor + Vector3(-3.4, 0.3, -3.0)

	_spawn_actor(map, -301, 0, p1_pos, p2_pos)
	_spawn_actor(map, -302, 0, p2_pos, p3_pos)
	_spawn_actor(map, -303, 0, p3_pos, p4_pos)
	_spawn_actor(map, -304, 0, p4_pos, p1_pos)

	var cam := Camera3D.new()
	cam.fov = 58.0
	add_child(cam)
	cam.global_position = _pick_clear_camera(map, anchor)
	cam.look_at(anchor + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	cam.current = true

	var overlay := _build_preview_overlay("TOP SCORE: 18 KILLS", "FREE FOR ALL  •  NO TEAMS  •  SOLO COMBAT", Color(0.98, 0.68, 0.20), Color(0.98, 0.68, 0.20))
	add_child(overlay)

	for i in range(8):
		await get_tree().physics_frame
		await get_tree().process_frame

	var img := get_viewport().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	img.save_png(ProjectSettings.globalize_path(FFA_OUT))

	remove_child(overlay)
	overlay.free()
	remove_child(cam)
	cam.free()
	remove_child(map)
	map.free()
	PlayerManager.clear_active_players()
	await get_tree().process_frame


func _spawn_actor(map: ArenaMap, pid: int, tid: int, pos: Vector3, look_target: Vector3) -> PlayerController:
	var p_scene := load("res://scenes/player/player.tscn") as PackedScene
	var p := p_scene.instantiate() as PlayerController
	p.name = "Preview_%d" % abs(pid)
	p.peer_id = pid
	p.is_bot = true
	p.team_id = tid
	map.add_child(p)
	p.global_position = pos
	p.set_team(tid)
	var dir := look_target - pos
	dir.y = 0.0
	if dir.length_squared() > 0.01:
		p.look_at(pos + dir, Vector3.UP)
	return p


func _build_preview_overlay(top_text: String, badge_text: String, accent_l: Color, accent_r: Color) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 50

	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 220
	bar.offset_right = -220
	bar.offset_top = 14
	bar.offset_bottom = 58
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.12, 0.84)
	sb.border_color = accent_l.lerp(accent_r, 0.5)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	bar.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = top_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 20)
	bar.add_child(lbl)
	layer.add_child(bar)

	var badge := PanelContainer.new()
	badge.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	badge.offset_left = 18
	badge.offset_bottom = -16
	badge.offset_top = -52
	badge.offset_right = 410
	var sb2 := StyleBoxFlat.new()
	sb2.bg_color = Color(0.05, 0.08, 0.12, 0.86)
	sb2.border_color = accent_l
	sb2.set_border_width_all(2)
	sb2.set_corner_radius_all(6)
	badge.add_theme_stylebox_override("panel", sb2)
	var blbl := Label.new()
	blbl.text = badge_text
	blbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	blbl.add_theme_font_size_override("font_size", 15)
	badge.add_child(blbl)
	layer.add_child(badge)

	return layer
