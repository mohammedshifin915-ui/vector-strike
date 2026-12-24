extends Control

const MapRegistryScript = preload("res://scripts/maps/map_registry.gd")
const TDM_PREVIEW_PATH := "res://assets/textures/ui/mode_previews/preview_tdm.png"
const FFA_PREVIEW_PATH := "res://assets/textures/ui/mode_previews/preview_ffa.png"

@onready var _map_label: Label = $RootPanel/VBox/MapLabel
@onready var _tdm_card: PanelContainer = $RootPanel/VBox/ModeCardsRow/TdmCard
@onready var _ffa_card: PanelContainer = $RootPanel/VBox/ModeCardsRow/FfaCard
@onready var _tdm_preview: TextureRect = $RootPanel/VBox/ModeCardsRow/TdmCard/VBox/Preview
@onready var _ffa_preview: TextureRect = $RootPanel/VBox/ModeCardsRow/FfaCard/VBox/Preview
@onready var _tdm_select_btn: Button = $RootPanel/VBox/ModeCardsRow/TdmCard/VBox/SelectButton
@onready var _ffa_select_btn: Button = $RootPanel/VBox/ModeCardsRow/FfaCard/VBox/SelectButton
@onready var _duration_option: OptionButton = $RootPanel/VBox/SettingsPanel/Grid/DurationOption
@onready var _kill_limit_option: OptionButton = $RootPanel/VBox/SettingsPanel/Grid/KillLimitOption
@onready var _bot_count_option: OptionButton = $RootPanel/VBox/SettingsPanel/Grid/BotCountOption
@onready var _difficulty_option: OptionButton = $RootPanel/VBox/SettingsPanel/Grid/DifficultyOption
@onready var _friendly_fire_check: CheckButton = $RootPanel/VBox/SettingsPanel/Grid/FriendlyFireCheck
@onready var _back_button: Button = $RootPanel/VBox/FooterRow/BackButton
@onready var _start_button: Button = $RootPanel/VBox/FooterRow/StartButton

const DURATION_CHOICES := [120.0, 180.0, 300.0, 480.0]
const KILL_LIMIT_CHOICES := [10, 15, 25, 40]
const BOT_COUNT_CHOICES := [2, 3, 5, 6, 8, 10]
const DIFFICULTY_CHOICES := ["EASY", "MEDIUM", "HARD"]

var _selected_mode: int = NetworkProtocol.GameMode.TEAM_DEATHMATCH
var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	_init_card_styles()
	_load_preview_images()
	_populate_options()
	_load_from_state()
	_tdm_select_btn.pressed.connect(_on_select_tdm)
	_ffa_select_btn.pressed.connect(_on_select_ffa)
	_tdm_card.gui_input.connect(_on_card_gui_input.bind(true))
	_ffa_card.gui_input.connect(_on_card_gui_input.bind(false))
	_back_button.pressed.connect(_on_back_pressed)
	_start_button.pressed.connect(_on_start_pressed)
	_refresh_mode_cards()
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _init_card_styles() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.09, 0.12, 0.17, 0.92)
	_style_normal.border_color = Color(0.32, 0.40, 0.50, 0.85)
	_style_normal.set_border_width_all(2)
	_style_normal.set_corner_radius_all(10)
	_style_normal.set_content_margin_all(10)

	_style_selected = StyleBoxFlat.new()
	_style_selected.bg_color = Color(0.11, 0.17, 0.24, 0.96)
	_style_selected.border_color = Color(0.95, 0.65, 0.18, 1.0)
	_style_selected.set_border_width_all(4)
	_style_selected.set_corner_radius_all(10)
	_style_selected.set_content_margin_all(10)


func _load_preview_images() -> void:
	if _tdm_preview != null and ResourceLoader.exists(TDM_PREVIEW_PATH):
		_tdm_preview.texture = ResourceLoader.load(TDM_PREVIEW_PATH) as Texture2D
	if _ffa_preview != null and ResourceLoader.exists(FFA_PREVIEW_PATH):
		_ffa_preview.texture = ResourceLoader.load(FFA_PREVIEW_PATH) as Texture2D


func _on_card_gui_input(event: InputEvent, is_tdm: bool) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		if is_tdm:
			_on_select_tdm()
		else:
			_on_select_ffa()


