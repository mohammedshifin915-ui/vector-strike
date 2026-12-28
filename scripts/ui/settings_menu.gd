extends Control
## Tactical Settings Menu for Audio and Android-optimized Graphics/Shadow controls.

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const QUALITY_IDS := ["low", "medium", "high"]
const SHADOW_IDS := ["off", "low", "high"]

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

@onready var _back_button: Button = $RootMargin/VBox/FooterRow/BackButton
@onready var _reset_button: Button = $RootMargin/VBox/FooterRow/ResetButton

var _syncing_ui: bool = false


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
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
	_status_label.text = "PRESET: %s" % q.to_upper()
	_syncing_ui = false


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
