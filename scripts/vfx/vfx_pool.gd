class_name VfxPool
extends Node3D
## Pooled, mobile-safe 3D visual effects for bullet impacts, dust, eliminations,
## explosions, and objectives. Zero per-shot node allocations during combat.

const IMPACT_POOL_SIZE := 14
const DUST_POOL_SIZE := 10
const BURST_POOL_SIZE := 6

var _impact_pool: Array[CPUParticles3D] = []
var _impact_cursor: int = 0

var _dust_pool: Array[CPUParticles3D] = []
var _dust_cursor: int = 0

var _burst_pool: Array[CPUParticles3D] = []
var _burst_cursor: int = 0

var _ring_pool: Array[MeshInstance3D] = []
var _ring_cursor: int = 0

var _flash_pool: Array[MeshInstance3D] = []
var _flash_cursor: int = 0

var _particle_ratio: float = 0.7
var _map_id: String = "arena_01"


func _ready() -> void:
	if GameStateManager.is_dedicated_server or DisplayServer.get_name() == "headless":
		return
	var preset := GraphicsSettings.get_configured_preset()
	var cfg: Dictionary = GraphicsSettings.PRESETS.get(preset, {})
	_particle_ratio = float(cfg.get("particle_ratio", 0.7))
	var p := get_parent()
	if p != null and "map_id" in p:
		_map_id = str(p.get("map_id"))
	_build_pools()


func _build_pools() -> void:
	var chip_mesh := BoxMesh.new()
	chip_mesh.size = Vector3(0.055, 0.055, 0.055)
	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.11
	puff_mesh.height = 0.22
	puff_mesh.radial_segments = 6
	puff_mesh.rings = 3

	for _i in range(IMPACT_POOL_SIZE):
		var p := _make_cpu_particles(chip_mesh, maxi(3, roundi(8.0 * _particle_ratio)), 0.24, 3.8, 7.2)
		p.gravity = Vector3(0.0, -9.5, 0.0)
		add_child(p)
		_impact_pool.append(p)

	for _i in range(DUST_POOL_SIZE):
		var d := _make_cpu_particles(puff_mesh, maxi(2, roundi(5.0 * _particle_ratio)), 0.38, 0.8, 1.9)
		d.gravity = Vector3(0.0, 0.6, 0.0)
		d.damping_min = 2.0
		d.damping_max = 3.0
		add_child(d)
		_dust_pool.append(d)

	for _i in range(BURST_POOL_SIZE):
		var b := _make_cpu_particles(chip_mesh, maxi(4, roundi(12.0 * _particle_ratio)), 0.42, 2.2, 5.4)
		b.gravity = Vector3(0.0, 1.8, 0.0)
		add_child(b)
		_burst_pool.append(b)

	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.08
	flash_mesh.height = 0.16
	flash_mesh.radial_segments = 6
	flash_mesh.rings = 3
	for _i in range(IMPACT_POOL_SIZE):
		var fl := MeshInstance3D.new()
		fl.mesh = flash_mesh
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.albedo_color = Color(1.0, 0.85, 0.4, 0.9)
		fl.material_override = fmat
		fl.visible = false
		add_child(fl)
		_flash_pool.append(fl)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.28
	ring_mesh.outer_radius = 0.38
	ring_mesh.rings = 10
	ring_mesh.ring_segments = 6
	for _i in range(BURST_POOL_SIZE):
		var r := MeshInstance3D.new()
		r.mesh = ring_mesh
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.25, 0.88, 1.0, 0.85)
		r.material_override = mat
		r.visible = false
		add_child(r)
		_ring_pool.append(r)


