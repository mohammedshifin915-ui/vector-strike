class_name TouchHUD
extends CanvasLayer
## Original VECTOR STRIKE Android landscape HUD and touch controls.

@onready var fps_label: Label = $Root/TopBar/FPSLabel
@onready var jump_button: Button = $Root/RightControls/JumpButton
@onready var pause_button: Button = $Root/TopBar/PauseButton


func _ready() -> void:
	if GameStateManager.is_dedicated_server:
		visible = false
		return

	if jump_button != null:
		jump_button.button_down.connect(_on_jump_down)
		jump_button.button_up.connect(_on_jump_up)
	if pause_button != null:
		pause_button.pressed.connect(_on_pause_pressed)


func _process(_delta: float) -> void:
	if fps_label != null and visible:
		fps_label.text = "FPS %d" % Engine.get_frames_per_second()


func _on_jump_down() -> void:
	InputManager.set_touch_jump(true)


func _on_jump_up() -> void:
	InputManager.set_touch_jump(false)


func _on_pause_pressed() -> void:
	var should_pause := GameStateManager.current_state != GameStateManager.State.PAUSED
	GameStateManager.set_paused(should_pause)
