class_name JungleRuinsEnvironment
extends Node3D
## Client-only Android-optimized tropical rainforest dressing for JUNGLE RUINS:
## MultiMeshInstance3D ferns, bushes, vines, saplings, distant canopy ring,
## preset-aware LOD/density (LOW/MEDIUM/HIGH), gentle river flow, and localized mist.

const TEX_LEAF := preload("res://assets/textures/jungle_ruins/tex_tropical_leaf_albedo.png")
const TEX_ROCK := preload("res://assets/textures/jungle_ruins/tex_moss_rock_albedo.png")
const TEX_ROCK_N := preload("res://assets/textures/jungle_ruins/tex_moss_rock_normal.png")
const TEX_SOIL := preload("res://assets/textures/jungle_ruins/tex_jungle_soil_albedo.png")
const TEX_SOIL_N := preload("res://assets/textures/jungle_ruins/tex_jungle_soil_normal.png")

const SCENE_FERN := preload("res://assets/models/jungle_ruins/foliage_fern.glb")
const SCENE_BUSH := preload("res://assets/models/jungle_ruins/foliage_bush.glb")
const SCENE_VINE := preload("res://assets/models/jungle_ruins/vine_hanging.glb")
const SCENE_SAPLING := preload("res://assets/models/jungle_ruins/tree_sapling.glb")
const SCENE_TREE_TALL_LOD := preload("res://assets/models/jungle_ruins/tree_rainforest_lod.glb")
const SCENE_TREE_BROAD_LOD := preload("res://assets/models/jungle_ruins/tree_broad_lod.glb")
const SCENE_TREE_PALM_LOD := preload("res://assets/models/jungle_ruins/tree_palm_lod.glb")

var _water_mat: StandardMaterial3D
var _mist_particles: GPUParticles3D
var _leaf_particles: CPUParticles3D
var _foliage_nodes: Array[MultiMeshInstance3D] = []
var _high_detail_trees: Array[Node3D] = []
var _lod_trees: Array[Node3D] = []
var _current_preset: String = ""


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		return

	_bind_water_material()
	var spawns := _collect_spawn_positions()
	_build_dirt_trails()
	_build_ferns_multimesh(spawns)
	_build_bushes_multimesh(spawns)
	_build_saplings_multimesh(spawns)
	_build_vines_multimesh()
	_build_outer_jungle_canopy()
	_build_river_mist()
	_build_leaf_particles()
	_index_tree_lods()

	if ConfigManager.config_changed.is_connected(_on_config_changed) == false:
		ConfigManager.config_changed.connect(_on_config_changed)
	apply_preset_lod(GraphicsSettings.get_configured_preset())


func _exit_tree() -> void:
	if ConfigManager.config_changed.is_connected(_on_config_changed):
		ConfigManager.config_changed.disconnect(_on_config_changed)


func _process(delta: float) -> void:
	if GameStateManager.is_dedicated_server or DisplayServer.get_name() == "headless":
		return
	if _water_mat != null:
		_water_mat.uv1_offset.y = fmod(_water_mat.uv1_offset.y + delta * 0.14, 10.0)


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "graphics":
		apply_preset_lod(GraphicsSettings.get_configured_preset())


func apply_preset_lod(preset_key: String) -> void:
	var key := preset_key.to_lower()
	if key == _current_preset:
		return
	_current_preset = key

	var vis_range := 85.0
	var density_ratio := 0.72
	var use_low_trees := false
	if key == "low":
		vis_range = 52.0
		density_ratio = 0.35
		use_low_trees = true
	elif key == "high":
		vis_range = 135.0
		density_ratio = 1.0
		use_low_trees = false

	for mm_inst: MultiMeshInstance3D in _foliage_nodes:
		if mm_inst == null or mm_inst.multimesh == null:
			continue
		var total := mm_inst.multimesh.instance_count
		mm_inst.multimesh.visible_instance_count = maxi(1, int(round(float(total) * density_ratio)))
		mm_inst.visibility_range_end = vis_range

	for t: Node3D in _high_detail_trees:
		if t != null:
			t.visible = not use_low_trees
	for t_lod: Node3D in _lod_trees:
		if t_lod != null:
			t_lod.visible = use_low_trees

	if _mist_particles != null:
		_mist_particles.visible = (key != "low")
		_mist_particles.amount_ratio = 0.65 if key == "medium" else 1.0
	if _leaf_particles != null:
		_leaf_particles.visible = (key != "low")
		_leaf_particles.emitting = (key != "low")


func _bind_water_material() -> void:
	var parent_map := get_parent()
	if parent_map == null:
		return
	var river := parent_map.get_node_or_null("RiverWater") as MeshInstance3D
	if river != null and river.material_override is StandardMaterial3D:
		_water_mat = river.material_override as StandardMaterial3D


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


