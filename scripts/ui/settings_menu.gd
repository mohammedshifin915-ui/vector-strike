extends Control
## Tactical Settings Menu for Audio and Android-optimized Graphics/Shadow controls.

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const QUALITY_IDS := ["low", "medium", "high"]
const SHADOW_IDS := ["off", "low", "high"]
const SENSITIVITY_PRESET_IDS := ["low", "medium", "high", "custom"]
const SPRINT_MODE_IDS := ["toggle", "hold"]

const SENSITIVITY_PRESETS := {
	"low": {
		"camera_sensitivity": 0.65,
		"camera_sens_horizontal": 0.85,
		"camera_sens_vertical": 0.80,
		"aim_sensitivity": 0.60,
		"ads_sensitivity": 0.55,
		"scope_sensitivity": 0.40,
	},
	"medium": {
		"camera_sensitivity": 1.0,
		"camera_sens_horizontal": 1.0,
		"camera_sens_vertical": 1.0,
		"aim_sensitivity": 0.85,
		"ads_sensitivity": 0.75,
		"scope_sensitivity": 0.55,
	},
	"high": {
		"camera_sensitivity": 1.50,
		"camera_sens_horizontal": 1.25,
		"camera_sens_vertical": 1.15,
		"aim_sensitivity": 1.20,
		"ads_sensitivity": 1.00,
		"scope_sensitivity": 0.80,
	},
}

const SENSITIVITY_SLIDER_SPECS := [
	{"key": "camera_sensitivity", "label": "General Camera"},
	{"key": "camera_sens_horizontal", "label": "Horizontal"},
	{"key": "camera_sens_vertical", "label": "Vertical"},
	{"key": "aim_sensitivity", "label": "General Aim"},
	{"key": "ads_sensitivity", "label": "ADS"},
	{"key": "scope_sensitivity", "label": "Scope"},
]

@onready var _status_label: Label = $RootMargin/VBox/HeaderRow/StatusLabel
@onready var _player_name_input: LineEdit = get_node_or_null("RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/PlayerNameRow/PlayerNameInput")
@onready var _master_slider: HSlider = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/MasterRow/MasterSlider
@onready var _master_val: Label = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/MasterRow/MasterVal
@onready var _music_slider: HSlider = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/MusicRow/MusicSlider
@onready var _music_val: Label = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/MusicRow/MusicVal
@onready var _sfx_slider: HSlider = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/SfxRow/SfxSlider
@onready var _sfx_val: Label = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/SfxRow/SfxVal
@onready var _music_toggle: CheckButton = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/MusicToggle
@onready var _sfx_toggle: CheckButton = $RootMargin/VBox/ScrollContainer/SectionsRow/AudioPanel/AudioVBox/SfxToggle

@onready var _quality_option: OptionButton = $RootMargin/VBox/ScrollContainer/SectionsRow/GraphicsPanel/GraphicsVBox/PresetRow/QualityOption
@onready var _shadow_quality_option: OptionButton = $RootMargin/VBox/ScrollContainer/SectionsRow/GraphicsPanel/GraphicsVBox/ShadowQualityRow/ShadowQualityOption
@onready var _shadows_toggle: CheckButton = $RootMargin/VBox/ScrollContainer/SectionsRow/GraphicsPanel/GraphicsVBox/ShadowsToggle
@onready var _minimap_toggle: CheckButton = $RootMargin/VBox/ScrollContainer/SectionsRow/GraphicsPanel/GraphicsVBox/MinimapToggle
@onready var _apply_graphics_button: Button = $RootMargin/VBox/ScrollContainer/SectionsRow/GraphicsPanel/GraphicsVBox/ApplyGraphicsButton
@onready var _controls_vbox: VBoxContainer = get_node_or_null("RootMargin/VBox/ScrollContainer/SectionsRow/ControlsPanel/ControlsVBox")

var _sens_preset_option: OptionButton
var _sprint_mode_option: OptionButton
var _sens_sliders: Dictionary = {} # key -> HSlider
var _sens_labels: Dictionary = {} # key -> Label
var _reset_sens_button: Button

