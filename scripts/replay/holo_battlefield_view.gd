class_name HoloBattlefieldView
extends Node3D
## Interactive 3D holographic miniature battlefield for HOLO WAR ROOM.
## Reuses actual map geometry descriptors from MapRegistry without loading heavy gameplay runtime.

const FFA_PALETTE := [
	Color(0.22, 0.88, 1.0),
	Color(1.0, 0.36, 0.32),
	Color(0.35, 0.95, 0.55),
	Color(1.0, 0.78, 0.24),
	Color(0.82, 0.45, 1.0),
	Color(1.0, 0.52, 0.78),
	Color(0.55, 0.92, 0.88),
	Color(0.95, 0.62, 0.25),
]

enum TrailMode {
	ALL = 0,
	SELECTED_ONLY = 1,
	OFF = 2,
}

static var _map_geom_cache: Dictionary = {}

var camera: Camera3D
var _map_root: Node3D
var _markers_root: Node3D
var _trails_root: Node3D
var _pulse_root: Node3D

var _replay_data: Dictionary = {}
var _map_bounds: Rect2 = Rect2(-90.0, -75.0, 180.0, 150.0)
var _player_markers: Dictionary = {} # key (String) -> {root, body, cone, label, color, dead_ring}
var _player_trails: Dictionary = {} # key (String) -> {mesh_inst, imm_mesh, mat, visible_toggle}
var _pulse_rings: Array[Dictionary] = []

var trail_mode: TrailMode = TrailMode.ALL
var selected_peer_key: String = ""
var cinematic_mode: bool = false

# Orbit / Focus Camera State
var _cam_yaw: float = 0.65
var _cam_pitch: float = 0.68
var _cam_dist: float = 95.0
var _cam_target: Vector3 = Vector3.ZERO
var _desired_target: Vector3 = Vector3.ZERO
var _cinematic_event_timer: float = 0.0
var _cinematic_focus_pos: Vector3 = Vector3.ZERO
var _last_pulse_event_idx: int = -1


func _ready() -> void:
	_map_root = Node3D.new()
	_map_root.name = "HoloMapGeometry"
	add_child(_map_root)

	_trails_root = Node3D.new()
	_trails_root.name = "HoloTrails"
	add_child(_trails_root)

	_markers_root = Node3D.new()
	_markers_root.name = "HoloPlayerMarkers"
	add_child(_markers_root)

	_pulse_root = Node3D.new()
	_pulse_root.name = "HoloEventPulses"
	add_child(_pulse_root)

	camera = Camera3D.new()
	camera.name = "HoloCamera"
	camera.fov = 44.0
	camera.near = 0.5
	camera.far = 450.0
	add_child(camera)
	_update_camera_transform(1.0)


func load_replay_battlefield(replay_data: Dictionary) -> void:
	cleanup_battlefield()
	_replay_data = replay_data
	if _replay_data.is_empty():
		return
	var map_id := str(_replay_data.get("map_id", "arena_01"))
	_build_holo_map(map_id)
	_build_player_markers_and_trails()
	reset_overview()
	update_playback(0.0)


func cleanup_battlefield() -> void:
	_player_markers.clear()
	_player_trails.clear()
	_pulse_rings.clear()
	_last_pulse_event_idx = -1
	for container: Node3D in [_map_root, _trails_root, _markers_root, _pulse_root]:
		if container != null:
			for c in container.get_children():
				c.queue_free()


func reset_overview() -> void:
	selected_peer_key = ""
	_cam_yaw = 0.65
	_cam_pitch = 0.68
	_cam_dist = maxf(_map_bounds.size.x, _map_bounds.size.y) * 0.72
	_desired_target = Vector3(_map_bounds.get_center().x, 1.5, _map_bounds.get_center().y)
	_cam_target = _desired_target
	_update_camera_transform(1.0)


func orbit_camera(delta_yaw: float, delta_pitch: float) -> void:
	_cam_yaw += delta_yaw
	_cam_pitch = clampf(_cam_pitch + delta_pitch, 0.22, 1.42)


func zoom_camera(delta_dist: float) -> void:
	_cam_dist = clampf(_cam_dist + delta_dist, 16.0, 220.0)


func pan_camera(delta_screen: Vector2) -> void:
	if not selected_peer_key.is_empty():
		return
	var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
	_desired_target += (right * -delta_screen.x + fwd * delta_screen.y) * (_cam_dist * 0.0022)


