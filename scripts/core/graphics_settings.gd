extends Node
## Applies scalable Android-friendly rendering, smart per-map environment scaling,
## and non-disruptive FPS/thermal advisory monitoring.
## Player-selected presets (LOW / MEDIUM / HIGH) NEVER switch automatically during gameplay.

signal thermal_warning_changed(active: bool, message: String)

const PRESETS := {
	"low": {
		"target_fps": 30,
		"render_scale": 0.72,
		"msaa": Viewport.MSAA_DISABLED,
		"shadow_atlas": 512,
		"mesh_lod_threshold": 2.0,
		"fog_enabled": false,
		"glow_enabled": false,
		"particle_ratio": 0.35,
	},
	"medium": {
		"target_fps": 45,
		"render_scale": 0.85,
		"msaa": Viewport.MSAA_DISABLED,
		"shadow_atlas": 1024,
		"mesh_lod_threshold": 1.0,
		"fog_enabled": true,
		"glow_enabled": false,
		"particle_ratio": 0.70,
	},
	"high": {
		"target_fps": 60,
		"render_scale": 1.0,
		"msaa": Viewport.MSAA_2X,
		"shadow_atlas": 2048,
		"mesh_lod_threshold": 0.5,
		"fog_enabled": true,
		"glow_enabled": true,
		"particle_ratio": 1.0,
	},
}

const MAP_ENV_PROFILES := {
	"arena_01": {
		"sun_color": Color(1.0, 0.93, 0.80),
		"sun_energy": 1.22,
		"ambient_color": Color(0.72, 0.80, 0.92),
		"ambient_energy": 0.46,
		"sky_contrib": 0.60,
		"fog_color": Color(0.84, 0.78, 0.68),
		"fog_density": 0.0022,
		"exposure": 0.94,
		"tonemap_white": 1.32,
	},
	"arena_02": {
		"sun_color": Color(0.94, 0.97, 1.0),
		"sun_energy": 1.12,
		"ambient_color": Color(0.72, 0.82, 0.95),
		"ambient_energy": 0.48,
		"sky_contrib": 0.64,
		"fog_color": Color(0.78, 0.85, 0.94),
		"fog_density": 0.0025,
		"exposure": 0.91,
		"tonemap_white": 1.35,
	},
	"arena_03": {
		"sun_color": Color(1.0, 0.97, 0.92),
		"sun_energy": 1.18,
		"ambient_color": Color(0.74, 0.80, 0.90),
		"ambient_energy": 0.50,
		"sky_contrib": 0.58,
		"fog_color": Color(0.73, 0.78, 0.85),
		"fog_density": 0.0022,
		"exposure": 0.95,
		"tonemap_white": 1.32,
	},
	"arena_04": {
		"sun_color": Color(1.0, 0.95, 0.86),
		"sun_energy": 1.18,
		"ambient_color": Color(0.70, 0.77, 0.85),
		"ambient_energy": 0.50,
		"sky_contrib": 0.58,
		"fog_color": Color(0.70, 0.75, 0.80),
		"fog_density": 0.0020,
		"exposure": 0.94,
		"tonemap_white": 1.32,
	},
	"arena_05": {
		"sun_color": Color(1.0, 0.96, 0.85),
		"sun_energy": 1.20,
		"ambient_color": Color(0.56, 0.68, 0.56),
		"ambient_energy": 0.56,
		"sky_contrib": 0.54,
		"fog_color": Color(0.64, 0.78, 0.72),
		"fog_density": 0.0018,
		"exposure": 0.95,
		"tonemap_white": 1.30,
	},
	"arena_06": {
		"sun_color": Color(1.0, 0.96, 0.88),
		"sun_energy": 1.18,
		"ambient_color": Color(0.70, 0.78, 0.86),
		"ambient_energy": 0.52,
		"sky_contrib": 0.58,
		"fog_color": Color(0.74, 0.79, 0.84),
		"fog_density": 0.0020,
		"exposure": 0.95,
		"tonemap_white": 1.32,
	},
}