@onready var _back_button: Button = $RootMargin/VBox/FooterRow/BackButton
@onready var _reset_button: Button = $RootMargin/VBox/FooterRow/ResetButton

var _syncing_ui: bool = false


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	_build_controls_panel()
	_populate_options()
	_load_from_config()

	_master_slider.value_changed.connect(_on_master_changed)
	_music_slider.value_changed.connect(_on_music_changed)
	_sfx_slider.value_changed.connect(_on_sfx_changed)
	_music_toggle.toggled.connect(_on_music_toggled)
	_sfx_toggle.toggled.connect(_on_sfx_toggled)
	_minimap_toggle.toggled.connect(_on_minimap_toggled)

	_apply_graphics_button.pressed.connect(_on_apply_graphics_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_reset_button.pressed.connect(_on_reset_pressed)
	if _player_name_input != null:
		_player_name_input.text_submitted.connect(_on_player_name_committed)
		_player_name_input.focus_exited.connect(_on_player_name_focus_exited)
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _populate_options() -> void:
	_quality_option.clear()
	_quality_option.add_item("Low")
	_quality_option.add_item("Medium")
	_quality_option.add_item("High")

	_shadow_quality_option.clear()
	_shadow_quality_option.add_item("Off")
	_shadow_quality_option.add_item("Low")
	_shadow_quality_option.add_item("High")


func _load_from_config() -> void:
	_syncing_ui = true
	var master_v := float(ConfigManager.get_value("audio", "master_volume", 0.85))
	var music_v := float(ConfigManager.get_value("audio", "music_volume", 0.65))
	var sfx_v := float(ConfigManager.get_value("audio", "sfx_volume", 1.0))
	var music_on := bool(ConfigManager.get_value("audio", "music_enabled", true))
	var sfx_on := bool(ConfigManager.get_value("audio", "sfx_enabled", true))

	_master_slider.value = master_v
	_music_slider.value = music_v
	_sfx_slider.value = sfx_v
	_music_toggle.button_pressed = music_on
	_sfx_toggle.button_pressed = sfx_on
	_update_volume_labels()

	var q := str(ConfigManager.get_value("graphics", "preset", "medium")).to_lower()
	var sq := str(ConfigManager.get_value("graphics", "shadow_quality", "low")).to_lower()
	var sh_on := bool(ConfigManager.get_value("graphics", "shadows_enabled", true))

	_quality_option.selected = maxi(0, QUALITY_IDS.find(q))
	_shadow_quality_option.selected = maxi(0, SHADOW_IDS.find(sq))
	_shadows_toggle.button_pressed = sh_on
	_minimap_toggle.button_pressed = bool(ConfigManager.get_value("gameplay", "minimap_enabled", true))
	if _player_name_input != null:
		_player_name_input.text = PlayerManager.get_display_name()
	_load_controls_from_config()
	_status_label.text = "PRESET: %s" % q.to_upper()
	_syncing_ui = false


func _build_controls_panel() -> void:
	if _controls_vbox == null:
		return
	var title := Label.new()
	title.text = "SENSITIVITY & SPRINT"
	_controls_vbox.add_child(title)

	var sprint_row := HBoxContainer.new()
	sprint_row.custom_minimum_size = Vector2(0, 40)
	sprint_row.add_theme_constant_override("separation", 10)
	var sprint_lbl := Label.new()
	sprint_lbl.custom_minimum_size = Vector2(130, 0)
	sprint_lbl.text = "Sprint Mode"
	sprint_row.add_child(sprint_lbl)
	_sprint_mode_option = OptionButton.new()
	_sprint_mode_option.custom_minimum_size = Vector2(0, 40)
	_sprint_mode_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sprint_mode_option.add_item("Toggle Sprint")
	_sprint_mode_option.add_item("Hold Sprint")
	_sprint_mode_option.item_selected.connect(_on_sprint_mode_selected)
	sprint_row.add_child(_sprint_mode_option)
	_controls_vbox.add_child(sprint_row)

	var preset_row := HBoxContainer.new()
	preset_row.custom_minimum_size = Vector2(0, 40)
	preset_row.add_theme_constant_override("separation", 10)
	var preset_lbl := Label.new()
	preset_lbl.custom_minimum_size = Vector2(130, 0)
	preset_lbl.text = "Sens Preset"
	preset_row.add_child(preset_lbl)
	_sens_preset_option = OptionButton.new()
	_sens_preset_option.custom_minimum_size = Vector2(0, 40)
	_sens_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sens_preset_option.add_item("Low")
	_sens_preset_option.add_item("Medium")
	_sens_preset_option.add_item("High")
	_sens_preset_option.add_item("Custom")
	_sens_preset_option.item_selected.connect(_on_sens_preset_selected)
	preset_row.add_child(_sens_preset_option)
	_controls_vbox.add_child(preset_row)

	for spec: Dictionary in SENSITIVITY_SLIDER_SPECS:
		var key := str(spec["key"])
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(0, 34)
		row.add_theme_constant_override("separation", 8)
		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(130, 0)
		lbl.text = str(spec["label"])
		row.add_child(lbl)

		var slider := HSlider.new()
		slider.min_value = 0.20
		slider.max_value = 2.50
		slider.step = 0.05
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_sens_slider_changed.bind(key))
		row.add_child(slider)

		var val_lbl := Label.new()
		val_lbl.custom_minimum_size = Vector2(54, 0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val_lbl)

		_sens_sliders[key] = slider
		_sens_labels[key] = val_lbl
		_controls_vbox.add_child(row)

	_reset_sens_button = Button.new()
	_reset_sens_button.custom_minimum_size = Vector2(0, 42)
	_reset_sens_button.text = "RESET SENSITIVITY"
	_reset_sens_button.pressed.connect(_on_reset_sensitivity_pressed)
	_controls_vbox.add_child(_reset_sens_button)


