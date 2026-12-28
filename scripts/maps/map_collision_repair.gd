class_name MapCollisionRepair
extends RefCounted
## One-time static collision repair and smooth building-entrance ramp pass for all arena maps.

const PROP_KEYWORDS := [
	"crate", "box", "barrel", "barrier", "container", "boulder", "rock",
	"pillar", "column", "desk", "table", "cabinet", "console", "generator",
	"sandbag", "pallet", "tank", "drum",
]

const SKIP_SOLID_MESH_KEYWORDS := [
	"floor", "ground", "wall", "roof", "ceiling", "trim", "window", "sill",
	"door", "frame", "light", "lamp", "decal", "grass", "leaf", "foliage",
	"vine", "fern", "bush", "moss", "water", "sky", "cloud", "rib", "beam",
]


static func apply_to_map(map_root: Node3D) -> void:
	if map_root == null:
		return
	var repair_root := map_root.get_node_or_null("MapCollisionRepairRoot") as StaticBody3D
	if repair_root != null:
		return
	repair_root = StaticBody3D.new()
	repair_root.name = "MapCollisionRepairRoot"
	repair_root.collision_layer = 1
	repair_root.collision_mask = 0
	map_root.add_child(repair_root)

	_repair_archways(map_root, repair_root)
	_repair_uncovered_solid_meshes(map_root, repair_root)
	_add_entrance_floor_ramps(map_root, repair_root)
	_repair_jungle_bridges(map_root, repair_root)


static func _repair_archways(map_root: Node3D, repair_root: StaticBody3D) -> void:
	var stack: Array[Node] = [map_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D:
			var n3 := cur as Node3D
			var lname := n3.name.to_lower()
			if (lname.contains("templearch") or lname.contains("ruinarch")) and not _has_collision_child(n3):
				# RuinArchway is ~5.8m wide x 4.8m tall x 1.35m deep; keep central ~2.8m opening clear.
				var left_cs := _make_box_collider(Vector3(1.45, 4.6, 1.35), n3.global_transform * Transform3D(Basis.IDENTITY, Vector3(-2.15, 2.3, 0.0)))
				var right_cs := _make_box_collider(Vector3(1.45, 4.6, 1.35), n3.global_transform * Transform3D(Basis.IDENTITY, Vector3(2.15, 2.3, 0.0)))
				var top_cs := _make_box_collider(Vector3(5.8, 1.1, 1.35), n3.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.25, 0.0)))
				repair_root.add_child(left_cs)
				repair_root.add_child(right_cs)
				repair_root.add_child(top_cs)
		for c in cur.get_children():
			stack.append(c)