## Advisory monitoring state (never alters active graphics preset or render scale)
var thermal_warning_active: bool = false
var current_avg_fps: float = 60.0
var warning_trigger_sec: float = 6.0
var warning_clear_sec: float = 10.0

var _frame_samples: Array[float] = []
var _unhealthy_accum: float = 0.0
var _healthy_accum: float = 0.0


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		if DisplayServer.get_name() != "headless":
			Engine.max_fps = 60
		return

	ConfigManager.config_changed.connect(_on_config_changed)
	ConfigManager.config_loaded.connect(apply_from_config)
	SceneManager.scene_changed.connect(_on_scene_changed)
	apply_from_config()


func _process(delta: float) -> void:
	if GameStateManager.is_dedicated_server or DisplayServer.get_name() == "headless":
		return
	if delta <= 0.0001 or delta > 0.5:
		return
	record_frame_sample(delta)


## Monitors FPS/frame-time in the background for advisory warnings only.
## Never switches presets, render scale, or shadow quality during gameplay.
func record_frame_sample(delta: float) -> void:
	_frame_samples.append(delta)
	if _frame_samples.size() > 30:
		_frame_samples.pop_front()
	if _frame_samples.size() < 10:
		return

	var total := 0.0
	for s: float in _frame_samples:
		total += s
	current_avg_fps = float(_frame_samples.size()) / maxf(0.001, total)

	var preset_key := get_configured_preset()
	var target_fps := float(PRESETS[preset_key]["target_fps"])

	if preset_key != "low" and current_avg_fps < target_fps * 0.72:
		_unhealthy_accum += delta
		_healthy_accum = 0.0
		if _unhealthy_accum >= warning_trigger_sec and not thermal_warning_active:
			thermal_warning_active = true
			thermal_warning_changed.emit(true, "High load detected — consider lowering Graphics Preset in Settings")
	elif current_avg_fps >= target_fps * 0.90:
		_healthy_accum += delta
		_unhealthy_accum = 0.0
		if _healthy_accum >= warning_clear_sec and thermal_warning_active:
			thermal_warning_active = false
			thermal_warning_changed.emit(false, "")
	else:
		_unhealthy_accum = maxf(0.0, _unhealthy_accum - delta * 0.5)


func reset_thermal_state() -> void:
	thermal_warning_active = false
	_frame_samples.clear()
	_unhealthy_accum = 0.0
	_healthy_accum = 0.0


func get_configured_preset() -> String:
	var key := str(ConfigManager.get_value("graphics", "preset", "medium")).to_lower()
	return key if PRESETS.has(key) else "medium"


## Always returns the user's configured preset (no automatic switching).
func get_effective_preset() -> String:
	return get_configured_preset()


func apply_from_config() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var preset_key := get_configured_preset()
	apply_preset(preset_key)
	apply_shadows_from_config()
	var scene_root := get_tree().current_scene
	if scene_root != null:
		apply_map_graphics(scene_root, preset_key)


func apply_preset(preset_name: String) -> void:
	var key := preset_name.to_lower()
	if not PRESETS.has(key):
		key = "medium"

	var cfg: Dictionary = PRESETS[key]
	# Conservative FPS cap (never unlimited or 120 FPS).
	var target_fps := mini(60, int(cfg["target_fps"]))
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = target_fps

	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = float(cfg["render_scale"])
		viewport.msaa_3d = cfg["msaa"]
		viewport.mesh_lod_threshold = float(cfg["mesh_lod_threshold"])


func apply_shadows_from_config() -> void:
	if GameStateManager.is_dedicated_server or not is_inside_tree() or get_tree() == null:
		return
	var preset_key := get_configured_preset()
	var cfg: Dictionary = PRESETS[preset_key]
	var shadows_enabled := bool(ConfigManager.get_value("graphics", "shadows_enabled", true))
	var shadow_quality := str(ConfigManager.get_value("graphics", "shadow_quality", "low")).to_lower()
	var active := shadows_enabled and shadow_quality != "off" and preset_key != "low"

	var atlas_size := int(cfg["shadow_atlas"])
	if shadow_quality == "low":
		atlas_size = mini(atlas_size, 1024)
	if not active:
		RenderingServer.directional_shadow_atlas_set_size(512, false)
	else:
		RenderingServer.directional_shadow_atlas_set_size(atlas_size, true)

	var scene_root := get_tree().current_scene if get_tree() != null else null
	if scene_root != null:
		_apply_shadows_recursive(scene_root, active, shadow_quality if preset_key == "high" else "low")


