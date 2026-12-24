extends Control
## Cinematic 3.5-second animated intro splash screen for VECTOR STRIKE.

signal splash_completed

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

@onready var _metallic_glow: TextureRect = $MetallicGlow
@onready var _emblem_rect: TextureRect = $CenterStack/EmblemHolder/EmblemRect
@onready var _sweep_bar: ColorRect = $CenterStack/EmblemHolder/SweepBar
@onready var _wordmark_rect: TextureRect = $CenterStack/WordmarkRect
@onready var _fade_overlay: ColorRect = $FadeOverlay
@onready var _particles: CPUParticles2D = $Particles

var _elapsed: float = 0.0
var _finished: bool = false
var _tween: Tween


func _ready() -> void:
	GameStateManager.splash_shown = true
	AudioManager.stop_music()
	if _particles != null and get_viewport_rect().size.x > 0.0:
		_particles.position = get_viewport_rect().size * 0.5
	_play_intro_sequence()


func _play_intro_sequence() -> void:
	_emblem_rect.scale = Vector2(0.84, 0.84)
	_wordmark_rect.scale = Vector2(0.94, 0.94)

	_tween = create_tween()
	_tween.set_parallel(true)

	# Scene 1: Dark introduction & faint metallic/red atmospheric glow (0.0s - 0.9s)
	_tween.tween_property(_metallic_glow, "modulate:a", 1.0, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Scene 2: Emblem emerges from darkness (0.55s - 1.55s) + controlled red energy sweep (0.95s - 1.65s)
	_tween.tween_property(_emblem_rect, "modulate:a", 1.0, 0.95).set_delay(0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_emblem_rect, "scale", Vector2.ONE, 1.05).set_delay(0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_tween.tween_property(_sweep_bar, "modulate:a", 1.0, 0.18).set_delay(0.95)
	_tween.tween_property(_sweep_bar, "position:x", 260.0, 0.65).set_delay(0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_sweep_bar, "modulate:a", 0.0, 0.22).set_delay(1.42)

	# Scene 3: Wordmark reveal (1.50s - 2.40s)
	_tween.tween_property(_wordmark_rect, "modulate:a", 1.0, 0.75).set_delay(1.50).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_wordmark_rect, "scale", Vector2.ONE, 0.85).set_delay(1.50).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# Scene 4: Hold & smooth fade transition into Main Menu (3.05s - 3.50s)
	_tween.tween_property(_fade_overlay, "modulate:a", 1.0, 0.45).set_delay(3.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.chain().tween_callback(_finish_splash)


func _finish_splash() -> void:
	if _finished:
		return
	_finished = true
	splash_completed.emit()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(MAIN_MENU_SCENE)
