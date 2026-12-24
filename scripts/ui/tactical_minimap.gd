class_name TacticalMinimap
extends Control
## Compact circular tactical minimap & enemy gunfire direction radar for Android.

@export var radar_range_m: float = 42.0
@export var ping_duration_sec: float = 1.6

var map_bounds: Rect2 = Rect2(-90.0, -75.0, 180.0, 150.0)
var _obstacles: Array[Dictionary] = [] # {cx, cz, hx, hz, cos_y, sin_y, is_wall}
var _gunfire_pings: Array[Dictionary] = [] # {peer_id, pos, age}
var _player: PlayerController
var _smooth_pos: Vector3 = Vector3.ZERO
var _smooth_yaw: float = 0.0
var _configured_scene_path: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	PlayerManager.gunfire_detected.connect(_on_gunfire_detected)
	ConfigManager.config_changed.connect(_on_config_changed)
	_apply_visibility_setting()


func _exit_tree() -> void:
	if PlayerManager.gunfire_detected.is_connected(_on_gunfire_detected):
		PlayerManager.gunfire_detected.disconnect(_on_gunfire_detected)
	if ConfigManager.config_changed.is_connected(_on_config_changed):
		ConfigManager.config_changed.disconnect(_on_config_changed)


func bind_player(p: PlayerController) -> void:
	_player = p
	if _player != null:
		_smooth_pos = _player.global_position
		_smooth_yaw = _get_player_facing_yaw()
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.scene_file_path != _configured_scene_path:
		configure_for_map(scene)


func configure_for_map(map_root: Node) -> void:
	_obstacles.clear()
	_gunfire_pings.clear()
	if map_root == null:
		return
	_configured_scene_path = map_root.scene_file_path

	var min_x := 99999.0
	var max_x := -99999.0
	var min_z := 99999.0
	var max_z := -99999.0
	var found_bounds := false

	var stack: Array[Node] = [map_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			var parent := cs.get_parent()
			if parent is StaticBody3D and cs.shape is BoxShape3D and cs.is_inside_tree():
				var box := cs.shape as BoxShape3D
				var sz := box.size
				# Skip flat ground planes; keep walls, buildings, containers, and cover.
				if sz.y >= 0.8 and (sz.x >= 1.5 or sz.z >= 1.5) and (sz.x < 195.0 and sz.z < 195.0):
					var gx := cs.global_transform
					var cx := gx.origin.x
					var cz := gx.origin.z
					var scale_x := gx.basis.x.length()
					var scale_z := gx.basis.z.length()
					var hx := sz.x * scale_x * 0.5
					var hz := sz.z * scale_z * 0.5
					var rot_y := atan2(gx.basis.x.z, gx.basis.x.x)
					var is_wall := parent.name.to_lower().contains("wall") or (parent.get_parent() != null and parent.get_parent().name.to_lower().contains("perimeter"))
					_obstacles.append({
						"cx": cx, "cz": cz,
						"hx": hx, "hz": hz,
						"cos_y": cos(rot_y), "sin_y": sin(rot_y),
						"is_wall": is_wall,
					})
					if is_wall or maxf(hx, hz) >= 20.0:
						min_x = minf(min_x, cx - hx)
						max_x = maxf(max_x, cx + hx)
						min_z = minf(min_z, cz - hz)
						max_z = maxf(max_z, cz + hz)
						found_bounds = true
		for c in cur.get_children():
			stack.append(c)

	if found_bounds and (max_x - min_x) > 20.0 and (max_z - min_z) > 20.0:
		map_bounds = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)
	else:
		map_bounds = Rect2(-90.0, -75.0, 180.0, 150.0)
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or GameStateManager.is_dedicated_server:
		return
	if _player != null and is_instance_valid(_player):
		_smooth_pos = _smooth_pos.lerp(_player.global_position, clampf(16.0 * delta, 0.0, 1.0))
		_smooth_yaw = lerp_angle(_smooth_yaw, _get_player_facing_yaw(), clampf(18.0 * delta, 0.0, 1.0))

	for i in range(_gunfire_pings.size() - 1, -1, -1):
		_gunfire_pings[i]["age"] = float(_gunfire_pings[i]["age"]) + delta
		if float(_gunfire_pings[i]["age"]) >= ping_duration_sec:
			_gunfire_pings.remove_at(i)

	queue_redraw()


func world_to_minimap(world_pos: Vector3) -> Dictionary:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 6.0
	var px_per_m := radius / maxf(10.0, radar_range_m)
	var rel := Vector2(world_pos.x - _smooth_pos.x, world_pos.z - _smooth_pos.z) * px_per_m
	var clamped := false
	var edge_r := radius - 5.0
	if rel.length() > edge_r:
		rel = rel.normalized() * edge_r
		clamped = true
	return {"pos": center + rel, "edge_clamped": clamped, "dir": rel.normalized() if rel.length_squared() > 0.001 else Vector2.UP}


func _get_player_facing_yaw() -> float:
	if _player == null:
		return 0.0
	var fwd := Vector3.FORWARD
	if _player.camera_rig != null and _player.camera_rig.camera != null:
		fwd = -_player.camera_rig.camera.global_transform.basis.z
	elif _player.visual_root != null:
		fwd = -_player.visual_root.global_transform.basis.z
	# Map world (+X right, -Z up) to 2D canvas angle (0 = UP, +PI/2 = RIGHT).
	return atan2(fwd.x, -fwd.z)