func apply_map_graphics(scene_root: Node, preset_name: String = "") -> void:
	if scene_root == null or GameStateManager.is_dedicated_server:
		return
	var key := preset_name.to_lower() if not preset_name.is_empty() else get_configured_preset()
	if not PRESETS.has(key):
		key = "medium"
	var cfg: Dictionary = PRESETS[key]
	var map_id := str(scene_root.get("map_id")) if "map_id" in scene_root else ""
	var profile: Dictionary = MAP_ENV_PROFILES.get(map_id, {})

	_apply_map_nodes_recursive(scene_root, cfg, profile, key)


func _apply_map_nodes_recursive(node: Node, cfg: Dictionary, profile: Dictionary, preset_key: String) -> void:
	if node is WorldEnvironment:
		var we := node as WorldEnvironment
		if we.environment != null:
			var env := we.environment
			env.fog_enabled = bool(cfg["fog_enabled"])
			env.glow_enabled = bool(cfg["glow_enabled"])
			if env.glow_enabled:
				env.glow_intensity = 0.25
				env.glow_bloom = 0.06
				env.glow_hdr_threshold = 1.18
			if not profile.is_empty():
				env.fog_light_color = profile["fog_color"] as Color
				env.fog_sun_scatter = 0.16
				env.fog_sky_affect = 0.08
				env.tonemap_exposure = float(profile["exposure"])
				env.tonemap_white = float(profile.get("tonemap_white", 1.32))
				env.ambient_light_color = profile.get("ambient_color", Color(0.74, 0.80, 0.88)) as Color
				env.ambient_light_energy = float(profile.get("ambient_energy", 0.48))
				var base_contrib := float(profile.get("sky_contrib", 0.58))
				if preset_key == "low":
					env.ambient_light_sky_contribution = maxf(0.40, base_contrib - 0.14)
				elif preset_key == "high":
					env.ambient_light_sky_contribution = minf(0.70, base_contrib + 0.08)
				else:
					env.ambient_light_sky_contribution = base_contrib
	elif node is DirectionalLight3D and not profile.is_empty():
		var dl := node as DirectionalLight3D
		dl.light_color = profile["sun_color"] as Color
		dl.light_energy = float(profile["sun_energy"]) * (0.92 if preset_key == "low" else 1.0)
	elif node is GPUParticles3D:
		(node as GPUParticles3D).amount_ratio = float(cfg["particle_ratio"])
	elif node.name == "InteriorProps" and node is Node3D:
		(node as Node3D).visible = (preset_key != "low")

	for child in node.get_children():
		_apply_map_nodes_recursive(child, cfg, profile, preset_key)


func _apply_shadows_recursive(node: Node, active: bool, shadow_quality: String) -> void:
	if node is DirectionalLight3D:
		var dl := node as DirectionalLight3D
		dl.shadow_enabled = active
		if active:
			dl.shadow_bias = 0.025
			dl.shadow_normal_bias = 0.85
			dl.directional_shadow_fade_start = 0.82
			dl.directional_shadow_max_distance = 115.0 if shadow_quality == "high" else 92.0
			dl.directional_shadow_mode = (
				DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				if shadow_quality == "high"
				else DirectionalLight3D.SHADOW_ORTHOGONAL
			)
	for child in node.get_children():
		_apply_shadows_recursive(child, active, shadow_quality)


func _on_scene_changed(scene_root: Node) -> void:
	reset_thermal_state()
	apply_from_config()
	if scene_root != null:
		apply_map_graphics(scene_root)


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "graphics":
		apply_from_config()
