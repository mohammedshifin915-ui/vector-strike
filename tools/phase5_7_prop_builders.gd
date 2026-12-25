class_name Phase57PropBuilders
extends RefCounted
## Shared multi-part 3D architectural, vehicle, and military prop builders (no box-only placeholders).


static func make_mat(color: Color, roughness: float = 0.75, metallic: float = 0.0, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission_energy
	return m


static func add_box_mesh(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func add_cyl_mesh(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, top_r: float = -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_r < 0.0 else top_r
	cm.height = height
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func add_box_collider(body: StaticBody3D, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)


static func add_detailed_building(
	parent: Node3D,
	bname: String,
	pos: Vector3,
	size: Vector3,
	yaw_deg: float,
	wall_mat: Material,
	trim_mat: Material,
	glass_mat: Material,
	shutter_mat: Material,
	has_balconies: bool = true
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = bname
	body.collision_layer = 1
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(body)

	var w := size.x
	var h := size.y
	var d := size.z

	# Main structural core + collision
	add_box_mesh(body, Vector3(w, h, d), Vector3(0, h * 0.5, 0), wall_mat)
	add_box_collider(body, Vector3(w + 0.2, h, d + 0.2), Vector3(0, h * 0.5, 0))

	# Base plinth & top parapet cornice
	add_box_mesh(body, Vector3(w + 0.5, 0.7, d + 0.5), Vector3(0, 0.35, 0), trim_mat)
	add_box_mesh(body, Vector3(w + 0.6, 0.55, d + 0.6), Vector3(0, h + 0.15, 0), trim_mat)
	# Parapet rim walls
	add_box_mesh(body, Vector3(w + 0.4, 0.7, 0.35), Vector3(0, h + 0.65, d * 0.5), trim_mat)
	add_box_mesh(body, Vector3(w + 0.4, 0.7, 0.35), Vector3(0, h + 0.65, -d * 0.5), trim_mat)
	add_box_mesh(body, Vector3(0.35, 0.7, d), Vector3(w * 0.5, h + 0.65, 0), trim_mat)
	add_box_mesh(body, Vector3(0.35, 0.7, d), Vector3(-w * 0.5, h + 0.65, 0), trim_mat)

	# Corner concrete pilasters
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box_mesh(body, Vector3(0.65, h + 0.3, 0.65), Vector3(sx * (w * 0.5 - 0.1), h * 0.5, sz * (d * 0.5 - 0.1)), trim_mat)

	# Framed windows across storeys on front/back (+Z / -Z)
	var floors := clampi(int(h / 3.6), 1, 5)
	var cols := clampi(int(w / 3.6), 2, 6)
	for f in range(floors):
		var wy := 2.4 + float(f) * 3.4
		if wy > h - 1.2:
			break
		for c in range(cols):
			var wx := -w * 0.5 + (float(c) + 0.5) * (w / float(cols))
			for side: float in [-1.0, 1.0]:
				var wz: float = side * (d * 0.5 + 0.06)
				# Frame + glass + sill
				add_box_mesh(body, Vector3(1.55, 1.75, 0.14), Vector3(wx, wy, wz), trim_mat)
				add_box_mesh(body, Vector3(1.25, 1.45, 0.18), Vector3(wx, wy, wz), glass_mat)
				add_box_mesh(body, Vector3(1.75, 0.16, 0.28), Vector3(wx, wy - 0.92, wz + side * 0.06), trim_mat)
		if has_balconies and f >= 1 and f <= 2:
			add_box_mesh(body, Vector3(w * 0.55, 0.2, 1.3), Vector3(0, wy - 1.0, d * 0.5 + 0.65), trim_mat)
			add_box_mesh(body, Vector3(w * 0.55, 0.85, 0.1), Vector3(0, wy - 0.55, d * 0.5 + 1.25), shutter_mat)

	# Ground-level storefront shutter & entrance canopy
	add_box_mesh(body, Vector3(3.2, 2.7, 0.22), Vector3(0, 1.45, d * 0.5 + 0.08), shutter_mat)
	add_box_mesh(body, Vector3(4.2, 0.22, 1.6), Vector3(0, 3.05, d * 0.5 + 0.78), trim_mat)
	# Exterior drainpipe
	add_cyl_mesh(body, 0.11, h, Vector3(w * 0.5 + 0.12, h * 0.5, d * 0.35), shutter_mat)

	# Rooftop HVAC units & exhaust vents
	add_box_mesh(body, Vector3(2.2, 1.1, 1.6), Vector3(-w * 0.22, h + 0.85, -d * 0.18), shutter_mat)
	add_box_mesh(body, Vector3(1.5, 0.85, 1.3), Vector3(w * 0.24, h + 0.72, d * 0.15), trim_mat)
	add_cyl_mesh(body, 0.32, 1.2, Vector3(w * 0.1, h + 0.9, -d * 0.25), shutter_mat)
	return body


static func add_detailed_car(parent: Node3D, cname: String, pos: Vector3, yaw_deg: float, paint_mat: Material, is_van: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = cname
	body.collision_layer = 1
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(body)

	var dark_mat := make_mat(Color(0.10, 0.11, 0.12), 0.85, 0.1)
	var rim_mat := make_mat(Color(0.65, 0.68, 0.72), 0.35, 0.8)
	var glass_mat := make_mat(Color(0.14, 0.20, 0.26), 0.12, 0.3)
	var head_mat := make_mat(Color(0.95, 0.92, 0.80), 0.2, 0.1, 0.7)
	var tail_mat := make_mat(Color(0.85, 0.14, 0.12), 0.2, 0.1, 0.6)

	var length := 4.8 if is_van else 4.4
	var width := 2.05 if is_van else 1.88
	var cab_h := 1.45 if is_van else 0.72
	var cab_len := 3.3 if is_van else 2.1

	# Lower body & bumpers
	add_box_mesh(body, Vector3(width, 0.72, length), Vector3(0, 0.62, 0), paint_mat)
	add_box_mesh(body, Vector3(width + 0.08, 0.24, 0.24), Vector3(0, 0.36, length * 0.5 + 0.05), dark_mat)
	add_box_mesh(body, Vector3(width + 0.08, 0.24, 0.24), Vector3(0, 0.36, -length * 0.5 - 0.05), dark_mat)

	# Upper cabin + angled windshield
	var cab_z := -0.45 if is_van else -0.22
	add_box_mesh(body, Vector3(width - 0.18, cab_h, cab_len), Vector3(0, 0.98 + cab_h * 0.5, cab_z), paint_mat)
	add_box_mesh(body, Vector3(width - 0.24, cab_h * 0.72, 0.12), Vector3(0, 0.98 + cab_h * 0.48, cab_z + cab_len * 0.5 + 0.04), glass_mat, Vector3(-18, 0, 0))
	add_box_mesh(body, Vector3(width - 0.14, cab_h * 0.62, cab_len * 0.76), Vector3(0, 0.98 + cab_h * 0.5, cab_z), glass_mat)

	# Headlights & taillights
	for sx in [-0.66, 0.66]:
		add_box_mesh(body, Vector3(0.34, 0.18, 0.08), Vector3(sx, 0.70, length * 0.5 + 0.02), head_mat)
		add_box_mesh(body, Vector3(0.34, 0.18, 0.08), Vector3(sx, 0.70, -length * 0.5 - 0.02), tail_mat)

	# 4 Wheels with metallic rims
	for wx in [-width * 0.5 + 0.04, width * 0.5 - 0.04]:
		for wz in [-length * 0.31, length * 0.31]:
			add_cyl_mesh(body, 0.38, 0.26, Vector3(wx, 0.38, wz), dark_mat, Vector3(0, 0, 90))
			add_cyl_mesh(body, 0.21, 0.28, Vector3(wx, 0.38, wz), rim_mat, Vector3(0, 0, 90))

	add_box_collider(body, Vector3(width + 0.1, 1.85, length + 0.15), Vector3(0, 0.95, 0))
	return body


static func add_military_vehicle(parent: Node3D, vname: String, pos: Vector3, yaw_deg: float, olive_mat: Material, is_apc: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = vname
	body.collision_layer = 1
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(body)

	var tire_mat := make_mat(Color(0.09, 0.10, 0.10), 0.9, 0.05)
	var steel_mat := make_mat(Color(0.20, 0.22, 0.20), 0.5, 0.7)
	var canvas_mat := make_mat(Color(0.29, 0.31, 0.22), 0.92, 0.0)
	var glass_mat := make_mat(Color(0.16, 0.22, 0.24), 0.15, 0.3)

	if is_apc:
		add_box_mesh(body, Vector3(2.8, 1.35, 6.2), Vector3(0, 1.25, 0), olive_mat)
		add_box_mesh(body, Vector3(2.5, 0.75, 1.4), Vector3(0, 1.15, 3.0), olive_mat, Vector3(-22, 0, 0))
		add_cyl_mesh(body, 0.85, 0.55, Vector3(0, 2.2, 0.3), steel_mat, Vector3.ZERO, 0.68)
		add_cyl_mesh(body, 0.08, 2.1, Vector3(0, 2.25, 1.55), steel_mat, Vector3(90, 0, 0))
	else:
		# Cargo truck: cab + hood + ribbed cargo bed
		add_box_mesh(body, Vector3(2.5, 1.35, 1.9), Vector3(0, 1.55, 1.9), olive_mat)
		add_box_mesh(body, Vector3(2.3, 0.95, 1.25), Vector3(0, 1.25, 3.15), olive_mat)
		add_box_mesh(body, Vector3(2.1, 0.55, 0.12), Vector3(0, 1.85, 2.86), glass_mat, Vector3(-12, 0, 0))
		add_box_mesh(body, Vector3(2.6, 1.95, 4.1), Vector3(0, 1.95, -1.2), canvas_mat)
		add_box_mesh(body, Vector3(2.65, 0.35, 4.2), Vector3(0, 0.95, -1.2), steel_mat)

	for wx in [-1.32, 1.32]:
		for wz in [-2.2, 0.0, 2.3]:
			add_cyl_mesh(body, 0.55, 0.36, Vector3(wx, 0.55, wz), tire_mat, Vector3(0, 0, 90))
			add_cyl_mesh(body, 0.28, 0.38, Vector3(wx, 0.55, wz), steel_mat, Vector3(0, 0, 90))

	add_box_collider(body, Vector3(2.9, 2.7, 6.6), Vector3(0, 1.35, 0))
	return body


static func add_guard_tower(parent: Node3D, tname: String, pos: Vector3, yaw_deg: float, steel_mat: Material, wood_mat: Material, lamp_mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = tname
	body.collision_layer = 1
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(body)

	var deck_h := 4.4
	# 4 corner steel legs + cross braces
	for sx in [-1.6, 1.6]:
		for sz in [-1.6, 1.6]:
			add_cyl_mesh(body, 0.14, deck_h, Vector3(sx, deck_h * 0.5, sz), steel_mat)
			add_box_collider(body, Vector3(0.35, deck_h, 0.35), Vector3(sx, deck_h * 0.5, sz))
	add_box_mesh(body, Vector3(3.3, 0.12, 0.12), Vector3(0, 2.1, 1.6), steel_mat)
	add_box_mesh(body, Vector3(3.3, 0.12, 0.12), Vector3(0, 2.1, -1.6), steel_mat)

	# Upper deck & railings
	add_box_mesh(body, Vector3(4.0, 0.28, 4.0), Vector3(0, deck_h, 0), wood_mat)
	add_box_collider(body, Vector3(4.0, 0.3, 4.0), Vector3(0, deck_h, 0))
	for side in [-1.9, 1.9]:
		add_box_mesh(body, Vector3(4.0, 1.0, 0.12), Vector3(0, deck_h + 0.6, side), steel_mat)
		add_box_collider(body, Vector3(4.0, 1.0, 0.2), Vector3(0, deck_h + 0.6, side))
	add_box_mesh(body, Vector3(0.12, 1.0, 4.0), Vector3(1.9, deck_h + 0.6, 0), steel_mat)
	add_box_collider(body, Vector3(0.2, 1.0, 4.0), Vector3(1.9, deck_h + 0.6, 0))

	# Roof canopy + corner posts + searchlight
	for sx in [-1.8, 1.8]:
		for sz in [-1.8, 1.8]:
			add_cyl_mesh(body, 0.08, 2.4, Vector3(sx, deck_h + 1.2, sz), steel_mat)
	add_box_mesh(body, Vector3(4.3, 0.22, 4.3), Vector3(0, deck_h + 2.45, 0), steel_mat)
	add_cyl_mesh(body, 0.24, 0.42, Vector3(1.5, deck_h + 1.25, 1.5), lamp_mat, Vector3(65, 35, 0))

	# Walkable ramp stairs on -X side
	var ramp_len := 7.8
	add_box_mesh(body, Vector3(ramp_len, 0.25, 1.7), Vector3(-4.6, deck_h * 0.5, 0.0), wood_mat, Vector3(0, 0, 35.0))
	add_box_collider(body, Vector3(ramp_len, 0.3, 1.7), Vector3(-4.6, deck_h * 0.5, 0.0), Vector3(0, 0, 35.0))
	return body


static func add_fuel_tank(parent: Node3D, fname: String, pos: Vector3, yaw_deg: float, tank_mat: Material, steel_mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = fname
	body.collision_layer = 1
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(body)

	# Cradle supports
	add_box_mesh(body, Vector3(2.8, 1.2, 0.5), Vector3(0, 0.6, -2.2), steel_mat)
	add_box_mesh(body, Vector3(2.8, 1.2, 0.5), Vector3(0, 0.6, 2.2), steel_mat)
	# Horizontal cylinder + end domes
	add_cyl_mesh(body, 1.45, 6.2, Vector3(0, 2.2, 0), tank_mat, Vector3(90, 0, 0))
	for sz in [-3.1, 3.1]:
		var cap := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.45
		sm.height = 2.9
		cap.mesh = sm
		cap.material_override = tank_mat
		cap.position = Vector3(0, 2.2, sz)
		body.add_child(cap)
	# Top pipe manifold
	add_cyl_mesh(body, 0.14, 4.4, Vector3(0, 3.78, 0), steel_mat, Vector3(90, 0, 0))
	add_box_collider(body, Vector3(3.0, 3.6, 7.6), Vector3(0, 1.8, 0))
	return body


static func add_streetlight(parent: Node3D, pos: Vector3, yaw_deg: float, pole_mat: Material, lamp_mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(body)

	add_cyl_mesh(body, 0.14, 6.4, Vector3(0, 3.2, 0), pole_mat, Vector3.ZERO, 0.08)
	add_box_mesh(body, Vector3(0.14, 0.14, 1.8), Vector3(0, 6.2, 0.8), pole_mat, Vector3(-12, 0, 0))
	add_box_mesh(body, Vector3(0.45, 0.16, 0.75), Vector3(0, 6.32, 1.55), lamp_mat)
	add_box_collider(body, Vector3(0.4, 6.4, 0.4), Vector3(0, 3.2, 0))
	return body


static func add_accessible_building(
	parent: Node3D,
	bname: String,
	pos: Vector3,
	size: Vector3,
	yaw_deg: float,
	wall_mat: Material,
	trim_mat: Material,
	glass_mat: Material,
	shutter_mat: Material,
	floor_mat: Material,
	interior_theme: String = "office",
	has_back_door: bool = true
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = bname
	body.collision_layer = 1
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(body)

	var w := size.x
	var h := size.y
	var d := size.z
	var wt := 0.55
	var door_w := 3.4
	var door_h := 2.9

	# Floor slab & ceiling roof slab (walkable interior at y = 0.22 local)
	add_box_mesh(body, Vector3(w, 0.22, d), Vector3(0, 0.11, 0), floor_mat)
	add_box_collider(body, Vector3(w, 0.22, d), Vector3(0, 0.11, 0))
	add_box_mesh(body, Vector3(w + 0.5, 0.45, d + 0.5), Vector3(0, h + 0.15, 0), trim_mat)
	add_box_collider(body, Vector3(w + 0.5, 0.45, d + 0.5), Vector3(0, h + 0.15, 0))

	# Parapet rim walls
	add_box_mesh(body, Vector3(w + 0.4, 0.65, 0.3), Vector3(0, h + 0.6, d * 0.5), trim_mat)
	add_box_mesh(body, Vector3(w + 0.4, 0.65, 0.3), Vector3(0, h + 0.6, -d * 0.5), trim_mat)
	add_box_mesh(body, Vector3(0.3, 0.65, d), Vector3(w * 0.5, h + 0.6, 0), trim_mat)
	add_box_mesh(body, Vector3(0.3, 0.65, d), Vector3(-w * 0.5, h + 0.6, 0), trim_mat)

	# Side walls (-X / +X)
	add_box_mesh(body, Vector3(wt, h, d), Vector3(-w * 0.5 + wt * 0.5, h * 0.5, 0), wall_mat)
	add_box_collider(body, Vector3(wt, h, d), Vector3(-w * 0.5 + wt * 0.5, h * 0.5, 0))
	add_box_mesh(body, Vector3(wt, h, d), Vector3(w * 0.5 - wt * 0.5, h * 0.5, 0), wall_mat)
	add_box_collider(body, Vector3(wt, h, d), Vector3(w * 0.5 - wt * 0.5, h * 0.5, 0))

	# Front (+Z) wall with open doorway + frame + lintel + canopy
	var seg_w := maxf(1.2, (w - door_w) * 0.5)
	for sx: float in [-1.0, 1.0]:
		var wx: float = sx * (door_w * 0.5 + seg_w * 0.5)
		add_box_mesh(body, Vector3(seg_w, h, wt), Vector3(wx, h * 0.5, d * 0.5 - wt * 0.5), wall_mat)
		add_box_collider(body, Vector3(seg_w, h, wt), Vector3(wx, h * 0.5, d * 0.5 - wt * 0.5))
		# Exterior framed windows on front wall
		add_box_mesh(body, Vector3(minf(2.2, seg_w * 0.65), 1.6, 0.14), Vector3(wx, 2.4, d * 0.5 + 0.05), trim_mat)
		add_box_mesh(body, Vector3(minf(1.9, seg_w * 0.55), 1.3, 0.18), Vector3(wx, 2.4, d * 0.5 + 0.05), glass_mat)
	add_box_mesh(body, Vector3(door_w, h - door_h, wt), Vector3(0, door_h + (h - door_h) * 0.5, d * 0.5 - wt * 0.5), wall_mat)
	add_box_collider(body, Vector3(door_w, h - door_h, wt), Vector3(0, door_h + (h - door_h) * 0.5, d * 0.5 - wt * 0.5))
	# Door frame jambs & canopy
	add_box_mesh(body, Vector3(0.22, door_h, wt + 0.2), Vector3(-door_w * 0.5, door_h * 0.5, d * 0.5 - wt * 0.5), shutter_mat)
	add_box_mesh(body, Vector3(0.22, door_h, wt + 0.2), Vector3(door_w * 0.5, door_h * 0.5, d * 0.5 - wt * 0.5), shutter_mat)
	add_box_mesh(body, Vector3(door_w + 1.0, 0.22, 1.5), Vector3(0, door_h + 0.12, d * 0.5 + 0.65), trim_mat)

	# Back (-Z) wall: open rear doorway if has_back_door else solid wall with windows
	if has_back_door:
		for sx: float in [-1.0, 1.0]:
			var wx: float = sx * (door_w * 0.5 + seg_w * 0.5)
			add_box_mesh(body, Vector3(seg_w, h, wt), Vector3(wx, h * 0.5, -d * 0.5 + wt * 0.5), wall_mat)
			add_box_collider(body, Vector3(seg_w, h, wt), Vector3(wx, h * 0.5, -d * 0.5 + wt * 0.5))
		add_box_mesh(body, Vector3(door_w, h - door_h, wt), Vector3(0, door_h + (h - door_h) * 0.5, -d * 0.5 + wt * 0.5), wall_mat)
		add_box_collider(body, Vector3(door_w, h - door_h, wt), Vector3(0, door_h + (h - door_h) * 0.5, -d * 0.5 + wt * 0.5))
		add_box_mesh(body, Vector3(0.22, door_h, wt + 0.2), Vector3(-door_w * 0.5, door_h * 0.5, -d * 0.5 + wt * 0.5), shutter_mat)
		add_box_mesh(body, Vector3(0.22, door_h, wt + 0.2), Vector3(door_w * 0.5, door_h * 0.5, -d * 0.5 + wt * 0.5), shutter_mat)
	else:
		add_box_mesh(body, Vector3(w, h, wt), Vector3(0, h * 0.5, -d * 0.5 + wt * 0.5), wall_mat)
		add_box_collider(body, Vector3(w, h, wt), Vector3(0, h * 0.5, -d * 0.5 + wt * 0.5))

	# Corner pilasters
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box_mesh(body, Vector3(0.6, h + 0.2, 0.6), Vector3(sx * (w * 0.5 - 0.1), h * 0.5, sz * (d * 0.5 - 0.1)), trim_mat)

	# Interior details & LOD-culled furniture
	add_interior_furniture(body, w, h, d, trim_mat, shutter_mat, interior_theme)
	return body


static func add_interior_furniture(
	parent: Node3D,
	w: float,
	h: float,
	d: float,
	trim_mat: Material,
	metal_mat: Material,
	theme_id: String = "office"
) -> void:
	var props := Node3D.new()
	props.name = "InteriorProps"
	parent.add_child(props)

	var screen_col := Color(0.22, 0.72, 0.92) if theme_id != "military" else Color(0.92, 0.32, 0.24)
	var screen_mat := make_mat(screen_col, 0.2, 0.0, 1.4)
	var lamp_mat := make_mat(Color(0.88, 0.94, 1.0) if theme_id == "arctic" else Color(1.0, 0.95, 0.84), 0.2, 0.0, 1.5)
	var desk_mat := make_mat(Color(0.32, 0.26, 0.20) if theme_id == "office" else Color(0.22, 0.26, 0.24), 0.78, 0.15)

	# Ceiling light strips (zero real-time OmniLight3D cost)
	for lx: float in [-w * 0.22, w * 0.22]:
		var lm := add_box_mesh(props, Vector3(2.2, 0.10, 0.45), Vector3(lx, h - 0.22, 0), lamp_mat)
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lm.visibility_range_end = 48.0

	# Interior overhead pipe run
	var pipe := add_cyl_mesh(props, 0.10, w - 2.0, Vector3(0, h - 0.45, -d * 0.30), metal_mat, Vector3(0, 0, 90))
	pipe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pipe.visibility_range_end = 48.0

	# Left-side desk + computer terminal
	var dx := -w * 0.28
	var dz := -d * 0.18
	var desk := add_box_mesh(props, Vector3(2.4, 0.78, 1.0), Vector3(dx, 0.61, dz), desk_mat)
	desk.visibility_range_end = 48.0
	var mon := add_box_mesh(props, Vector3(0.95, 0.55, 0.08), Vector3(dx, 1.32, dz - 0.25), screen_mat)
	mon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mon.visibility_range_end = 48.0
	if parent is StaticBody3D:
		add_box_collider(parent as StaticBody3D, Vector3(2.4, 0.78, 1.0), Vector3(dx, 0.61, dz))

	# Right-side storage shelf / server rack
	var sx := w * 0.28
	var sz := d * 0.16
	var rack := add_box_mesh(props, Vector3(1.2, 2.2, 2.4), Vector3(sx, 1.32, sz), trim_mat)
	rack.visibility_range_end = 48.0
	var rlight := add_box_mesh(props, Vector3(0.08, 1.6, 0.35), Vector3(sx - 0.62, 1.4, sz), screen_mat)
	rlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rlight.visibility_range_end = 48.0
	if parent is StaticBody3D:
		add_box_collider(parent as StaticBody3D, Vector3(1.2, 2.2, 2.4), Vector3(sx, 1.32, sz))

	# Central tactical table / counter cover (allows interior gunfights without blocking doors)
	if w >= 12.0:
		var tbl := add_box_mesh(props, Vector3(2.6, 0.92, 1.3), Vector3(0, 0.68, 0), metal_mat)
		tbl.visibility_range_end = 48.0
		if parent is StaticBody3D:
			add_box_collider(parent as StaticBody3D, Vector3(2.6, 0.92, 1.3), Vector3(0, 0.68, 0))