func _populate_options() -> void:
	_duration_option.clear()
	_duration_option.add_item("2 MIN (120s)")
	_duration_option.add_item("3 MIN (180s)")
	_duration_option.add_item("5 MIN (300s)")
	_duration_option.add_item("8 MIN (480s)")

	_kill_limit_option.clear()
	for k in KILL_LIMIT_CHOICES:
		_kill_limit_option.add_item("%d KILLS" % k)

	_bot_count_option.clear()
	for b in BOT_COUNT_CHOICES:
		_bot_count_option.add_item("%d BOTS" % b)

	_difficulty_option.clear()
	for d in DIFFICULTY_CHOICES:
		_difficulty_option.add_item(d)


func _load_from_state() -> void:
	var map_meta: Dictionary = MapRegistryScript.get_map_info(GameStateManager.selected_map_id)
	var map_name: String = str(map_meta.get("name", GameStateManager.selected_map_id.to_upper()))
	_map_label.text = "SELECTED MAP: %s (%s)" % [map_name, GameStateManager.selected_map_id]

	var ms: Dictionary = GameStateManager.match_settings
	_selected_mode = int(ms.get("game_mode", NetworkProtocol.GameMode.TEAM_DEATHMATCH))

	var dur := float(ms.get("duration_sec", 180.0))
	var dur_idx := 1
	for i in range(DURATION_CHOICES.size()):
		if is_equal_approx(DURATION_CHOICES[i], dur):
			dur_idx = i
			break
	_duration_option.select(dur_idx)

	var kl := int(ms.get("kill_limit", 25))
	var kl_idx := KILL_LIMIT_CHOICES.find(kl)
	_kill_limit_option.select(kl_idx if kl_idx >= 0 else 2)

	var bc := int(ms.get("bot_count", 5))
	var bc_idx := BOT_COUNT_CHOICES.find(bc)
	_bot_count_option.select(bc_idx if bc_idx >= 0 else 2)

	var diff := str(ms.get("bot_difficulty", "MEDIUM")).to_upper()
	var diff_idx := DIFFICULTY_CHOICES.find(diff)
	_difficulty_option.select(diff_idx if diff_idx >= 0 else 1)

	_friendly_fire_check.button_pressed = bool(ms.get("friendly_fire", false))


func _on_select_tdm() -> void:
	_selected_mode = NetworkProtocol.GameMode.TEAM_DEATHMATCH
	_refresh_mode_cards()


func _on_select_ffa() -> void:
	_selected_mode = NetworkProtocol.GameMode.DEATHMATCH
	_refresh_mode_cards()


func _refresh_mode_cards() -> void:
	var is_tdm := _selected_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH
	_tdm_select_btn.text = "SELECTED" if is_tdm else "SELECT TDM"
	_ffa_select_btn.text = "SELECTED" if not is_tdm else "SELECT FFA"
	if _style_selected != null and _style_normal != null:
		_tdm_card.add_theme_stylebox_override("panel", _style_selected if is_tdm else _style_normal)
		_ffa_card.add_theme_stylebox_override("panel", _style_selected if not is_tdm else _style_normal)
	_tdm_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_tdm else Color(0.84, 0.86, 0.90, 0.94)
	_ffa_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if not is_tdm else Color(0.84, 0.86, 0.90, 0.94)
	_friendly_fire_check.disabled = not is_tdm


func build_selected_settings() -> Dictionary:
	var dur_idx := clampi(_duration_option.selected, 0, DURATION_CHOICES.size() - 1)
	var kl_idx := clampi(_kill_limit_option.selected, 0, KILL_LIMIT_CHOICES.size() - 1)
	var bc_idx := clampi(_bot_count_option.selected, 0, BOT_COUNT_CHOICES.size() - 1)
	var diff_idx := clampi(_difficulty_option.selected, 0, DIFFICULTY_CHOICES.size() - 1)
	return {
		"game_mode": _selected_mode,
		"duration_sec": DURATION_CHOICES[dur_idx],
		"kill_limit": KILL_LIMIT_CHOICES[kl_idx],
		"bot_count": BOT_COUNT_CHOICES[bc_idx],
		"bot_difficulty": DIFFICULTY_CHOICES[diff_idx],
		"friendly_fire": _friendly_fire_check.button_pressed if _selected_mode == NetworkProtocol.GameMode.TEAM_DEATHMATCH else false,
	}


func _on_back_pressed() -> void:
	await SceneManager.change_scene("res://scenes/ui/map_select_menu.tscn")


func _on_start_pressed() -> void:
	GameStateManager.set_match_settings(build_selected_settings())
	var scene_path := MapRegistryScript.get_map_scene(GameStateManager.selected_map_id)
	if scene_path.is_empty():
		return
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	await SceneManager.change_scene(scene_path)
