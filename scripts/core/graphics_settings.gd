class_name GraphicsSettings
extends Node
## Applies scalable Android-friendly rendering and frame rate settings.

const PRESETS := {
	"low": {
		"target_fps": 30,
		"render_scale": 0.70,
		"msaa": Viewport.MSAA_DISABLED,
		"shadows": false,
	},
	"medium": {
		"target_fps": 60,
		"render_scale": 0.85,
		"msaa": Viewport.MSAA_DISABLED,
		"shadows": true,
	},
	"high": {
		"target_fps": 60,
		"render_scale": 1.0,
		"msaa": Viewport.MSAA_2X,
		"shadows": true,
	},
}


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		Engine.max_fps = 60
		return

	ConfigManager.config_changed.connect(_on_config_changed)
	apply_from_config()


func apply_from_config() -> void:
	var preset_name := str(ConfigManager.get_value("graphics", "preset", "medium"))
	apply_preset(preset_name)


func apply_preset(preset_name: String) -> void:
	var key := preset_name.to_lower()
	if not PRESETS.has(key):
		key = "medium"

	var cfg: Dictionary = PRESETS[key]
	var target_fps := int(ConfigManager.get_value("graphics", "target_fps", cfg["target_fps"]))
	Engine.max_fps = target_fps

	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = float(cfg["render_scale"])
		viewport.msaa_3d = cfg["msaa"]


func _on_config_changed(section: String, _key: String, _value: Variant) -> void:
	if section == "graphics":
		apply_from_config()