func _load_controls_from_config() -> void:
	if _sprint_mode_option != null:
		var sm := str(ConfigManager.get_value("controls", "sprint_mode", "toggle")).to_lower()
		_sprint_mode_option.selected = maxi(0, SPRINT_MODE_IDS.find(sm))
	if _sens_preset_option != null:
		var sp := str(ConfigManager.get_value("controls", "sensitivity_preset", "medium")).to_lower()
		_sens_preset_option.selected = maxi(0, SENSITIVITY_PRESET_IDS.find(sp))
	for spec: Dictionary in SENSITIVITY_SLIDER_SPECS:
		var key := str(spec["key"])
		var val := float(ConfigManager.get_value("controls", key, 1.0))
		if _sens_sliders.has(key):
			(_sens_sliders[key] as HSlider).value = val
		if _sens_labels.has(key):
			(_sens_labels[key] as Label).text = "%.2fx" % val


func _on_sprint_mode_selected(index: int) -> void:
	if _syncing_ui:
		return
	var mode_id: String = SPRINT_MODE_IDS[clampi(index, 0, SPRINT_MODE_IDS.size() - 1)]
	ConfigManager.set_value("controls", "sprint_mode", mode_id)
	_status_label.text = "SPRINT: %s" % mode_id.to_upper()


func _on_sens_preset_selected(index: int) -> void:
	if _syncing_ui:
		return
	var pid: String = SENSITIVITY_PRESET_IDS[clampi(index, 0, SENSITIVITY_PRESET_IDS.size() - 1)]
	ConfigManager.set_value("controls", "sensitivity_preset", pid, false)
	if SENSITIVITY_PRESETS.has(pid):
		var cfg: Dictionary = SENSITIVITY_PRESETS[pid]
		_syncing_ui = true
		for key: String in cfg.keys():
			var v := float(cfg[key])
			ConfigManager.set_value("controls", key, v, false)
			if _sens_sliders.has(key):
				(_sens_sliders[key] as HSlider).value = v
			if _sens_labels.has(key):
				(_sens_labels[key] as Label).text = "%.2fx" % v
		_syncing_ui = false
	ConfigManager.save_config()
	_status_label.text = "SENSITIVITY: %s" % pid.to_upper()


