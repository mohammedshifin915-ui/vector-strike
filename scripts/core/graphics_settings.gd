extends Node
## Applies scalable Android-friendly rendering, smart per-map environment scaling,
## and conservative thermal-safe FPS/frame-time protection.

signal thermal_state_changed(tier: int, effective_preset: String)

const PRESET_ORDER := ["low", "medium", "high"]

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
		"sun_color": Color(1.0, 0.94, 0.82),
		"sun_energy": 1.15,
		"fog_color": Color(0.84, 0.78, 0.68),
		"fog_density": 0.0022,
		"exposure": 0.94,
	},
	"arena_02": {
		"sun_color": Color(0.88, 0.94, 1.0),
		"sun_energy": 1.05,
		"fog_color": Color(0.76, 0.84, 0.94),
		"fog_density": 0.0025,
		"exposure": 0.90,
	},
	"arena_03": {
		"sun_color": Color(0.96, 0.96, 0.98),
		"sun_energy": 1.12,
		"fog_color": Color(0.70, 0.75, 0.82),
		"fog_density": 0.0022,
		"exposure": 0.95,
	},
	"arena_04": {
		"sun_color": Color(0.98, 0.95, 0.88),
		"sun_energy": 1.12,
		"fog_color": Color(0.68, 0.73, 0.76),
		"fog_density": 0.0020,
		"exposure": 0.94,
	},
}

## Thermal protection state (0 = nominal, 1 = elevated, 2 = critical)
var thermal_tier: int = 0
var thermal_step_down_sec: float = 4.0
var thermal_cooldown_sec: float = 12.0

var _frame_samples: Array[float] = []
var _unhealthy_accum: float = 0.0
var _healthy_accum: float = 0.0
var _last_effective_preset: String = "medium"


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


## Records a frame delta for thermal/FPS hysteresis protection (also callable in tests).
func record_frame_sample(delta: float) -> void:
	_frame_samples.append(delta)
	if _frame_samples.size() > 30:
		_frame_samples.pop_front()
	if _frame_samples.size() < 10:
		return

	var total := 0.0
	for s: float in _frame_samples:
		total += s
	var avg_fps := float(_frame_samples.size()) / maxf(0.001, total)

	var effective := get_effective_preset()
	var target_fps := float(PRESETS[effective]["target_fps"])

	if avg_fps < target_fps * 0.78:
		_unhealthy_accum += delta
		_healthy_accum = 0.0
		if _unhealthy_accum >= thermal_step_down_sec and thermal_tier < 2:
			thermal_tier += 1
			_unhealthy_accum = 0.0
			apply_from_config()
			thermal_state_changed.emit(thermal_tier, get_effective_preset())
	elif avg_fps >= target_fps * 0.94:
		_healthy_accum += delta
		_unhealthy_accum = 0.0
		if _healthy_accum >= thermal_cooldown_sec and thermal_tier > 0:
			thermal_tier -= 1
			_healthy_accum = 0.0
			apply_from_config()
			thermal_state_changed.emit(thermal_tier, get_effective_preset())
	else:
		_unhealthy_accum = maxf(0.0, _unhealthy_accum - delta * 0.5)


func reset_thermal_state() -> void:
	thermal_tier = 0
	_frame_samples.clear()
	_unhealthy_accum = 0.0
	_healthy_accum = 0.0
	apply_from_config()


func get_configured_preset() -> String:
	var key := str(ConfigManager.get_value("graphics", "preset", "medium")).to_lower()
	return key if PRESETS.has(key) else "medium"


func get_effective_preset() -> String:
	var idx := PRESET_ORDER.find(get_configured_preset())
	if idx < 0:
		idx = 1
	idx = maxi(0, idx - thermal_tier)
	return PRESET_ORDER[idx]


func apply_from_config() -> void:
	var effective := get_effective_preset()
	_last_effective_preset = effective
	apply_preset(effective)
	apply_shadows_from_config()
	var scene_root := get_tree().current_scene if get_tree() != null else null
	if scene_root != null:
		apply_map_graphics(scene_root, effective)


func apply_preset(preset_name: String) -> void:
	var key := preset_name.to_lower()
	if not PRESETS.has(key):
		key = "medium"

	var cfg: Dictionary = PRESETS[key]
	# Never exceed conservative 60 FPS cap on Android / client.
	var target_fps := mini(60, int(cfg["target_fps"]))
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = target_fps

	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = float(cfg["render_scale"])
		viewport.msaa_3d = cfg["msaa"]
		viewport.mesh_lod_threshold = float(cfg["mesh_lod_threshold"])


func apply_shadows_from_config() -> void:
	if GameStateManager.is_dedicated_server:
		return
	var effective := get_effective_preset()
	var cfg: Dictionary = PRESETS[effective]
	var shadows_enabled := bool(ConfigManager.get_value("graphics", "shadows_enabled", true))
	var shadow_quality := str(ConfigManager.get_value("graphics", "shadow_quality", "low")).to_lower()
	var active := shadows_enabled and shadow_quality != "off" and effective != "low"

	var atlas_size := int(cfg["shadow_atlas"])
	if shadow_quality == "low":
		atlas_size = mini(atlas_size, 1024)
	if not active:
		RenderingServer.directional_shadow_atlas_set_size(512, false)
	else:
		RenderingServer.directional_shadow_atlas_set_size(atlas_size, true)

	var scene_root := get_tree().current_scene if get_tree() != null else null
	if scene_root != null:
		_apply_shadows_recursive(scene_root, active, shadow_quality if effective == "high" else "low")


func apply_map_graphics(scene_root: Node, preset_name: String = "") -> void:
	if scene_root == null or GameStateManager.is_dedicated_server:
		return
	var key := preset_name.to_lower() if not preset_name.is_empty() else get_effective_preset()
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
				env.tonemap_exposure = float(profile["exposure"])
				if preset_key == "low":
					env.ambient_light_sky_contribution = 0.42
				elif preset_key == "high":
					env.ambient_light_sky_contribution = 0.68
				else:
					env.ambient_light_sky_contribution = 0.58
	elif node is DirectionalLight3D and not profile.is_empty():
		var dl := node as DirectionalLight3D
		dl.light_color = profile["sun_color"] as Color
		dl.light_energy = float(profile["sun_energy"]) * (0.92 if preset_key == "low" else 1.0)
	elif node is GPUParticles3D:
		(node as GPUParticles3D).amount_ratio = float(cfg["particle_ratio"])

	for child in node.get_children():
		_apply_map_nodes_recursive(child, cfg, profile, preset_key)


func _apply_shadows_recursive(node: Node, active: bool, shadow_quality: String) -> void:
	if node is DirectionalLight3D:
		var dl := node as DirectionalLight3D
		dl.shadow_enabled = active
		if active:
			dl.directional_shadow_mode = (
				DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				if shadow_quality == "high"
				else DirectionalLight3D.SHADOW_ORTHOGONAL
			)
	for child in node.get_children():
		_apply_shadows_recursive(child, active, shadow_quality)


func _on_scene_changed(scene_root: Node) -> void:
	apply_from_config()
	if scene_root != null:
		apply_map_graphics(scene_root)


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "graphics":
		apply_from_config()