func _is_clear_for_foliage(pos: Vector3, spawns: Array[Vector3]) -> bool:
	# Keep central temple courtyard, research facility interior, and river channel clear
	if absf(pos.x) < 25.0 and absf(pos.z) < 20.0:
		return false
	if pos.x > 36.0 and pos.x < 78.0 and absf(pos.z) < 28.0:
		return false
	if pos.x > -39.0 and pos.x < -25.0:
		return false
	for sp: Vector3 in spawns:
		if Vector2(pos.x, pos.z).distance_to(Vector2(sp.x, sp.z)) < 5.5:
			return false
	return true


func _extract_first_mesh(packed: PackedScene) -> Mesh:
	var list := _extract_all_meshes(packed)
	return list[0] if not list.is_empty() else null


func _extract_all_meshes(packed: PackedScene) -> Array[Mesh]:
	var out: Array[Mesh] = []
	if packed == null:
		return out
	var inst := packed.instantiate()
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			out.append((cur as MeshInstance3D).mesh)
		for c in cur.get_children():
			stack.append(c)
	inst.queue_free()
	return out


func _build_dirt_trails() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX_SOIL
	mat.normal_enabled = true
	mat.normal_texture = TEX_SOIL_N
	mat.roughness = 0.85
	mat.uv1_scale = Vector3(6.0, 2.0, 1.0)

	var strips := [
		{"pos": Vector3(-52.0, 0.02, 0.0), "size": Vector2(44.0, 5.2), "rot": 0.0},
		{"pos": Vector3(26.0, 0.02, 0.0), "size": Vector2(26.0, 5.0), "rot": 0.0},
		{"pos": Vector3(-54.0, 0.02, -32.0), "size": Vector2(5.0, 48.0), "rot": 0.15},
		{"pos": Vector3(-54.0, 0.02, 32.0), "size": Vector2(5.0, 48.0), "rot": -0.15},
		{"pos": Vector3(54.0, 0.02, -40.0), "size": Vector2(5.0, 36.0), "rot": 0.1},
		{"pos": Vector3(54.0, 0.02, 40.0), "size": Vector2(5.0, 36.0), "rot": -0.1},
	]
	for i: int in range(strips.size()):
		var s: Dictionary = strips[i]
		var mi := MeshInstance3D.new()
		mi.name = "DirtTrail_%d" % i
		var pm := PlaneMesh.new()
		pm.size = s["size"]
		mi.mesh = pm
		mi.material_override = mat
		mi.position = s["pos"]
		mi.rotation.y = float(s["rot"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _spawn_multimesh(mm_name: String, mesh: Mesh, transforms: Array[Transform3D], vis_end: float, tint: Color = Color(1, 1, 1, 1)) -> void:
	if mesh == null or transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = transforms.size()
	mm.mesh = mesh
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = mm_name
	mmi.multimesh = mm
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tint != Color(1, 1, 1, 1):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = TEX_LEAF
		mat.albedo_color = tint
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.45
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.78
		mmi.material_override = mat
	add_child(mmi)
	_foliage_nodes.append(mmi)


func _build_ferns_multimesh(spawns: Array[Vector3]) -> void:
	var mesh := _extract_first_mesh(SCENE_FERN)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52101
	var xforms: Array[Transform3D] = []
	for _i: int in range(180):
		var p := Vector3(rng.randf_range(-85.0, 85.0), 0.0, rng.randf_range(-70.0, 70.0))
		if not _is_clear_for_foliage(p, spawns):
			continue
		var s := rng.randf_range(0.75, 1.45)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
		xforms.append(Transform3D(basis, p))
	_spawn_multimesh("FernsMultiMesh", mesh, xforms, 85.0)


func _build_bushes_multimesh(spawns: Array[Vector3]) -> void:
	var mesh := _extract_first_mesh(SCENE_BUSH)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52102
	var xforms: Array[Transform3D] = []
	for _i: int in range(110):
		var p := Vector3(rng.randf_range(-84.0, 84.0), 0.0, rng.randf_range(-69.0, 69.0))
		if not _is_clear_for_foliage(p, spawns):
			continue
		var s := rng.randf_range(0.8, 1.35)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
		xforms.append(Transform3D(basis, p))
	_spawn_multimesh("BushesMultiMesh", mesh, xforms, 90.0)


func _build_saplings_multimesh(spawns: Array[Vector3]) -> void:
	var mesh := _extract_first_mesh(SCENE_SAPLING)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52103
	var xforms: Array[Transform3D] = []
	for _i: int in range(55):
		var p := Vector3(rng.randf_range(-84.0, 84.0), 0.0, rng.randf_range(-68.0, 68.0))
		if not _is_clear_for_foliage(p, spawns):
			continue
		var s := rng.randf_range(0.75, 1.25)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
		xforms.append(Transform3D(basis, p))
	_spawn_multimesh("SaplingsMultiMesh", mesh, xforms, 100.0)


func _build_vines_multimesh() -> void:
	var mesh := _extract_first_mesh(SCENE_VINE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52104
	var xforms: Array[Transform3D] = []
	var parent_map := get_parent()
	if parent_map == null:
		return
	var trees_node := parent_map.get_node_or_null("Trees")
	if trees_node != null:
		for t in trees_node.get_children():
			if t is Node3D and not t.name.contains("Palm") and not t.name.contains("Fallen") and not t.name.contains("LOD"):
				if rng.randf() < 0.65:
					var pos := (t as Node3D).position + Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(5.5, 7.8), rng.randf_range(-1.4, 1.4))
					var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
					xforms.append(Transform3D(basis, pos))
	_spawn_multimesh("VinesMultiMesh", mesh, xforms, 75.0)


func _build_outer_jungle_canopy() -> void:
	# Dense perimeter jungle backdrop outside the 180x150 playable arena
	var tall_meshes := _extract_all_meshes(SCENE_TREE_TALL_LOD)
	var broad_meshes := _extract_all_meshes(SCENE_TREE_BROAD_LOD)
	var palm_meshes := _extract_all_meshes(SCENE_TREE_PALM_LOD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52105
	var tall_xf: Array[Transform3D] = []
	var broad_xf: Array[Transform3D] = []
	var palm_xf: Array[Transform3D] = []
	for i: int in range(96):
		var ang := TAU * float(i) / 96.0 + rng.randf_range(-0.03, 0.03)
		var rx := 98.0 + rng.randf_range(4.0, 26.0)
		var rz := 83.0 + rng.randf_range(4.0, 24.0)
		var pos := Vector3(cos(ang) * rx, -0.3, sin(ang) * rz)
		var s := rng.randf_range(0.95, 1.45)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s)), pos)
		var pick := i % 3
		if pick == 0:
			tall_xf.append(xf)
		elif pick == 1:
			broad_xf.append(xf)
		else:
			palm_xf.append(xf)
	for idx: int in range(tall_meshes.size()):
		_spawn_multimesh("OuterCanopyTall_%d" % idx, tall_meshes[idx], tall_xf, 220.0)
	for idx: int in range(broad_meshes.size()):
		_spawn_multimesh("OuterCanopyBroad_%d" % idx, broad_meshes[idx], broad_xf, 220.0)
	for idx: int in range(palm_meshes.size()):
		_spawn_multimesh("OuterCanopyPalm_%d" % idx, palm_meshes[idx], palm_xf, 220.0)