func select_player(peer_key: String) -> void:
	selected_peer_key = peer_key
	if not peer_key.is_empty():
		_cam_dist = minf(_cam_dist, 42.0)


func set_trail_mode(mode: TrailMode) -> void:
	trail_mode = mode
	_refresh_trail_visibility()


func set_player_trail_visible(peer_key: String, is_vis: bool) -> void:
	if _player_trails.has(peer_key):
		_player_trails[peer_key]["visible_toggle"] = is_vis
		_refresh_trail_visibility()


func is_player_trail_visible(peer_key: String) -> bool:
	if _player_trails.has(peer_key):
		return bool(_player_trails[peer_key]["visible_toggle"])
	return true


func get_player_color(peer_key: String) -> Color:
	if _player_markers.has(peer_key):
		return _player_markers[peer_key]["color"] as Color
	return Color(0.25, 0.85, 1.0)


func trigger_event_pulse(world_pos: Vector3, col: Color) -> void:
	if _pulse_root == null:
		return
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.7
	torus.outer_radius = 1.15
	torus.rings = 14
	torus.ring_segments = 6
	mi.mesh = torus
	mi.position = Vector3(world_pos.x, maxf(0.35, world_pos.y + 0.35), world_pos.z)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mi.material_override = mat
	_pulse_root.add_child(mi)
	_pulse_rings.append({"node": mi, "mat": mat, "age": 0.0, "max_age": 1.15})


func update_playback(playback_time: float, delta: float = 0.016) -> void:
	if _replay_data.is_empty():
		return
	var sampled := MatchReplayManager.sample_players_at_time(_replay_data, playback_time)
	for key: String in _player_markers.keys():
		var m_info: Dictionary = _player_markers[key]
		var marker_root := m_info["root"] as Node3D
		if not sampled.has(key):
			marker_root.visible = false
			continue
		var st: Dictionary = sampled[key]
		marker_root.visible = true
		var pos: Vector3 = st["pos"]
		marker_root.position = Vector3(pos.x, pos.y + 0.08, pos.z)
		marker_root.rotation.y = float(st["yaw"])
		var alive: bool = bool(st["alive"])
		(m_info["body"] as Node3D).visible = alive
		(m_info["cone"] as Node3D).visible = alive
		(m_info["dead_ring"] as Node3D).visible = not alive
		var base_col: Color = m_info["color"]
		var is_sel := (key == selected_peer_key)
		marker_root.scale = Vector3.ONE * (1.35 if is_sel else 1.0)
		(m_info["label"] as Label3D).modulate = Color.WHITE if is_sel else base_col.lightened(0.25)

	_rebuild_trails_up_to(playback_time)
	_check_event_pulses(playback_time)
	_update_pulses(delta)
	_update_camera_target(sampled, delta)
	_update_camera_transform(delta)


func skip_cinematic_event() -> void:
	_cinematic_event_timer = 0.0


func _update_camera_target(sampled: Dictionary, delta: float) -> void:
	if not selected_peer_key.is_empty() and sampled.has(selected_peer_key):
		var ppos: Vector3 = sampled[selected_peer_key]["pos"]
		_desired_target = ppos + Vector3(0.0, 1.4, 0.0)
	elif cinematic_mode:
		_cam_yaw += delta * 0.22
		if _cinematic_event_timer > 0.0:
			_cinematic_event_timer = maxf(0.0, _cinematic_event_timer - delta)
			_desired_target = _cinematic_focus_pos
			_cam_dist = lerpf(_cam_dist, 34.0, clampf(delta * 3.0, 0.0, 1.0))
		else:
			_desired_target = Vector3(_map_bounds.get_center().x, 1.5, _map_bounds.get_center().y)
			var overview_d := maxf(_map_bounds.size.x, _map_bounds.size.y) * 0.68
			_cam_dist = lerpf(_cam_dist, overview_d, clampf(delta * 1.8, 0.0, 1.0))
	_cam_target = _cam_target.lerp(_desired_target, clampf(delta * 7.5, 0.0, 1.0))


