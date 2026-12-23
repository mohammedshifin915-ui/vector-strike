class_name SnowBaseEnvironment
extends Node3D
## Client-only Android-optimized winter dressing for SNOW BASE:
## packed/plowed snow paths, MultiMesh snowy pines/rocks/snowbanks/mountains, and falling snow.

const MAT_PACKED_SNOW := preload("res://resources/materials/snow_base/mat_packed_snow.tres")
const MAT_CONCRETE := preload("res://resources/materials/snow_base/mat_arctic_concrete.tres")
const MAT_ROCK := preload("res://resources/materials/snow_base/mat_arctic_rock.tres")
const MAT_PINE := preload("res://resources/materials/snow_base/mat_pine_foliage.tres")
const MAT_SNOW := preload("res://resources/materials/snow_base/mat_snow_ground.tres")
const TEX_SNOW_FLAKE := preload("res://assets/textures/snow_base/tex_snow_flake.png")


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		return
	_build_snow_paths()
	var spawns := _collect_spawn_positions()
	_build_snowbanks_multimesh(spawns)
	_build_pine_trees_multimesh(spawns)
	_build_rocks_multimesh(spawns)
	_build_distant_mountains()
	_build_snow_particles()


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


func _is_clear_of_spawns(pos: Vector3, spawns: Array[Vector3], min_dist: float = 6.0) -> bool:
	for sp: Vector3 in spawns:
		if Vector2(pos.x, pos.z).distance_to(Vector2(sp.x, sp.z)) < min_dist:
			return false
	return true


func _add_ground_strip(strip_name: String, pos: Vector3, size: Vector2, mat: Material, rot_y: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.name = strip_name
	var plane := PlaneMesh.new()
	plane.size = size
	mi.mesh = plane
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 150.0
	add_child(mi)


func _build_snow_paths() -> void:
	# Plowed main vehicle road (North-South & East-West)
	_add_ground_strip("PlowedRoadEW", Vector3(0.0, 0.014, -2.0), Vector2(152.0, 12.0), MAT_PACKED_SNOW)
	_add_ground_strip("PlowedRoadNS", Vector3(18.0, 0.016, 0.0), Vector2(12.0, 126.0), MAT_PACKED_SNOW)
	_add_ground_strip("PlowedRoadWest", Vector3(-48.0, 0.015, 0.0), Vector2(10.0, 110.0), MAT_PACKED_SNOW)
	# Concrete aprons at Hangar, Main Complex, Comms, and Research Facility
	_add_ground_strip("ConcreteMainComplex", Vector3(-8.0, 0.020, 0.0), Vector2(44.0, 38.0), MAT_CONCRETE)
	_add_ground_strip("ConcreteHangarApron", Vector3(50.0, 0.020, -38.0), Vector2(42.0, 36.0), MAT_CONCRETE)
	_add_ground_strip("ConcreteResearchPad", Vector3(50.0, 0.020, 38.0), Vector2(40.0, 34.0), MAT_CONCRETE)
	_add_ground_strip("ConcreteCommsPad", Vector3(-50.0, 0.020, -40.0), Vector2(34.0, 30.0), MAT_CONCRETE)
	_add_ground_strip("ConcreteSupplyPad", Vector3(-52.0, 0.020, 38.0), Vector2(38.0, 34.0), MAT_CONCRETE)


func _build_snowbanks_multimesh(spawns: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55001
	var transforms: Array[Transform3D] = []
	for _i in range(180):
		var px := rng.randf_range(-85.0, 85.0)
		var pz := rng.randf_range(-70.0, 70.0)
		if absf(px - 18.0) < 9.0 or absf(pz + 2.0) < 9.0:
			continue
		if absf(px) < 28.0 and absf(pz) < 22.0:
			continue
		var pos := Vector3(px, -0.18, pz)
		if not _is_clear_of_spawns(pos, spawns, 6.0):
			continue
		var sx := rng.randf_range(2.2, 4.8)
		var sy := rng.randf_range(0.35, 0.65)
		var sz := rng.randf_range(1.6, 3.4)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sz))
		transforms.append(Transform3D(b, pos))
		if transforms.size() >= 64:
			break

	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 3

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Snowbanks"
	mmi.multimesh = mm
	mmi.material_override = MAT_SNOW
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 110.0
	add_child(mmi)


