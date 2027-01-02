class_name SkyfallAirportEnvironment
extends Node3D
## Client-only Android-optimized environment dressing for SKYFALL AIRPORT (arena_06):
## Overgrown grass patches, runway edge lights glow, preset-aware foliage/particle scaling.

var _foliage_nodes: Array[MultiMeshInstance3D] = []
var _dust_particles: CPUParticles3D
var _current_preset: String = ""


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		return

	_build_overgrown_grass_patches()
	_build_ambient_dust_particles()

	if ConfigManager.config_changed.is_connected(_on_config_changed) == false:
		ConfigManager.config_changed.connect(_on_config_changed)
	apply_preset_lod(GraphicsSettings.get_configured_preset())


func _exit_tree() -> void:
	if ConfigManager.config_changed.is_connected(_on_config_changed):
		ConfigManager.config_changed.disconnect(_on_config_changed)


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "graphics":
		apply_preset_lod(GraphicsSettings.get_configured_preset())


func apply_preset_lod(preset_key: String) -> void:
	var key := preset_key.to_lower()
	if key == _current_preset:
		return
	_current_preset = key

	var density_ratio := 0.70
	var vis_range := 90.0
	if key == "low":
		density_ratio = 0.35
		vis_range = 55.0
	elif key == "high":
		density_ratio = 1.0
		vis_range = 140.0

	for mm_inst: MultiMeshInstance3D in _foliage_nodes:
		if mm_inst == null or mm_inst.multimesh == null:
			continue
		var total := mm_inst.multimesh.instance_count
		mm_inst.multimesh.visible_instance_count = maxi(1, int(round(float(total) * density_ratio)))
		mm_inst.visibility_range_end = vis_range

	if _dust_particles != null:
		_dust_particles.emitting = key != "low"
		_dust_particles.amount = 36 if key == "high" else 18


func _build_overgrown_grass_patches() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.45, 0.35, 0.12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.39, 0.18, 1.0)
	mat.roughness = 0.88
	mesh.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh

	var rng := RandomNumberGenerator.new()
	rng.seed = 53206
	var transforms: Array[Transform3D] = []

	# Scatter grass clumps along cracked runway seams, garden zone (-40..40, 18..48), and perimeter
	for i in range(220):
		var px := rng.randf_range(-58.0, 58.0)
		var pz := rng.randf_range(-58.0, 58.0)
		# Keep main runway center mostly clear except occasional crack weeds
		if absf(pz) < 10.0 and absf(px) < 48.0 and rng.randf() < 0.75:
			continue
		var yaw := rng.randf_range(0.0, TAU)
		var s := rng.randf_range(0.7, 1.45)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s))
		transforms.append(Transform3D(basis, Vector3(px, 0.15 * s, pz)))

	mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		mm.set_instance_transform(idx, transforms[idx])

	var inst := MultiMeshInstance3D.new()
	inst.name = "OvergrownGrassPatches"
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	_foliage_nodes.append(inst)


func _build_ambient_dust_particles() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var p := CPUParticles3D.new()
	p.name = "AirportWindDust"
	p.position = Vector3(0.0, 2.5, 0.0)
	p.amount = 24
	p.lifetime = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(45.0, 2.0, 45.0)
	p.direction = Vector3(1.0, 0.08, 0.25)
	p.spread = 22.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0.0, -0.04, 0.0)
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.16

	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.80, 0.72, 0.30)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = mat
	p.mesh = quad

	add_child(p)
	_dust_particles = p
