extends Control

const MapRegistryScript = preload("res://scripts/maps/map_registry.gd")

@onready var _map_label: Label = $RootPanel/VBox/MapLabel
@onready var _tdm_card: PanelContainer = $RootPanel/VBox/ModeCardsRow/TdmCard
@onready var _ffa_card: PanelContainer = $RootPanel/VBox/ModeCardsRow/FfaCard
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


func _ready() -> void:
	_populate_options()
	_load_from_state()
	_tdm_select_btn.pressed.connect(_on_select_tdm)
	_ffa_select_btn.pressed.connect(_on_select_ffa)
	_back_button.pressed.connect(_on_back_pressed)
	_start_button.pressed.connect(_on_start_pressed)
	_refresh_mode_cards()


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
	_tdm_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_tdm else Color(0.75, 0.78, 0.85, 0.9)
	_ffa_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if not is_tdm else Color(0.75, 0.78, 0.85, 0.9)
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
