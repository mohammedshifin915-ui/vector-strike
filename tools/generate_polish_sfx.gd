@tool
extends SceneTree

const OUT_DIR := "res://assets/audio"
const RATE := 22050


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_save_wav("sfx_kill.wav", 0.28, func(t: float, dur: float) -> float:
		var env := exp(-t * 11.0)
		var f1 := sin(TAU * 660.0 * t)
		var f2 := sin(TAU * 990.0 * maxf(0.0, t - 0.06)) if t > 0.06 else 0.0
		return (f1 * 0.45 + f2 * 0.55) * env * clampf(1.0 - t / dur, 0.0, 1.0)
	)
	_save_wav("sfx_damage.wav", 0.16, func(t: float, _dur: float) -> float:
		var env := exp(-t * 18.0)
		return (sin(TAU * 135.0 * t) * 0.65 + (randf() * 2.0 - 1.0) * 0.35) * env
	)
	_save_wav("sfx_impact.wav", 0.09, func(t: float, _dur: float) -> float:
		var env := exp(-t * 36.0)
		return ((randf() * 2.0 - 1.0) * 0.6 + sin(TAU * 320.0 * t) * 0.4) * env
	)
	_save_wav("sfx_footstep.wav", 0.08, func(t: float, _dur: float) -> float:
		var env := exp(-t * 42.0)
		return ((randf() * 2.0 - 1.0) * 0.45 + sin(TAU * 95.0 * t) * 0.55) * env * 0.55
	)
	_save_wav("sfx_medkit.wav", 0.24, func(t: float, _dur: float) -> float:
		var env := exp(-t * 9.0)
		var freq := 440.0 + t * 520.0
		return sin(TAU * freq * t) * env * 0.55
	)
	print("[PolishSFXGen] Generated 5 polish WAVs in %s" % OUT_DIR)
	quit(0)


func _save_wav(filename: String, duration: float, sample_fn: Callable) -> void:
	var count := int(duration * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(RATE)
		var s := clampf(float(sample_fn.call(t, duration)), -1.0, 1.0)
		var v := int(round(s * 32767.0))
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	wav.save_to_wav("%s/%s" % [OUT_DIR, filename])
