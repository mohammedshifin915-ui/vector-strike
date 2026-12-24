class_name TacticalCommandBackdrop
extends Control
## VECTOR STRIKE — TACTICAL COMMAND ENVIRONMENT
## Lightweight, Android-optimized animated command-center backdrop and shared tactical UI theme.

@export_enum("main", "armory", "workstation", "deployment", "briefing", "comms")
var environment_variant: String = "main"

static var _shared_theme: Theme

var _time: float = 0.0
var _particles: Array[Dictionary] = []
var _is_low_quality: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_refresh_quality()
	_init_particles()
	if ConfigManager != null and not ConfigManager.config_changed.is_connected(_on_config_changed):
		ConfigManager.config_changed.connect(_on_config_changed)
	queue_redraw()


func _exit_tree() -> void:
	if ConfigManager != null and ConfigManager.config_changed.is_connected(_on_config_changed):
		ConfigManager.config_changed.disconnect(_on_config_changed)


func _on_config_changed(section: String, key: String, _val: Variant) -> void:
	if section == "graphics" and (key == "preset" or key == "quality"):
		_refresh_quality()
		queue_redraw()


func _refresh_quality() -> void:
	var q := "medium"
	if ConfigManager != null:
		q = str(ConfigManager.get_value("graphics", "preset", ConfigManager.get_value("graphics", "quality", "medium"))).to_lower()
	_is_low_quality = (q == "low")


func _init_particles() -> void:
	_particles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5130 + environment_variant.hash()
	for i in range(28):
		_particles.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"vx": rng.randf_range(-0.008, 0.008),
			"vy": rng.randf_range(-0.022, -0.006),
			"r": rng.randf_range(1.1, 2.5),
			"crimson": (i % 4 == 0),
		})


func _process(delta: float) -> void:
	if not visible or GameStateManager.is_dedicated_server:
		return
	if _is_low_quality:
		return
	_time += delta
	for p: Dictionary in _particles:
		var nx := float(p["x"]) + float(p["vx"]) * delta
		var ny := float(p["y"]) + float(p["vy"]) * delta
		if ny < -0.02:
			ny = 1.02
		if nx < -0.02:
			nx = 1.02
		elif nx > 1.02:
			nx = -0.02
		p["x"] = nx
		p["y"] = ny
	queue_redraw()


static func apply_menu_theme(root: Control) -> void:
	if root == null:
		return
	root.theme = get_shared_menu_theme()


