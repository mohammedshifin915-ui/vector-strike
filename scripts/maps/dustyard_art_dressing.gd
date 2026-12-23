class_name DustyardArtDressing
extends Node3D
## Non-colliding Android-optimized environment art dressing for DUSTYARD:
## terrain surface transitions (asphalt, dry dirt, gravel) and MultiMesh sparse vegetation & rocks.

const MAT_DIRT := preload("res://resources/materials/dustyard/mat_dry_dirt.tres")
const MAT_GRAVEL := preload("res://resources/materials/dustyard/mat_gravel_rock.tres")
const MAT_ASPHALT := preload("res://resources/materials/dustyard/mat_asphalt_yard.tres")
const MAT_ROCK := preload("res://resources/materials/dustyard/mat_desert_rock.tres")
const MAT_GRASS := preload("res://resources/materials/dustyard/mat_desert_grass.tres")


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		return
	_build_terrain_patches()
	var avoid_spawns := _collect_spawn_positions()
	_build_grass_multimesh(avoid_spawns)
	_build_shrub_multimesh(avoid_spawns)
	_build_rock_multimesh(avoid_spawns)
	_build_distant_mountains()


func _collect_spawn_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var parent_map := get_parent()
	if parent_map == null:
		return out
	var sp_root := parent_map.get_node_or_null("SpawnPoints")
	if sp_root != null:
		for c in sp_root.get_children():
			if c is Node3D:
				out.append((c as Node3D).global_position)
	return out


func _is_clear_of_spawns(pos: Vector3, spawns: Array[Vector3], min_dist: float = 5.5) -> bool:
	for sp: Vector3 in spawns:
		if Vector2(pos.x, pos.z).distance_to(Vector2(sp.x, sp.z)) < min_dist:
			return false
	return true


func _add_ground_patch(patch_name: String, pos: Vector3, size: Vector2, mat: Material, lod_end: float = 135.0) -> void:
	var mi := MeshInstance3D.new()
	mi.name = patch_name
	var plane := PlaneMesh.new()
	plane.size = size
	mi.mesh = plane
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = lod_end
	add_child(mi)


func _build_terrain_patches() -> void:
	# Weathered military asphalt service lane along Loading Dock & Central East approach
	_add_ground_patch("AsphaltDockRoad", Vector3(44.0, 0.018, 0.0), Vector2(22.0, 118.0), MAT_ASPHALT)
	_add_ground_patch("AsphaltCrossRoad", Vector3(8.0, 0.016, 0.0), Vector2(56.0, 12.0), MAT_ASPHALT)

	# Compacted dry dirt work pads around Warehouse, Container Yard, and Generator Station
	_add_ground_patch("DirtWarehouseApron", Vector3(-42.0, 0.012, -24.0), Vector2(52.0, 64.0), MAT_DIRT)
	_add_ground_patch("DirtGeneratorPad", Vector3(-56.0, 0.012, 42.0), Vector2(46.0, 38.0), MAT_DIRT)
	_add_ground_patch("DirtContainerYard", Vector3(6.0, 0.011, -38.0), Vector2(58.0, 44.0), MAT_DIRT)

	# Gravel & rocky desert perimeter aprons
	_add_ground_patch("GravelPerimeterNorth", Vector3(0.0, 0.010, -64.0), Vector2(164.0, 18.0), MAT_GRAVEL)
	_add_ground_patch("GravelPerimeterSouth", Vector3(0.0, 0.010, 64.0), Vector2(164.0, 18.0), MAT_GRAVEL)


func _create_crossed_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := 0.42
	var h := 0.62
	var angles := [0.0, PI * 0.33, PI * 0.66]
	for a: float in angles:
		var dx := cos(a) * half_w
		var dz := sin(a) * half_w
		var v0 := Vector3(-dx, 0.0, -dz)
		var v1 := Vector3(dx, 0.0, dz)
		var v2 := Vector3(dx, h, dz)
		var v3 := Vector3(-dx, h, -dz)
		var n := Vector3(-sin(a), 0.35, cos(a)).normalized()
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(v0)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(v1)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(v2)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(v0)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(v2)
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(v3)
	return st.commit()


