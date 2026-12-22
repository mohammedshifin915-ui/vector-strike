extends Control
## Main Menu scene for VECTOR STRIKE.

const DUSTYARD_SCENE := "res://scenes/maps/dustyard/dustyard.tscn"

@onready var play_button: Button = $CenterBox/PlayButton
@onready var quit_button: Button = $CenterBox/QuitButton


func _ready() -> void:
	if play_button != null:
		play_button.pressed.connect(_on_play_pressed)
	if quit_button != null:
		quit_button.pressed.connect(_on_quit_pressed)
		if OS.has_feature("android"):
			quit_button.visible = false


func _on_play_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	await SceneManager.change_scene(DUSTYARD_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit(0)
