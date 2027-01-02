extends Control
## Main Menu scene for VECTOR STRIKE.

const MAP_SELECT_SCENE := "res://scenes/ui/map_select_menu.tscn"
const CHARACTER_SCENE := "res://scenes/ui/character_menu.tscn"
const LOBBY_SCENE := "res://scenes/ui/lobby_menu.tscn"
const HOLO_WAR_ROOM_SCENE := "res://scenes/ui/holo_war_room.tscn"
const PROGRESSION_SCENE := "res://scenes/ui/progression_menu.tscn"
const SETTINGS_SCENE := "res://scenes/ui/settings_menu.tscn"

@onready var play_button: Button = $CenterBox/PlayButton
@onready var character_button: Button = $CenterBox/CharacterButton
@onready var lobby_button: Button = $CenterBox/LobbyButton
@onready var holo_war_room_button: Button = $CenterBox/HoloWarRoomButton
@onready var career_button: Button = $CenterBox/CareerButton
@onready var settings_button: Button = $CenterBox/SettingsButton
@onready var quit_button: Button = $CenterBox/QuitButton


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	AudioManager.ensure_menu_music(true)
	if play_button != null:
		play_button.pressed.connect(_on_play_pressed)
	if character_button != null:
		character_button.pressed.connect(_on_character_pressed)
	if lobby_button != null:
		lobby_button.pressed.connect(_on_lobby_pressed)
	if holo_war_room_button != null:
		holo_war_room_button.pressed.connect(_on_holo_war_room_pressed)
	if career_button != null:
		career_button.pressed.connect(_on_career_pressed)
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)
	if quit_button != null:
		quit_button.pressed.connect(_on_quit_pressed)
		if OS.has_feature("android"):
			quit_button.visible = false
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _on_play_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(MAP_SELECT_SCENE)


func _on_character_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(CHARACTER_SCENE)


func _on_lobby_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.LOBBY)
	await SceneManager.change_scene(LOBBY_SCENE)


func _on_holo_war_room_pressed() -> void:
	InputManager.reset_inputs()
	MatchReplayManager.return_scene_path = "res://scenes/ui/main_menu.tscn"
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(HOLO_WAR_ROOM_SCENE)


func _on_career_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(PROGRESSION_SCENE)


func _on_settings_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(SETTINGS_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit(0)