func _create_pine_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angles := [0.0, PI * 0.33, PI * 0.66]
	for a: float in angles:
		var dx := cos(a) * 1.45
		var dz := sin(a) * 1.45
		var n := Vector3(-sin(a), 0.35, cos(a)).normalized()
		var v0 := Vector3(-dx, 0.4, -dz)
		var v1 := Vector3(dx, 0.4, dz)
		var v2 := Vector3(dx * 0.15, 5.2, dz * 0.15)
		var v3 := Vector3(-dx * 0.15, 5.2, -dz * 0.15)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(v0)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(v1)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(v2)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(v0)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(v2)
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(v3)
	return st.commit()


func _build_pine_trees_multimesh(spawns: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55002
	var transforms: Array[Transform3D] = []
	for _i in range(260):
		var px := rng.randf_range(-86.0, 86.0)
		var pz := rng.randf_range(-71.0, 71.0)
		# Keep perimeter & outer ridges forested, keep building pads & main roads clear
		if absf(px) < 74.0 and absf(pz) < 58.0:
			continue
		var pos := Vector3(px, 0.0, pz)
		if not _is_clear_of_spawns(pos, spawns, 6.5):
			continue
		var s := rng.randf_range(0.85, 1.45)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
		transforms.append(Transform3D(b, pos))
		if transforms.size() >= 68:
			break

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _create_pine_tree_mesh()
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SnowyPineTrees"
	mmi.multimesh = mm
	mmi.material_override = MAT_PINE
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 140.0
	add_child(mmi)


func _build_rocks_multimesh(spawns: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55003
	var transforms: Array[Transform3D] = []
	for _i in range(160):
		var px := rng.randf_range(-86.0, 86.0)
		var pz := rng.randf_range(-71.0, 71.0)
		if absf(px) < 72.0 and absf(pz) < 56.0:
			continue
		var pos := Vector3(px, 0.3, pz)
		if not _is_clear_of_spawns(pos, spawns, 6.0):
			continue
		var sx := rng.randf_range(1.2, 2.6)
		var sy := rng.randf_range(0.8, 1.8)
		var sz := rng.randf_range(1.1, 2.4)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sz))
		transforms.append(Transform3D(b, pos))
		if transforms.size() >= 42:
			break

	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.85
	rock_mesh.height = 1.1
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 2

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rock_mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ArcticPerimeterRocks"
	mmi.multimesh = mm
	mmi.material_override = MAT_ROCK
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 130.0
	add_child(mmi)


func _build_distant_mountains() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55004
	var transforms: Array[Transform3D] = []
	var count := 40
	for i in range(count):
		var angle := (float(i) / float(count)) * TAU + rng.randf_range(-0.04, 0.04)
		var dist := rng.randf_range(145.0, 200.0)
		var pos := Vector3(cos(angle) * dist, -3.0, sin(angle) * dist)
		var w := rng.randf_range(28.0, 48.0)
		var h := rng.randf_range(24.0, 48.0)
		var d := rng.randf_range(22.0, 34.0)
		var b := Basis(Vector3.UP, angle + rng.randf_range(-0.3, 0.3)).scaled(Vector3(w, h, d))
		transforms.append(Transform3D(b, pos))

	var mtn_mesh := CylinderMesh.new()
	mtn_mesh.top_radius = 0.15
	mtn_mesh.bottom_radius = 1.0
	mtn_mesh.height = 1.0
	mtn_mesh.radial_segments = 6
	mtn_mesh.rings = 1

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mtn_mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ArcticMountains"
	mmi.multimesh = mm
	mmi.material_override = MAT_ROCK
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 380.0
	add_child(mmi)


func _build_snow_particles() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "SnowfallParticles"
	particles.amount = 320
	particles.lifetime = 4.5
	particles.preprocess = 2.0
	particles.visibility_aabb = AABB(Vector3(-45, -10, -45), Vector3(90, 30, 90))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_range_end = 60.0
	particles.position = Vector3(0.0, 14.0, 0.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(42.0, 2.0, 42.0)
	pmat.direction = Vector3(0.22, -1.0, 0.12)
	pmat.spread = 14.0
	pmat.initial_velocity_min = 2.8
	pmat.initial_velocity_max = 4.6
	pmat.gravity = Vector3(0.4, -0.8, 0.2)
	pmat.scale_min = 0.6
	pmat.scale_max = 1.4
	particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.albedo_texture = TEX_SNOW_FLAKE
	quad.material = qmat
	particles.draw_pass_1 = quad

	add_child(particles)