static func get_shared_menu_theme() -> Theme:
	if _shared_theme != null:
		return _shared_theme

	var t := Theme.new()

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.075, 0.095, 0.125, 0.86)
	panel_sb.border_color = Color(0.28, 0.34, 0.42, 0.85)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(6)
	panel_sb.set_content_margin_all(12)
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.11, 0.14, 0.185, 0.94)
	btn_normal.border_color = Color(0.32, 0.39, 0.48, 0.85)
	btn_normal.set_border_width_all(1)
	btn_normal.border_width_left = 4
	btn_normal.set_corner_radius_all(4)
	btn_normal.set_content_margin_all(8)

	var btn_hover := StyleBoxFlat.new()
	btn_hover.bg_color = Color(0.16, 0.19, 0.24, 0.98)
	btn_hover.border_color = Color(0.88, 0.18, 0.22, 0.95)
	btn_hover.set_border_width_all(2)
	btn_hover.border_width_left = 5
	btn_hover.set_corner_radius_all(4)
	btn_hover.set_content_margin_all(8)

	var btn_pressed := StyleBoxFlat.new()
	btn_pressed.bg_color = Color(0.45, 0.10, 0.13, 0.96)
	btn_pressed.border_color = Color(0.98, 0.28, 0.30, 1.0)
	btn_pressed.set_border_width_all(2)
	btn_pressed.set_corner_radius_all(4)
	btn_pressed.set_content_margin_all(8)

	var btn_disabled := StyleBoxFlat.new()
	btn_disabled.bg_color = Color(0.08, 0.095, 0.12, 0.65)
	btn_disabled.border_color = Color(0.20, 0.24, 0.30, 0.45)
	btn_disabled.set_border_width_all(1)
	btn_disabled.set_corner_radius_all(4)
	btn_disabled.set_content_margin_all(8)

	for cls_name: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls_name, btn_normal)
		t.set_stylebox("hover", cls_name, btn_hover)
		t.set_stylebox("pressed", cls_name, btn_pressed)
		t.set_stylebox("focus", cls_name, btn_hover)
		t.set_stylebox("disabled", cls_name, btn_disabled)
		t.set_color("font_color", cls_name, Color(0.92, 0.95, 0.98))
		t.set_color("font_hover_color", cls_name, Color(1.0, 1.0, 1.0))
		t.set_color("font_pressed_color", cls_name, Color(1.0, 0.92, 0.92))

	var input_sb := StyleBoxFlat.new()
	input_sb.bg_color = Color(0.05, 0.065, 0.09, 0.94)
	input_sb.border_color = Color(0.28, 0.35, 0.44, 0.85)
	input_sb.set_border_width_all(1)
	input_sb.set_corner_radius_all(4)
	input_sb.set_content_margin_all(6)
	t.set_stylebox("normal", "LineEdit", input_sb)
	t.set_stylebox("focus", "LineEdit", btn_hover)
	t.set_color("font_color", "LineEdit", Color(0.93, 0.96, 0.99))

	t.set_color("font_color", "Label", Color(0.89, 0.93, 0.97))
	_shared_theme = t
	return _shared_theme


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 16.0 or h <= 16.0:
		return

	var px := 0.0 if _is_low_quality else sin(_time * 0.38) * 10.0
	var py := 0.0 if _is_low_quality else cos(_time * 0.27) * 5.0

	# 1. Gunmetal & brushed-steel architectural base (never plain black)
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.055, 0.068, 0.088, 1.0))
	draw_rect(Rect2(0.0, 0.0, w, h * 0.42), Color(0.075, 0.092, 0.118, 0.72))
	draw_rect(Rect2(0.0, h * 0.72, w, h * 0.28), Color(0.04, 0.05, 0.068, 0.88))

	# 2. Subtle crimson volumetric light rays from overhead command emitters
	var ray_a := PackedVector2Array([
		Vector2(w * 0.42 + px * 0.4, 0.0),
		Vector2(w * 0.58 + px * 0.4, 0.0),
		Vector2(w * 0.76 + px * 0.9, h),
		Vector2(w * 0.24 + px * 0.9, h),
	])
	draw_colored_polygon(ray_a, Color(0.72, 0.10, 0.14, 0.07))
	var ray_b := PackedVector2Array([
		Vector2(w * 0.12 + px * 0.2, 0.0),
		Vector2(w * 0.20 + px * 0.2, 0.0),
		Vector2(w * 0.32 + px * 0.6, h),
		Vector2(w * 0.05 + px * 0.6, h),
	])
	draw_colored_polygon(ray_b, Color(0.24, 0.36, 0.50, 0.05))

	# 3. Industrial steel wall framing, pillars, and overhead girders
	var pillar_w := maxf(26.0, w * 0.032)
	for side_x: float in [w * 0.045 + px * 0.5, w * (1.0 - 0.045) - pillar_w + px * 0.5]:
		draw_rect(Rect2(side_x, 0.0, pillar_w, h), Color(0.09, 0.11, 0.14, 0.95))
		draw_rect(Rect2(side_x + 3.0, 0.0, 2.0, h), Color(0.24, 0.29, 0.36, 0.45))
		draw_rect(Rect2(side_x + pillar_w - 5.0, 0.0, 2.0, h), Color(0.85, 0.16, 0.20, 0.38))

	# Overhead beam & floor deck trim
	draw_rect(Rect2(0.0, 0.0, w, 26.0), Color(0.08, 0.098, 0.125, 0.95))
	draw_line(Vector2(0.0, 26.0), Vector2(w, 26.0), Color(0.85, 0.16, 0.20, 0.55), 2.0)
	draw_rect(Rect2(0.0, h - 22.0, w, 22.0), Color(0.045, 0.058, 0.078, 0.95))
	draw_line(Vector2(0.0, h - 22.0), Vector2(w, h - 22.0), Color(0.32, 0.40, 0.49, 0.45), 1.5)

	# 4. Perspective tactical grid on operations floor
	var horizon_y := h * 0.62 + py * 0.4
	for i in range(-6, 7):
		var gx_top := w * 0.5 + float(i) * (w * 0.065) + px * 0.3
		var gx_bot := w * 0.5 + float(i) * (w * 0.165) + px * 0.8
		draw_line(Vector2(gx_top, horizon_y), Vector2(gx_bot, h - 22.0), Color(0.24, 0.32, 0.42, 0.18), 1.0)
	for j in range(5):
		var t_row := float(j) / 4.0
		var gy := lerpf(horizon_y, h - 22.0, t_row * t_row)
		draw_line(Vector2(0.0, gy), Vector2(w, gy), Color(0.26, 0.34, 0.44, 0.14 + 0.08 * t_row), 1.0)

	# 5. Variant-specific holographic projections & radar screens
	match environment_variant:
		"main":
			_draw_holo_screen(Rect2(w * 0.09 + px * 0.6, h * 0.20 + py * 0.4, w * 0.21, h * 0.36), "OPS // SECTOR 04")
			_draw_holo_screen(Rect2(w * 0.70 + px * 0.6, h * 0.20 + py * 0.4, w * 0.21, h * 0.36), "RADAR // LIVE")
			_draw_radar(Vector2(w * 0.805 + px * 0.6, h * 0.39 + py * 0.4), minf(w, h) * 0.105)
			_draw_map_projection(Vector2(w * 0.195 + px * 0.6, h * 0.39 + py * 0.4), minf(w, h) * 0.11)
		"armory":
			_draw_holo_screen(Rect2(w * 0.09 + px * 0.4, h * 0.15 + py * 0.3, w * 0.18, h * 0.62), "ARMORY // LOADOUT")
			_draw_holo_screen(Rect2(w * 0.73 + px * 0.4, h * 0.15 + py * 0.3, w * 0.18, h * 0.62), "SPEC // BIO")
			_draw_radar(Vector2(w * 0.82 + px * 0.4, h * 0.28 + py * 0.3), minf(w, h) * 0.07)
		"workstation":
			_draw_holo_screen(Rect2(w * 0.08 + px * 0.4, h * 0.14 + py * 0.3, w * 0.38, h * 0.68), "DIAGNOSTICS")
			_draw_holo_screen(Rect2(w * 0.54 + px * 0.4, h * 0.14 + py * 0.3, w * 0.38, h * 0.68), "SYSTEM // CAL")
			_draw_radar(Vector2(w * 0.86 + px * 0.4, h * 0.24 + py * 0.3), minf(w, h) * 0.065)
		"deployment":
			_draw_map_projection(Vector2(w * 0.5 + px * 0.4, h * 0.5 + py * 0.4), minf(w, h) * 0.32)
			_draw_radar(Vector2(w * 0.88 + px * 0.4, h * 0.18 + py * 0.3), minf(w, h) * 0.075)
		"briefing":
			_draw_holo_screen(Rect2(w * 0.08 + px * 0.4, h * 0.16 + py * 0.3, w * 0.40, h * 0.64), "TEAM // RED")
			_draw_holo_screen(Rect2(w * 0.52 + px * 0.4, h * 0.16 + py * 0.3, w * 0.40, h * 0.64), "SOLO // FFA")
		"comms":
			_draw_radar(Vector2(w * 0.15 + px * 0.4, h * 0.28 + py * 0.3), minf(w, h) * 0.10)
			_draw_radar(Vector2(w * 0.85 + px * 0.4, h * 0.72 + py * 0.3), minf(w, h) * 0.09)
			_draw_map_projection(Vector2(w * 0.5 + px * 0.3, h * 0.5 + py * 0.3), minf(w, h) * 0.22)

	# 6. Ambient particles (skipped on low quality)
	if not _is_low_quality:
		for p: Dictionary in _particles:
			var pos := Vector2(float(p["x"]) * w, float(p["y"]) * h)
			var col := Color(0.92, 0.22, 0.24, 0.35) if bool(p["crimson"]) else Color(0.60, 0.72, 0.84, 0.22)
			draw_circle(pos, float(p["r"]), col)