static func _repair_uncovered_solid_meshes(map_root: Node3D, repair_root: StaticBody3D) -> void:
	var stack: Array[Node] = [map_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is StaticBody3D and cur != repair_root:
			_repair_single_body(cur as StaticBody3D, repair_root)
		elif cur is MeshInstance3D and not _has_collision_ancestor_or_sibling(cur):
			var mi := cur as MeshInstance3D
			if mi.mesh != null and mi.visible and _is_solid_prop_name(mi.name):
				var aabb := mi.mesh.get_aabb()
				var sz := aabb.size * mi.scale.abs()
				if sz.x >= 0.35 and sz.y >= 0.35 and sz.z >= 0.35:
					var center_local := aabb.position + aabb.size * 0.5
					var xf := mi.global_transform * Transform3D(Basis.IDENTITY, center_local)
					repair_root.add_child(_make_box_collider(sz, xf))
		for c in cur.get_children():
			stack.append(c)


static func _repair_single_body(body: StaticBody3D, repair_root: StaticBody3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	var shapes: Array[CollisionShape3D] = []
	_collect_body_parts(body, meshes, shapes)
	if shapes.is_empty():
		return
	var lname_body := body.name.to_lower()
	if lname_body.contains("ground") or lname_body.contains("floor") or lname_body.contains("terrain"):
		return
	var is_vehicle := lname_body.contains("truck") or lname_body.contains("apc") or lname_body.contains("tank") or lname_body.contains("jeep")
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or not mi.visible:
			continue
		var lname := mi.name.to_lower()
		var skip_mesh := false
		for kw: String in SKIP_SOLID_MESH_KEYWORDS:
			if lname.contains(kw):
				skip_mesh = true
				break
		if skip_mesh:
			continue
		var is_named_prop := _is_solid_prop_name(mi.name) or lname_body.contains("interior")
		var is_auto_mesh := mi.name.begins_with("@MeshInstance3D@") or mi.name.begins_with("Mesh")
		if not is_vehicle and not is_named_prop and not is_auto_mesh:
			continue
		var aabb := mi.mesh.get_aabb()
		var sz := aabb.size * mi.scale.abs()
		if sz.x < 0.45 and sz.z < 0.45:
			continue
		var rel_center := body.global_transform.affine_inverse() * (mi.global_transform * (aabb.position + aabb.size * 0.5))
		var min_y := rel_center.y - sz.y * 0.5
		var max_y := rel_center.y + sz.y * 0.5
		if min_y > 2.2 or max_y < 0.15:
			continue
		var covered := false
		for cs: CollisionShape3D in shapes:
			if cs.shape is BoxShape3D:
				var bs := (cs.shape as BoxShape3D).size
				var diff := (cs.position - rel_center).abs()
				if diff.x <= bs.x * 0.5 + 0.15 and diff.z <= bs.z * 0.5 + 0.15 and diff.y <= bs.y * 0.5 + 0.35:
					covered = true
					break
			elif cs.position.distance_to(rel_center) < maxf(1.2, maxf(sz.x, sz.z) * 0.5):
				covered = true
				break
		if not covered:
			var world_xf := mi.global_transform * Transform3D(Basis.IDENTITY, aabb.position + aabb.size * 0.5)
			repair_root.add_child(_make_box_collider(sz, world_xf))


static func _add_entrance_floor_ramps(map_root: Node3D, repair_root: StaticBody3D) -> void:
	var stack: Array[Node] = [map_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if cs.shape is BoxShape3D and cs.get_parent() != repair_root:
				var bs := (cs.shape as BoxShape3D).size
				var lname := (cs.name + " " + cs.get_parent().name).to_lower()
				var skip := false
				for kw: String in ["ramp", "bridge", "stair", "step", "causeway", "roof", "wall"]:
					if lname.contains(kw):
						skip = true
						break
				if not skip and bs.x >= 4.0 and bs.z >= 4.0 and bs.y <= 0.8:
					var gpos := cs.global_position
					var top_y := gpos.y + bs.y * 0.5
					if top_y >= 0.08 and top_y <= 0.45:
						_build_perimeter_ramp_collar(repair_root, gpos, bs.x, bs.z, top_y)
		for c in cur.get_children():
			stack.append(c)


static func _build_perimeter_ramp_collar(repair_root: StaticBody3D, center: Vector3, sx: float, sz: float, top_y: float) -> void:
	var hx := sx * 0.5
	var hz := sz * 0.5
	var skirt := 1.45
	var overlap := 0.25
	var base_y := maxf(-0.05, top_y - 0.32)
	var rise := top_y - base_y
	if rise <= 0.04:
		return
	var slope_angle := atan2(rise, skirt)
	var slope_len := sqrt(skirt * skirt + rise * rise)
	var mid_y := (base_y + top_y) * 0.5 - 0.015

	# 4 thin angled ramp slabs (North -Z, South +Z, West -X, East +X) overlapping 0.25m into slab
	var thickness := 0.08
	# North (-Z): slopes up toward +Z (-angle around X lifts +Z)
	repair_root.add_child(_make_ramp_box(
		Vector3(sx + skirt * 2.0, thickness, slope_len),
		Vector3(center.x, mid_y, center.z - hz - skirt * 0.5 + overlap),
		Vector3(-slope_angle, 0.0, 0.0)
	))
	# South (+Z): slopes up toward -Z (+angle around X lifts -Z)
	repair_root.add_child(_make_ramp_box(
		Vector3(sx + skirt * 2.0, thickness, slope_len),
		Vector3(center.x, mid_y, center.z + hz + skirt * 0.5 - overlap),
		Vector3(slope_angle, 0.0, 0.0)
	))
	# West (-X): slopes up toward +X (+angle around Z lifts +X)
	repair_root.add_child(_make_ramp_box(
		Vector3(slope_len, thickness, sz + skirt * 2.0),
		Vector3(center.x - hx - skirt * 0.5 + overlap, mid_y, center.z),
		Vector3(0.0, 0.0, slope_angle)
	))
	# East (+X): slopes up toward -X (-angle around Z lifts -X)
	repair_root.add_child(_make_ramp_box(
		Vector3(slope_len, thickness, sz + skirt * 2.0),
		Vector3(center.x + hx + skirt * 0.5 - overlap, mid_y, center.z),
		Vector3(0.0, 0.0, -slope_angle)
	))


static func _make_ramp_box(size: Vector3, pos: Vector3, rot_rad: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.transform = Transform3D(Basis.from_euler(rot_rad), pos)
	return cs


static func _repair_jungle_bridges(map_root: Node3D, repair_root: StaticBody3D) -> void:
	for bname: String in ["WoodenBridgeDeck", "StoneBridgeDeck", "FordCauseway"]:
		var deck := map_root.find_child(bname, true, false) as StaticBody3D
		if deck == null:
			continue
		var cs := deck.get_node_or_null("Collision") as CollisionShape3D
		if cs == null or not (cs.shape is BoxShape3D):
			continue
		var bs := (cs.shape as BoxShape3D).size
		var mi := deck.get_node_or_null("Mesh") as MeshInstance3D
		var mat: Material = mi.material_override if mi != null else null
		var center := cs.global_position
		var top_y := center.y + bs.y * 0.5
		var base_y := -0.04
		var rise := top_y - base_y
		if rise <= 0.04:
			continue
		var skirt := clampf(rise * 4.2, 1.4, 2.6)
		var overlap := 0.25
		var slope_angle := atan2(rise, skirt)
		var slope_len := sqrt(skirt * skirt + rise * rise)
		var thickness := 0.12
		var mid_y := (base_y + top_y) * 0.5 - thickness * 0.5 + 0.02
		var ramp_w := maxf(2.0, bs.z - 0.6)
		var hx := bs.x * 0.5

		var west_pos := Vector3(center.x - hx - skirt * 0.5 + overlap, mid_y, center.z)
		var east_pos := Vector3(center.x + hx + skirt * 0.5 - overlap, mid_y, center.z)
		var ramp_size := Vector3(slope_len, thickness, ramp_w)
		repair_root.add_child(_make_ramp_box(ramp_size, west_pos, Vector3(0.0, 0.0, slope_angle)))
		repair_root.add_child(_make_ramp_box(ramp_size, east_pos, Vector3(0.0, 0.0, -slope_angle)))

		if not GameStateManager.is_dedicated_server:
			for pair: Array in [[west_pos, Vector3(0.0, 0.0, slope_angle)], [east_pos, Vector3(0.0, 0.0, -slope_angle)]]:
				var rmesh := MeshInstance3D.new()
				var bmesh := BoxMesh.new()
				bmesh.size = ramp_size
				rmesh.mesh = bmesh
				rmesh.material_override = mat
				rmesh.transform = Transform3D(Basis.from_euler(pair[1] as Vector3), pair[0] as Vector3)
				map_root.add_child(rmesh)


static func _make_box_collider(size: Vector3, world_xf: Transform3D) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.transform = world_xf
	return cs


static func _collect_body_parts(body: Node, meshes: Array[MeshInstance3D], shapes: Array[CollisionShape3D]) -> void:
	for c in body.get_children():
		if c is StaticBody3D:
			continue
		if c is MeshInstance3D:
			meshes.append(c as MeshInstance3D)
		elif c is CollisionShape3D:
			shapes.append(c as CollisionShape3D)
		_collect_body_parts(c, meshes, shapes)


static func _has_collision_child(n: Node) -> bool:
	for c in n.get_children():
		if c is StaticBody3D or c is CollisionShape3D:
			return true
	return false


static func _has_collision_ancestor_or_sibling(n: Node) -> bool:
	var cur: Node = n
	while cur != null:
		if cur is CollisionObject3D:
			return true
		if cur is CSGShape3D and (cur as CSGShape3D).use_collision:
			return true
		cur = cur.get_parent()
	var p := n.get_parent()
	if p != null:
		for c in p.get_children():
			if c is StaticBody3D or c is CollisionShape3D:
				return true
	return false


static func _is_solid_prop_name(node_name: String) -> bool:
	var lname := node_name.to_lower()
	for kw: String in PROP_KEYWORDS:
		if lname.contains(kw):
			return true
	return false