func _on_gunfire_detected(shooter_peer_id: int, world_pos: Vector3, shooter_team_id: int) -> void:
	if _player != null and is_instance_valid(_player):
		if shooter_peer_id == _player.peer_id:
			return
		if _player.team_id > 0 and shooter_team_id > 0 and shooter_team_id == _player.team_id:
			return

	# Coalesce rapid gunfire from the same enemy within 0.15s to prevent clutter.
	for p: Dictionary in _gunfire_pings:
		if int(p["peer_id"]) == shooter_peer_id and float(p["age"]) < 0.15:
			p["pos"] = world_pos
			p["age"] = 0.0
			return

	if _gunfire_pings.size() >= 16:
		_gunfire_pings.pop_front()
	_gunfire_pings.append({
		"peer_id": shooter_peer_id,
		"pos": world_pos,
		"age": 0.0,
	})


func _on_config_changed(section: String, key: String, _val: Variant) -> void:
	if section == "gameplay" and key == "minimap_enabled":
		_apply_visibility_setting()


func _apply_visibility_setting() -> void:
	visible = bool(ConfigManager.get_value("gameplay", "minimap_enabled", true))


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	if radius <= 8.0:
		return

	# 1. Dark tactical circular backdrop & inner range rings
	draw_circle(center, radius, Color(0.05, 0.07, 0.10, 0.82))
	draw_arc(center, radius * 0.5, 0.0, TAU, 32, Color(0.32, 0.40, 0.48, 0.25), 1.0)
	draw_line(center + Vector2(-radius + 4, 0), center + Vector2(radius - 4, 0), Color(0.32, 0.40, 0.48, 0.18), 1.0)
	draw_line(center + Vector2(0, -radius + 4), center + Vector2(0, radius - 4), Color(0.32, 0.40, 0.48, 0.18), 1.0)

	# 2. Simplified nearby obstacles clipped to radar circle
	var px_per_m := (radius - 3.0) / maxf(10.0, radar_range_m)
	var max_dist_sq := (radar_range_m + 18.0) * (radar_range_m + 18.0)
	var r_clip := radius - 3.0

	for obs: Dictionary in _obstacles:
		var dx := float(obs["cx"]) - _smooth_pos.x
		var dz := float(obs["cz"]) - _smooth_pos.z
		if dx * dx + dz * dz > max_dist_sq:
			continue
		var hx := float(obs["hx"])
		var hz := float(obs["hz"])
		var cy := float(obs["cos_y"])
		var sy := float(obs["sin_y"])
		var pts := PackedVector2Array()
		var any_inside := false
		for corner: Vector2 in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
			var wx := dx + corner.x * cy - corner.y * sy
			var wz := dz + corner.x * sy + corner.y * cy
			var mp := Vector2(wx, wz) * px_per_m
			if mp.length() <= r_clip:
				any_inside = true
			else:
				mp = mp.normalized() * r_clip
			pts.append(center + mp)
		if any_inside:
			var col := Color(0.55, 0.62, 0.70, 0.45) if bool(obs["is_wall"]) else Color(0.34, 0.42, 0.50, 0.48)
			draw_colored_polygon(pts, col)

	# 3. Enemy gunfire directional indicators
	for ping: Dictionary in _gunfire_pings:
		var age := float(ping["age"])
		var alpha := clampf(1.0 - (age / ping_duration_sec), 0.0, 1.0)
		var info := world_to_minimap(ping["pos"] as Vector3)
		var ppos: Vector2 = info["pos"]
		if bool(info["edge_clamped"]):
			var d: Vector2 = info["dir"]
			var perp := Vector2(-d.y, d.x)
			var tri := PackedVector2Array([
				ppos + d * 4.5,
				ppos - d * 4.0 + perp * 4.5,
				ppos - d * 4.0 - perp * 4.5,
			])
			draw_colored_polygon(tri, Color(1.0, 0.22, 0.22, alpha))
		else:
			var pulse_r := 4.0 + (age / ping_duration_sec) * 7.0
			draw_arc(ppos, pulse_r, 0.0, TAU, 16, Color(1.0, 0.28, 0.24, alpha * 0.75), 1.5)
			draw_circle(ppos, 3.6, Color(1.0, 0.20, 0.20, alpha))

	# 4. Outer tactical radar bezel (gunmetal + brushed steel + crimson N/S/E/W ticks)
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.56, 0.65, 0.75, 0.82), 2.2)
	draw_arc(center, radius - 2.5, 0.0, TAU, 48, Color(0.86, 0.18, 0.22, 0.42), 1.0)
	for a: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		var d := Vector2(cos(a), sin(a))
		draw_line(center + d * (radius - 5.0), center + d * radius, Color(0.86, 0.18, 0.22, 0.75) if a == -PI * 0.5 or a == 0.0 else Color(0.60, 0.70, 0.80, 0.55), 1.8)

	# 5. Player FOV cone & directional arrow at radar center
	var dir_v := Vector2(sin(_smooth_yaw), -cos(_smooth_yaw))
	var right_v := Vector2(-dir_v.y, dir_v.x)
	var fov_pts := PackedVector2Array([
		center,
		center + (dir_v * 18.0 - right_v * 10.0),
		center + (dir_v * 18.0 + right_v * 10.0),
	])
	draw_colored_polygon(fov_pts, Color(0.35, 0.85, 0.95, 0.18))

	var arrow_pts := PackedVector2Array([
		center + dir_v * 8.0,
		center - dir_v * 5.0 + right_v * 5.5,
		center - dir_v * 2.5,
		center - dir_v * 5.0 - right_v * 5.5,
	])
	draw_colored_polygon(arrow_pts, Color(0.25, 0.92, 0.55, 1.0))