func _update_camera_transform(delta: float) -> void:
	if camera == null:
		return
	var offset := Vector3(
		sin(_cam_yaw) * cos(_cam_pitch),
		sin(_cam_pitch),
		cos(_cam_yaw) * cos(_cam_pitch)
	) * _cam_dist
	var target_pos := _cam_target + offset
	camera.position = camera.position.lerp(target_pos, clampf(delta * 10.0, 0.0, 1.0))
	if camera.position.distance_to(_cam_target) > 0.1:
		camera.look_at(_cam_target, Vector3.UP)


func _check_event_pulses(playback_time: float) -> void:
	var events: Array = _replay_data.get("events", [])
	var latest_idx := -1
	for i in range(events.size()):
		var ev: Dictionary = events[i]
		var et := float(ev.get("t", 0.0))
		if et <= playback_time:
			latest_idx = i
		else:
			break
	if latest_idx > _last_pulse_event_idx and latest_idx >= 0:
		var ev: Dictionary = events[latest_idx]
		var etype := str(ev.get("type", ""))
		if etype in ["kill", "respawn"] and playback_time - float(ev.get("t", 0.0)) <= 0.65:
			var p_arr: Array = ev.get("pos", [0.0, 0.0, 0.0])
			var pos := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
			var col := Color(1.0, 0.25, 0.22, 0.95) if etype == "kill" else Color(0.22, 0.92, 1.0, 0.85)
			trigger_event_pulse(pos, col)
			if cinematic_mode and etype == "kill":
				_cinematic_focus_pos = pos + Vector3(0.0, 1.2, 0.0)
				_cinematic_event_timer = 2.6
	_last_pulse_event_idx = latest_idx


func _update_pulses(delta: float) -> void:
	for i in range(_pulse_rings.size() - 1, -1, -1):
		var pr: Dictionary = _pulse_rings[i]
		pr["age"] = float(pr["age"]) + delta
		var age := float(pr["age"])
		var max_age := float(pr["max_age"])
		var mi := pr["node"] as MeshInstance3D
		var mat := pr["mat"] as StandardMaterial3D
		if age >= max_age:
			if is_instance_valid(mi):
				mi.queue_free()
			_pulse_rings.remove_at(i)
			continue
		var frac := age / max_age
		mi.scale = Vector3.ONE * (1.0 + frac * 4.5)
		mat.albedo_color.a = (1.0 - frac) * 0.9


func _build_player_markers_and_trails() -> void:
	var players: Dictionary = _replay_data.get("players", {})
	var is_tdm := int(_replay_data.get("game_mode", 0)) == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	var idx := 0
	for key: String in players.keys():
		var pinfo: Dictionary = players[key]
		var tid := int(pinfo.get("team_id", 0))
		var col: Color
		if is_tdm:
			col = Color(0.22, 0.72, 1.0) if tid == 1 else Color(1.0, 0.28, 0.26)
		else:
			col = FFA_PALETTE[idx % FFA_PALETTE.size()]
		idx += 1

		var root := Node3D.new()
		root.name = "Marker_%s" % key
		_markers_root.add_child(root)

		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col

		var body := MeshInstance3D.new()
		var cap := CylinderMesh.new()
		cap.top_radius = 0.55
		cap.bottom_radius = 0.75
		cap.height = 2.4
		cap.radial_segments = 10
		body.mesh = cap
		body.position = Vector3(0.0, 1.2, 0.0)
		body.material_override = mat
		root.add_child(body)

		var cone := MeshInstance3D.new()
		var prism := CylinderMesh.new()
		prism.top_radius = 0.0
		prism.bottom_radius = 0.45
		prism.height = 1.25
		prism.radial_segments = 6
		cone.mesh = prism
		cone.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		cone.position = Vector3(0.0, 1.4, -1.05)
		cone.material_override = mat
		root.add_child(cone)

		var dead_ring := MeshInstance3D.new()
		var dtor := TorusMesh.new()
		dtor.inner_radius = 0.65
		dtor.outer_radius = 0.95
		dtor.rings = 10
		dtor.ring_segments = 4
		dead_ring.mesh = dtor
		dead_ring.position = Vector3(0.0, 0.2, 0.0)
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.albedo_color = Color(0.55, 0.22, 0.24, 0.65)
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dead_ring.material_override = dmat
		dead_ring.visible = false
		root.add_child(dead_ring)

		var lbl := Label3D.new()
		lbl.text = str(pinfo.get("name", key))
		lbl.position = Vector3(0.0, 3.2, 0.0)
		lbl.pixel_size = 0.025
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = col.lightened(0.25)
		root.add_child(lbl)

		_player_markers[key] = {
			"root": root,
			"body": body,
			"cone": cone,
			"dead_ring": dead_ring,
			"label": lbl,
			"color": col,
		}

		var imm := ImmediateMesh.new()
		var t_inst := MeshInstance3D.new()
		t_inst.name = "Trail_%s" % key
		t_inst.mesh = imm
		var t_mat := StandardMaterial3D.new()
		t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		t_mat.albedo_color = Color(col.r, col.g, col.b, 0.82)
		t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		t_inst.material_override = t_mat
		_trails_root.add_child(t_inst)
		_player_trails[key] = {
			"mesh_inst": t_inst,
			"imm_mesh": imm,
			"mat": t_mat,
			"visible_toggle": true,
		}
	_refresh_trail_visibility()


