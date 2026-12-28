extends Node
## Manages persistent user configuration and notifies subsystems on changes.

signal config_changed(section: String, key: String, value: Variant)
signal config_loaded

const SETTINGS_PATH := "user://settings.cfg"

const DEFAULTS := {
	"controls": {
		"move_sensitivity": 1.0,
		"camera_sensitivity": 1.0,
		"camera_sens_horizontal": 1.0,
		"camera_sens_vertical": 1.0,
		"aim_sensitivity": 0.85,
		"ads_sensitivity": 0.75,
		"scope_sensitivity": 0.55,
		"sensitivity_preset": "medium",
		"sprint_mode": "toggle",
		"touch_camera_sensitivity": 0.35,
		"touch_joystick_deadzone": 0.12,
		"invert_y": false,
		"aim_assist_strength": 0.55,
		"aim_assist_angle_deg": 6.0,
		"aim_target_range": 90.0,
		"aim_target_sticky": true,
	},
	"graphics": {
		"preset": "medium",
		"target_fps": 45,
		"render_scale": 0.85,
		"shadow_quality": "low",
		"shadows_enabled": true,
	},
	"audio": {
		"master_volume": 0.85,
		"sfx_volume": 1.0,
		"music_volume": 0.65,
		"music_enabled": true,
		"sfx_enabled": true,
	},
	"network": {
		"preferred_region": "eu-west",
		"default_server_port": 7777,
	},
	"gameplay": {
		"offline_bot_count": 12,
		"bot_difficulty": "medium",
		"medkit_heal_amount": 75.0,
		"medkit_duration": 3.5,
		"medkit_starting_count": 2,
		"medkit_max_count": 4,
		"minimap_enabled": true,
	},
	"hud_layout": {},
}

var _config := ConfigFile.new()


func _ready() -> void:
	load_config()


func load_config() -> void:
	var err := _config.load(SETTINGS_PATH)
	if err != OK:
		_apply_defaults()
		save_config()
	else:
		_ensure_missing_defaults()
	config_loaded.emit()


func save_config() -> void:
	var err := _config.save(SETTINGS_PATH)
	if err != OK:
		push_warning("ConfigManager: Failed to save settings (%s)." % error_string(err))


func get_value(section: String, key: String, fallback: Variant = null) -> Variant:
	if _config.has_section_key(section, key):
		return _config.get_value(section, key)
	if DEFAULTS.has(section) and DEFAULTS[section].has(key):
		return DEFAULTS[section][key]
	return fallback


func set_value(section: String, key: String, value: Variant, persist: bool = true) -> void:
	_config.set_value(section, key, value)
	config_changed.emit(section, key, value)
	if persist:
		save_config()


func reset_to_defaults() -> void:
	_config.clear()
	_apply_defaults()
	save_config()
	config_loaded.emit()


func _apply_defaults() -> void:
	for section: String in DEFAULTS.keys():
		for key: String in DEFAULTS[section].keys():
			_config.set_value(section, key, DEFAULTS[section][key])


func _ensure_missing_defaults() -> void:
	var changed := false
	for section: String in DEFAULTS.keys():
		for key: String in DEFAULTS[section].keys():
			if not _config.has_section_key(section, key):
				_config.set_value(section, key, DEFAULTS[section][key])
				changed = true
	if changed:
		save_config()