func _on_sens_slider_changed(val: float, key: String) -> void:
	if _sens_labels.has(key):
		(_sens_labels[key] as Label).text = "%.2fx" % val
	if _syncing_ui:
		return
	ConfigManager.set_value("controls", key, val, false)
	ConfigManager.set_value("controls", "sensitivity_preset", "custom", true)
	if _sens_preset_option != null:
		_syncing_ui = true
		_sens_preset_option.selected = SENSITIVITY_PRESET_IDS.find("custom")
		_syncing_ui = false
	_status_label.text = "SENSITIVITY SAVED"


func _on_reset_sensitivity_pressed() -> void:
	var ctrl_defaults: Dictionary = ConfigManager.DEFAULTS.get("controls", {})
	ConfigManager.set_value("controls", "sensitivity_preset", "medium", false)
	for spec: Dictionary in SENSITIVITY_SLIDER_SPECS:
		var key := str(spec["key"])
		ConfigManager.set_value("controls", key, float(ctrl_defaults.get(key, 1.0)), false)
	ConfigManager.save_config()
	_syncing_ui = true
	_load_controls_from_config()
	_syncing_ui = false
	_status_label.text = "SENSITIVITY RESET"


func _on_player_name_committed(new_text: String) -> void:
	var saved := PlayerManager.set_display_name(new_text, true)
	if _player_name_input != null:
		_player_name_input.text = saved
	_status_label.text = "NAME SAVED: %s" % saved


func _on_player_name_focus_exited() -> void:
	if _player_name_input != null:
		_on_player_name_committed(_player_name_input.text)


func _update_volume_labels() -> void:
	_master_val.text = "%d%%" % int(round(_master_slider.value * 100.0))
	_music_val.text = "%d%%" % int(round(_music_slider.value * 100.0))
	_sfx_val.text = "%d%%" % int(round(_sfx_slider.value * 100.0))


func _on_master_changed(val: float) -> void:
	if _syncing_ui:
		return
	_update_volume_labels()
	ConfigManager.set_value("audio", "master_volume", val)
	_status_label.text = "AUDIO SAVED"


func _on_music_changed(val: float) -> void:
	if _syncing_ui:
		return
	_update_volume_labels()
	ConfigManager.set_value("audio", "music_volume", val)
	_status_label.text = "AUDIO SAVED"


func _on_sfx_changed(val: float) -> void:
	if _syncing_ui:
		return
	_update_volume_labels()
	ConfigManager.set_value("audio", "sfx_volume", val)
	_status_label.text = "AUDIO SAVED"


func _on_music_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	ConfigManager.set_value("audio", "music_enabled", pressed)
	_status_label.text = "AUDIO SAVED"


func _on_sfx_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	ConfigManager.set_value("audio", "sfx_enabled", pressed)
	_status_label.text = "AUDIO SAVED"


func _on_minimap_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	ConfigManager.set_value("gameplay", "minimap_enabled", pressed)
	_status_label.text = "MINIMAP SAVED"


func _on_apply_graphics_pressed() -> void:
	var q_idx := clampi(_quality_option.selected, 0, QUALITY_IDS.size() - 1)
	var sq_idx := clampi(_shadow_quality_option.selected, 0, SHADOW_IDS.size() - 1)
	var preset_id: String = QUALITY_IDS[q_idx]
	var shadow_id: String = SHADOW_IDS[sq_idx]
	var shadows_on: bool = _shadows_toggle.button_pressed

	var preset_cfg: Dictionary = GraphicsSettings.PRESETS.get(preset_id, GraphicsSettings.PRESETS["medium"])
	ConfigManager.set_value("graphics", "preset", preset_id, false)
	ConfigManager.set_value("graphics", "target_fps", int(preset_cfg["target_fps"]), false)
	ConfigManager.set_value("graphics", "render_scale", float(preset_cfg["render_scale"]), false)
	ConfigManager.set_value("graphics", "shadow_quality", shadow_id, false)
	ConfigManager.set_value("graphics", "shadows_enabled", shadows_on, true)
	_status_label.text = "PRESET: %s (APPLIED)" % preset_id.to_upper()


func _on_reset_pressed() -> void:
	ConfigManager.reset_to_defaults()
	_load_from_config()
	_status_label.text = "RESET TO DEFAULT"


func _on_back_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(MAIN_MENU_SCENE)