func _refresh_trail_visibility() -> void:
	for key: String in _player_trails.keys():
		var info: Dictionary = _player_trails[key]
		var mi := info["mesh_inst"] as MeshInstance3D
		var user_vis := bool(info["visible_toggle"])
		match trail_mode:
			TrailMode.ALL:
				mi.visible = user_vis
			TrailMode.SELECTED_ONLY:
				mi.visible = user_vis and (key == selected_peer_key)
			TrailMode.OFF:
				mi.visible = false


func _rebuild_trails_up_to(playback_time: float) -> void:
	if trail_mode == TrailMode.OFF:
		return
	var snaps: Array = _replay_data.get("snapshots", [])
	if snaps.size() < 2:
		return

	for key: String in _player_trails.keys():
		var info: Dictionary = _player_trails[key]
		var mi := info["mesh_inst"] as MeshInstance3D
		var imm := info["imm_mesh"] as ImmediateMesh
		imm.clear_surfaces()
		if not mi.visible:
			continue

		var pts: Array[Vector3] = []
		for f_var: Variant in snaps:
			var f: Dictionary = f_var
			var ft := float(f.get("t", 0.0))
			if ft > playback_time:
				break
			var pdict: Dictionary = f.get("p", {})
			if pdict.has(key):
				var arr: Array = pdict[key]
				if arr.size() >= 5 and int(arr[4]) == 1:
					pts.append(Vector3(float(arr[0]), float(arr[1]) + 0.45, float(arr[2])))

		if pts.size() < 2:
			continue
		imm.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			if a.distance_squared_to(b) <= 64.0: # Skip respawn teleports
				imm.surface_add_vertex(a)
				imm.surface_add_vertex(b)
		imm.surface_end()


func _build_holo_map(map_id: String) -> void:
	var desc := _get_or_extract_map_geometry(map_id)
	_map_bounds = desc.get("bounds", Rect2(-90.0, -75.0, 180.0, 150.0))
	var blocks: Array = desc.get("blocks", [])

	# Holographic base floor slab + grid lines
	var floor_mat := StandardMaterial3D.new()
	floor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_mat.albedo_color = Color(0.035, 0.065, 0.095, 0.92)
	floor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var floor_mi := MeshInstance3D.new()
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(_map_bounds.size.x, 0.4, _map_bounds.size.y)
	floor_mi.mesh = floor_box
	floor_mi.position = Vector3(_map_bounds.get_center().x, -0.2, _map_bounds.get_center().y)
	floor_mi.material_override = floor_mat
	_map_root.add_child(floor_mi)

	# Holographic grid overlay
	var grid_imm := ImmediateMesh.new()
	var grid_mi := MeshInstance3D.new()
	grid_mi.mesh = grid_imm
	var grid_mat := StandardMaterial3D.new()
	grid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_mat.albedo_color = Color(0.12, 0.58, 0.72, 0.35)
	grid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grid_mi.material_override = grid_mat
	_map_root.add_child(grid_mi)

	var is_low_gfx := str(ConfigManager.get_value("graphics", "preset", "medium")).to_lower() == "low"
	var step := 15.0 if is_low_gfx else 10.0
	grid_imm.surface_begin(Mesh.PRIMITIVE_LINES)
	var x := _map_bounds.position.x
	while x <= _map_bounds.end.x + 0.01:
		grid_imm.surface_add_vertex(Vector3(x, 0.04, _map_bounds.position.y))
		grid_imm.surface_add_vertex(Vector3(x, 0.04, _map_bounds.end.y))
		x += step
	var z := _map_bounds.position.y
	while z <= _map_bounds.end.y + 0.01:
		grid_imm.surface_add_vertex(Vector3(_map_bounds.position.x, 0.04, z))
		grid_imm.surface_add_vertex(Vector3(_map_bounds.end.x, 0.04, z))
		z += step
	grid_imm.surface_end()

	# Architectural map blocks (reused from actual map CollisionShape3D layout)
	var struct_mat := StandardMaterial3D.new()
	struct_mat.albedo_color = Color(0.10, 0.24, 0.32, 0.62)
	struct_mat.emission_enabled = true
	struct_mat.emission = Color(0.10, 0.55, 0.72)
	struct_mat.emission_energy_multiplier = 0.42
	struct_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.14, 0.38, 0.48, 0.32)
	wall_mat.emission_enabled = true
	wall_mat.emission = Color(0.15, 0.75, 0.90)
	wall_mat.emission_energy_multiplier = 0.35
	wall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var is_low_gfx_blocks := str(ConfigManager.get_value("graphics", "preset", "medium")).to_lower() == "low"
	var max_blocks := 90 if is_low_gfx_blocks else 260
	var count := 0
	for blk: Dictionary in blocks:
		if count >= max_blocks:
			break
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = blk["size"]
		mi.mesh = bm
		mi.position = blk["pos"]
		mi.rotation.y = float(blk["rot_y"])
		mi.material_override = wall_mat if bool(blk["is_wall"]) else struct_mat
		_map_root.add_child(mi)
		count += 1