func _draw_holo_screen(rect: Rect2, _tag: String) -> void:
	draw_rect(rect, Color(0.06, 0.09, 0.13, 0.55))
	draw_rect(rect, Color(0.30, 0.44, 0.58, 0.35), false, 1.5)
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 4.0), Color(0.86, 0.16, 0.20, 0.55))
	for i in range(4):
		var bar_y := rect.position.y + 18.0 + float(i) * 14.0
		if bar_y > rect.end.y - 10.0:
			break
		var pulse := 0.55 if _is_low_quality else 0.45 + 0.35 * sin(_time * 1.8 + float(i) * 1.1)
		draw_rect(Rect2(rect.position.x + 10.0, bar_y, (rect.size.x - 24.0) * pulse, 5.0), Color(0.34, 0.58, 0.76, 0.32))


func _draw_radar(center: Vector2, radius: float) -> void:
	if radius <= 12.0:
		return
	draw_circle(center, radius, Color(0.04, 0.07, 0.10, 0.65))
	draw_arc(center, radius, 0.0, TAU, 36, Color(0.86, 0.18, 0.22, 0.42), 1.5)
	draw_arc(center, radius * 0.62, 0.0, TAU, 28, Color(0.35, 0.50, 0.64, 0.28), 1.0)
	draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), Color(0.35, 0.50, 0.64, 0.22), 1.0)
	draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), Color(0.35, 0.50, 0.64, 0.22), 1.0)
	var ang := _time * 1.4 if not _is_low_quality else 0.7
	var sweep := PackedVector2Array([
		center,
		center + Vector2(cos(ang), sin(ang)) * radius,
		center + Vector2(cos(ang - 0.45), sin(ang - 0.45)) * radius,
	])
	draw_colored_polygon(sweep, Color(0.88, 0.20, 0.24, 0.22))
	draw_line(center, center + Vector2(cos(ang), sin(ang)) * radius, Color(0.95, 0.28, 0.30, 0.65), 1.5)


func _draw_map_projection(center: Vector2, radius: float) -> void:
	if radius <= 16.0:
		return
	draw_arc(center, radius, 0.0, TAU, 40, Color(0.32, 0.48, 0.64, 0.28), 1.2)
	draw_arc(center, radius * 0.72, 0.0, TAU, 32, Color(0.86, 0.18, 0.22, 0.25), 1.0)
	var box_r := radius * 0.48
	draw_rect(Rect2(center.x - box_r, center.y - box_r * 0.65, box_r * 2.0, box_r * 1.3), Color(0.32, 0.48, 0.64, 0.22), false, 1.2)
	if not _is_low_quality:
		var scan_y := center.y - box_r * 0.65 + fmod(_time * 28.0, box_r * 1.3)
		draw_line(Vector2(center.x - box_r, scan_y), Vector2(center.x + box_r, scan_y), Color(0.90, 0.22, 0.25, 0.42), 1.5)