func _build_grass_multimesh(spawns: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41051
	var transforms: Array[Transform3D] = []
	for _i in range(520):
		var px := rng.randf_range(-84.0, 84.0)
		var pz := rng.randf_range(-69.0, 69.0)
		# Keep central combat pad and main asphalt road clear
		if absf(px) < 18.0 and absf(pz) < 20.0:
			continue
		if px > 32.0 and px < 56.0:
			continue
		var pos := Vector3(px, 0.0, pz)
		if not _is_clear_of_spawns(pos, spawns, 5.5):
			continue
		var sx := rng.randf_range(0.75, 1.35)
		var sy := rng.randf_range(0.65, 1.45)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sx))
		transforms.append(Transform3D(b, pos))
		if transforms.size() >= 240:
			break

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _create_crossed_grass_mesh()
	mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		mm.set_instance_transform(idx, transforms[idx])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "DesertGrassTufts"
	mmi.multimesh = mm
	mmi.material_override = MAT_GRASS
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 70.0
	add_child(mmi)


func _build_shrub_multimesh(spawns: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41052
	var transforms: Array[Transform3D] = []
	for _i in range(120):
		var edge := rng.randi() % 2
		var px := rng.randf_range(-86.0, 86.0)
		var pz := rng.randf_range(58.0, 70.0) * (-1.0 if edge == 0 else 1.0)
		var pos := Vector3(px, 0.22, pz)
		if not _is_clear_of_spawns(pos, spawns, 6.0):
			continue
		var sx := rng.randf_range(0.65, 1.15)
		var sy := rng.randf_range(0.42, 0.72)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sx))
		transforms.append(Transform3D(b, pos))
		if transforms.size() >= 32:
			break

	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radius = 0.65
	shrub_mesh.height = 0.9
	shrub_mesh.radial_segments = 6
	shrub_mesh.rings = 3

	var shrub_mat := StandardMaterial3D.new()
	shrub_mat.albedo_color = Color(0.18, 0.31, 0.14, 1.0)
	shrub_mat.roughness = 0.94

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shrub_mesh
	mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		mm.set_instance_transform(idx, transforms[idx])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "DesertShrubs"
	mmi.multimesh = mm
	mmi.material_override = shrub_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 80.0
	add_child(mmi)


func _build_rock_multimesh(spawns: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41053
	var transforms: Array[Transform3D] = []
	for _i in range(140):
		var px := rng.randf_range(-86.0, 86.0)
		var pz := rng.randf_range(-71.0, 71.0)
		# Place rocks mostly along perimeter & gravel aprons, never in central combat lanes
		if absf(px) < 62.0 and absf(pz) < 55.0:
			continue
		var pos := Vector3(px, 0.14, pz)
		if not _is_clear_of_spawns(pos, spawns, 6.0):
			continue
		var sx := rng.randf_range(0.55, 1.35)
		var sy := rng.randf_range(0.35, 0.75)
		var sz := rng.randf_range(0.55, 1.25)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sz))
		transforms.append(Transform3D(b, pos))
		if transforms.size() >= 48:
			break

	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.7
	rock_mesh.height = 0.85
	rock_mesh.radial_segments = 5
	rock_mesh.rings = 2

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rock_mesh
	mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		mm.set_instance_transform(idx, transforms[idx])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "DesertRocks"
	mmi.multimesh = mm
	mmi.material_override = MAT_ROCK
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 90.0
	add_child(mmi)


func _build_distant_mountains() -> void:
	# Non-colliding outer desert mountain silhouettes for horizon depth
	var rng := RandomNumberGenerator.new()
	rng.seed = 41054
	var transforms: Array[Transform3D] = []
	var count := 36
	for i in range(count):
		var angle := (float(i) / float(count)) * TAU + rng.randf_range(-0.04, 0.04)
		var dist := rng.randf_range(148.0, 195.0)
		var pos := Vector3(cos(angle) * dist, -2.0, sin(angle) * dist)
		var w := rng.randf_range(24.0, 42.0)
		var h := rng.randf_range(16.0, 34.0)
		var d := rng.randf_range(18.0, 30.0)
		var b := Basis(Vector3.UP, angle + rng.randf_range(-0.4, 0.4)).scaled(Vector3(w, h, d))
		transforms.append(Transform3D(b, pos))

	var mtn_mesh := CylinderMesh.new()
	mtn_mesh.top_radius = 0.25
	mtn_mesh.bottom_radius = 1.0
	mtn_mesh.height = 1.0
	mtn_mesh.radial_segments = 6
	mtn_mesh.rings = 1

	var mtn_mat := StandardMaterial3D.new()
	mtn_mat.albedo_color = Color(0.58, 0.46, 0.34, 1.0)
	mtn_mat.roughness = 0.96

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mtn_mesh
	mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		mm.set_instance_transform(idx, transforms[idx])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "DistantMountains"
	mmi.multimesh = mm
	mmi.material_override = mtn_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 360.0
	add_child(mmi)