func _build_river_mist() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(6.0, 0.6, 58.0)
	pm.direction = Vector3(0.2, 0.35, 0.0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.65
	pm.gravity = Vector3.ZERO
	pm.scale_min = 2.2
	pm.scale_max = 4.5
	pm.color = Color(0.84, 0.94, 0.88, 0.14)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.86, 0.94, 0.90, 0.12)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED

	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	quad.material = mat

	_mist_particles = GPUParticles3D.new()
	_mist_particles.name = "RiverMist"
	_mist_particles.position = Vector3(-32.0, 1.1, 0.0)
	_mist_particles.amount = 24
	_mist_particles.lifetime = 5.5
	_mist_particles.process_material = pm
	_mist_particles.draw_pass_1 = quad
	_mist_particles.visibility_range_end = 90.0
	add_child(_mist_particles)


func _build_leaf_particles() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var leaves := CPUParticles3D.new()
	leaves.name = "JungleFallingLeaves"
	leaves.amount = 18
	leaves.lifetime = 4.2
	leaves.preprocess = 1.5
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(26.0, 4.0, 26.0)
	leaves.direction = Vector3(0.35, -1.0, 0.2).normalized()
	leaves.spread = 22.0
	leaves.initial_velocity_min = 0.8
	leaves.initial_velocity_max = 1.8
	leaves.gravity = Vector3(0.0, -0.35, 0.0)
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leaf_mesh := QuadMesh.new()
	leaf_mesh.size = Vector2(0.18, 0.10)
	leaves.mesh = leaf_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.28, 0.56, 0.22, 0.85)
	leaves.material_override = mat
	leaves.position = Vector3(0.0, 9.0, 0.0)
	add_child(leaves)
	_leaf_particles = leaves


func _index_tree_lods() -> void:
	var parent_map := get_parent()
	if parent_map == null:
		return
	var trees_node := parent_map.get_node_or_null("Trees")
	if trees_node == null:
		return
	for c in trees_node.get_children():
		if c is Node3D:
			var n := c as Node3D
			if n.name.ends_with("_LOD"):
				_lod_trees.append(n)
			elif n.has_meta("has_lod") or trees_node.get_node_or_null(n.name + "_LOD") != null:
				_high_detail_trees.append(n)
