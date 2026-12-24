extends Node
## Applies scalable Android-friendly rendering and shadow settings.

const PRESETS := {
	"low": {
		"target_fps": 30,
		"render_scale": 0.70,
		"msaa": Viewport.MSAA_DISABLED,
	},
	"medium": {
		"target_fps": 60,
		"render_scale": 0.85,
		"msaa": Viewport.MSAA_DISABLED,
	},
	"high": {
		"target_fps": 60,
		"render_scale": 1.0,
		"msaa": Viewport.MSAA_2X,
	},
}


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		if DisplayServer.get_name() != "headless":
			Engine.max_fps = 60
		return

	ConfigManager.config_changed.connect(_on_config_changed)
	ConfigManager.config_loaded.connect(apply_from_config)
	SceneManager.scene_changed.connect(_on_scene_changed)
	apply_from_config()


func apply_from_config() -> void:
	var preset_name := str(ConfigManager.get_value("graphics", "preset", "medium"))
	apply_preset(preset_name)
	apply_shadows_from_config()


func apply_preset(preset_name: String) -> void:
	var key := preset_name.to_lower()
	if not PRESETS.has(key):
		key = "medium"

	var cfg: Dictionary = PRESETS[key]
	var target_fps := int(ConfigManager.get_value("graphics", "target_fps", cfg["target_fps"]))
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = target_fps

	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = float(cfg["render_scale"])
		viewport.msaa_3d = cfg["msaa"]


func apply_shadows_from_config() -> void:
	if GameStateManager.is_dedicated_server:
		return
	var shadows_enabled := bool(ConfigManager.get_value("graphics", "shadows_enabled", true))
	var shadow_quality := str(ConfigManager.get_value("graphics", "shadow_quality", "low")).to_lower()
	var active := shadows_enabled and shadow_quality != "off"

	if not active:
		RenderingServer.directional_shadow_atlas_set_size(1024, false)
	elif shadow_quality == "high":
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	else:
		RenderingServer.directional_shadow_atlas_set_size(1024, true)

	var scene_root := get_tree().current_scene if get_tree() != null else null
	if scene_root != null:
		_apply_shadows_recursive(scene_root, active, shadow_quality)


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


func _on_scene_changed(_scene_root: Node) -> void:
	apply_from_config()


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "graphics":
		apply_from_config()