func _make_cpu_particles(mesh_res: Mesh, amount: int, lifetime: float, vel_min: float, vel_max: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh_res
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.direction = Vector3.UP
	p.spread = 52.0
	p.initial_velocity_min = vel_min
	p.initial_velocity_max = vel_max
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.15
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	p.material_override = mat
	return p


static func classify_surface(collider: Variant) -> String:
	if not (collider is Node):
		return "ground"
	var n := (collider as Node).name.to_lower()
	if n.contains("metal") or n.contains("container") or n.contains("tank") or n.contains("apc") or n.contains("pipe") or n.contains("tower") or n.contains("heli") or n.contains("barrel"):
		return "metal"
	if n.contains("wood") or n.contains("crate") or n.contains("plank") or n.contains("pallet") or n.contains("box"):
		return "wood"
	if n.contains("concrete") or n.contains("wall") or n.contains("pillar") or n.contains("bunker") or n.contains("building") or n.contains("dock") or n.contains("warehouse") or n.contains("hangar"):
		return "concrete"
	return "ground"


static func get_or_create(scene_root: Node) -> Node3D:
	if scene_root == null:
		return null
	var existing := scene_root.get_node_or_null("VfxPool") as Node3D
	if existing != null:
		return existing
	var pool := new()
	pool.name = "VfxPool"
	scene_root.add_child(pool)
	return pool


func spawn_bullet_impact(pos: Vector3, normal: Vector3 = Vector3.UP, surface_type: String = "concrete") -> void:
	if _impact_pool.is_empty():
		return
	var p := _impact_pool[_impact_cursor]
	_impact_cursor = (_impact_cursor + 1) % _impact_pool.size()
	p.global_position = pos + normal * 0.03
	p.direction = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	var ground_col := _get_ground_tint()
	match surface_type:
		"metal":
			p.color = Color(1.0, 0.78, 0.25)
			p.initial_velocity_min = 4.2
			p.initial_velocity_max = 8.0
		"wood":
			p.color = Color(0.72, 0.52, 0.30)
			p.initial_velocity_min = 2.4
			p.initial_velocity_max = 5.0
		"ground":
			p.color = ground_col
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 4.5
		_:
			p.color = Color(0.78, 0.80, 0.82)
			p.initial_velocity_min = 2.8
			p.initial_velocity_max = 5.8
	p.restart()
	p.emitting = true
	_spawn_impact_flash(pos + normal * 0.03, p.color if surface_type != "metal" else Color(1.0, 0.92, 0.55))


func _get_ground_tint() -> Color:
	match _map_id:
		"arena_02":
			return Color(0.90, 0.95, 1.0)
		"arena_05":
			return Color(0.46, 0.56, 0.34)
		"arena_03":
			return Color(0.68, 0.70, 0.72)
		_:
			return Color(0.80, 0.70, 0.52)


func _spawn_impact_flash(pos: Vector3, col: Color) -> void:
	if _flash_pool.is_empty():
		return
	var fl := _flash_pool[_flash_cursor]
	_flash_cursor = (_flash_cursor + 1) % _flash_pool.size()
	fl.global_position = pos
	fl.scale = Vector3.ONE
	fl.visible = true
	var mat := fl.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_color = Color(col.r, col.g, col.b, 0.92)
		var tw := fl.create_tween()
		tw.set_parallel(true)
		tw.tween_property(fl, "scale", Vector3.ONE * 0.15, 0.11)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.11)
		tw.chain().tween_callback(func(): fl.visible = false)


func spawn_footstep_dust(pos: Vector3, is_sprint: bool = false, is_landing: bool = false) -> void:
	if _dust_pool.is_empty():
		return
	var d := _dust_pool[_dust_cursor]
	_dust_cursor = (_dust_cursor + 1) % _dust_pool.size()
	d.global_position = pos + Vector3(0.0, 0.08, 0.0)
	d.direction = Vector3.UP
	var gt := _get_ground_tint()
	d.color = Color(gt.r, gt.g, gt.b, 0.58)
	if is_landing:
		d.scale_amount_min = 0.85
		d.scale_amount_max = 1.45
		d.initial_velocity_min = 1.6
		d.initial_velocity_max = 3.2
	elif is_sprint:
		d.scale_amount_min = 0.55
		d.scale_amount_max = 0.95
		d.initial_velocity_min = 0.9
		d.initial_velocity_max = 1.8
	else:
		d.scale_amount_min = 0.38
		d.scale_amount_max = 0.65
		d.initial_velocity_min = 0.5
		d.initial_velocity_max = 1.1
	d.restart()
	d.emitting = true


func spawn_elimination_fx(pos: Vector3) -> void:
	_spawn_burst(pos + Vector3(0.0, 0.9, 0.0), Color(0.28, 0.88, 1.0))
	_spawn_ring(pos + Vector3(0.0, 0.25, 0.0), Color(0.28, 0.88, 1.0, 0.85), 2.6, 0.35)


func spawn_explosion_fx(pos: Vector3, radius: float = 2.5) -> void:
	_spawn_burst(pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.58, 0.16))
	_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.65, 0.22, 0.9), maxf(2.0, radius * 1.4), 0.32)
	spawn_footstep_dust(pos, false, true)


func spawn_objective_fx(pos: Vector3, team_color: Color = Color(0.2, 0.85, 0.45)) -> void:
	_spawn_burst(pos + Vector3(0.0, 0.5, 0.0), team_color)
	_spawn_ring(pos + Vector3(0.0, 0.2, 0.0), Color(team_color.r, team_color.g, team_color.b, 0.9), 3.4, 0.45)


func _spawn_burst(pos: Vector3, col: Color) -> void:
	if _burst_pool.is_empty():
		return
	var b := _burst_pool[_burst_cursor]
	_burst_cursor = (_burst_cursor + 1) % _burst_pool.size()
	b.global_position = pos
	b.color = col
	b.restart()
	b.emitting = true


func _spawn_ring(pos: Vector3, col: Color, target_scale: float, duration: float) -> void:
	if _ring_pool.is_empty():
		return
	var r := _ring_pool[_ring_cursor]
	_ring_cursor = (_ring_cursor + 1) % _ring_pool.size()
	r.global_position = pos
	r.scale = Vector3.ONE * 0.4
	r.visible = true
	var mat := r.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_color = col
		var tw := r.create_tween()
		tw.set_parallel(true)
		tw.tween_property(r, "scale", Vector3(target_scale, 0.6, target_scale), duration)
		tw.tween_property(mat, "albedo_color:a", 0.0, duration)
		tw.chain().tween_callback(func(): r.visible = false)