static func _get_or_extract_map_geometry(map_id: String) -> Dictionary:
	if _map_geom_cache.has(map_id):
		return _map_geom_cache[map_id]
	var scene_path := MapRegistry.get_map_scene(map_id)
	var blocks: Array[Dictionary] = []
	var bounds := Rect2(-90.0, -75.0, 180.0, 150.0)
	if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
		var packed := ResourceLoader.load(scene_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if inst != null:
				var min_x := 99999.0
				var max_x := -99999.0
				var min_z := 99999.0
				var max_z := -99999.0
				var found := false
				var stack: Array[Array] = [[inst, Transform3D.IDENTITY]]
				while not stack.is_empty():
					var item: Array = stack.pop_back()
					var node := item[0] as Node
					var xform := item[1] as Transform3D
					var cur_xform := xform * (node as Node3D).transform if node is Node3D else xform
					if node is CollisionShape3D:
						var cs := node as CollisionShape3D
						var parent := cs.get_parent()
						if parent is StaticBody3D and cs.shape is BoxShape3D:
							var sz := (cs.shape as BoxShape3D).size
							var sx := cur_xform.basis.x.length()
							var sy := cur_xform.basis.y.length()
							var sz_len := cur_xform.basis.z.length()
							var wsize := Vector3(sz.x * sx, sz.y * sy, sz.z * sz_len)
							if wsize.y >= 0.7 and (wsize.x >= 1.2 or wsize.z >= 1.2) and wsize.x < 210.0 and wsize.z < 210.0:
								var is_wall := parent.name.to_lower().contains("wall") or (parent.get_parent() != null and parent.get_parent().name.to_lower().contains("perimeter"))
								var rot_y := atan2(cur_xform.basis.x.z, cur_xform.basis.x.x)
								blocks.append({
									"pos": cur_xform.origin,
									"size": wsize,
									"rot_y": rot_y,
									"is_wall": is_wall,
								})
								if is_wall or maxf(wsize.x, wsize.z) >= 20.0:
									var hx := wsize.x * 0.5
									var hz := wsize.z * 0.5
									min_x = minf(min_x, cur_xform.origin.x - hx)
									max_x = maxf(max_x, cur_xform.origin.x + hx)
									min_z = minf(min_z, cur_xform.origin.z - hz)
									max_z = maxf(max_z, cur_xform.origin.z + hz)
									found = true
					for c in node.get_children():
						stack.append([c, cur_xform])
				if found and max_x > min_x and max_z > min_z:
					bounds = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)
				inst.free()
	var desc := {"bounds": bounds, "blocks": blocks}
	_map_geom_cache[map_id] = desc
	return desc
