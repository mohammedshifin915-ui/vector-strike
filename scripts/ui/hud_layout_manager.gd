class_name HudLayoutManager
extends RefCounted
## Manages normalized persistent HUD control positions, scales, and opacities.

const CONTROL_IDS := [
	"joystick",
	"fire",
	"aim",
	"reload",
	"jump",
	"crouch",
	"prone",
	"stand",
	"switch",
	"medkit",
	"sprint",
]

const DEFAULT_LAYOUT := {
	"joystick": {"nx": 0.16, "ny": 0.72, "scale": 1.0, "opacity": 0.85},
	"fire": {"nx": 0.88, "ny": 0.74, "scale": 1.0, "opacity": 0.88},
	"aim": {"nx": 0.76, "ny": 0.66, "scale": 1.0, "opacity": 0.82},
	"reload": {"nx": 0.88, "ny": 0.50, "scale": 1.0, "opacity": 0.82},
	"jump": {"nx": 0.76, "ny": 0.84, "scale": 1.0, "opacity": 0.82},
	"crouch": {"nx": 0.66, "ny": 0.84, "scale": 1.0, "opacity": 0.82},
	"prone": {"nx": 0.56, "ny": 0.84, "scale": 1.0, "opacity": 0.82},
	"stand": {"nx": 0.66, "ny": 0.66, "scale": 1.0, "opacity": 0.88},
	"switch": {"nx": 0.76, "ny": 0.48, "scale": 1.0, "opacity": 0.82},
	"medkit": {"nx": 0.56, "ny": 0.66, "scale": 1.0, "opacity": 0.85},
	"sprint": {"nx": 0.66, "ny": 0.48, "scale": 1.0, "opacity": 0.82},
}


static func get_default_layout() -> Dictionary:
	return DEFAULT_LAYOUT.duplicate(true)


static func load_layout() -> Dictionary:
	var saved: Variant = ConfigManager.get_value("hud_layout", "controls", {})
	var merged := get_default_layout()
	if saved is Dictionary:
		for key: String in CONTROL_IDS:
			if (saved as Dictionary).has(key) and (saved as Dictionary)[key] is Dictionary:
				var item: Dictionary = (saved as Dictionary)[key]
				merged[key] = {
					"nx": clampf(float(item.get("nx", merged[key]["nx"])), 0.03, 0.97),
					"ny": clampf(float(item.get("ny", merged[key]["ny"])), 0.04, 0.96),
					"scale": clampf(float(item.get("scale", 1.0)), 0.65, 1.5),
					"opacity": clampf(float(item.get("opacity", 0.85)), 0.35, 1.0),
				}
	return merged


static func save_layout(layout: Dictionary) -> void:
	var clean := get_default_layout()
	for key: String in CONTROL_IDS:
		if layout.has(key) and layout[key] is Dictionary:
			var item: Dictionary = layout[key]
			clean[key] = {
				"nx": clampf(float(item.get("nx", clean[key]["nx"])), 0.03, 0.97),
				"ny": clampf(float(item.get("ny", clean[key]["ny"])), 0.04, 0.96),
				"scale": clampf(float(item.get("scale", 1.0)), 0.65, 1.5),
				"opacity": clampf(float(item.get("opacity", 0.85)), 0.35, 1.0),
			}
	ConfigManager.set_value("hud_layout", "controls", clean, true)


static func reset_layout() -> Dictionary:
	var def := get_default_layout()
	ConfigManager.set_value("hud_layout", "controls", def, true)
	return def


static func clamp_normalized_pos(nx: float, ny: float, ctrl_size: Vector2, viewport_size: Vector2) -> Vector2:
	var vw := maxf(1.0, viewport_size.x)
	var vh := maxf(1.0, viewport_size.y)
	var half_w := clampf((ctrl_size.x * 0.5) / vw, 0.03, 0.25)
	var half_h := clampf((ctrl_size.y * 0.5) / vh, 0.04, 0.25)
	return Vector2(clampf(nx, half_w, 1.0 - half_w), clampf(ny, half_h, 1.0 - half_h))


static func apply_to_control(ctrl: Control, base_size: Vector2, entry: Dictionary, viewport_size: Vector2) -> void:
	if ctrl == null:
		return
	var sc := clampf(float(entry.get("scale", 1.0)), 0.65, 1.5)
	var op := clampf(float(entry.get("opacity", 0.85)), 0.35, 1.0)
	var target_size := base_size * sc
	var norm := clamp_normalized_pos(float(entry.get("nx", 0.5)), float(entry.get("ny", 0.5)), target_size, viewport_size)
	var center := Vector2(norm.x * viewport_size.x, norm.y * viewport_size.y)
	ctrl.size = target_size
	ctrl.position = center - target_size * 0.5
	ctrl.modulate.a = op
