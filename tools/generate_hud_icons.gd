@tool
extends SceneTree

const OUT_DIR := "res://assets/textures/ui/hud_icons"
const SZ := 64


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_make_fire()
	_make_aim()
	_make_reload()
	_make_jump()
	_make_crouch()
	_make_prone()
	_make_stand()
	_make_switch()
	_make_pause()
	_make_settings()
	_make_medkit()
	print("[HudIconGen] Generated 11 HUD icons in %s" % OUT_DIR)
	quit(0)


func _new_img() -> Image:
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


func _dot(img: Image, cx: float, cy: float, r: float, col: Color = Color.WHITE) -> void:
	var r2 := r * r
	for y in range(maxi(0, int(floor(cy - r - 1))), mini(SZ, int(ceil(cy + r + 1)))):
		for x in range(maxi(0, int(floor(cx - r - 1))), mini(SZ, int(ceil(cx + r + 1)))):
			var d2 := (x - cx) * (x - cx) + (y - cy) * (y - cy)
			if d2 <= r2:
				img.set_pixel(x, y, col)


func _line(img: Image, a: Vector2, b: Vector2, thickness: float = 3.0, col: Color = Color.WHITE) -> void:
	var dist := a.distance_to(b)
	var steps := maxi(1, int(ceil(dist * 2.0)))
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		_dot(img, p.x, p.y, thickness * 0.5, col)


func _ring(img: Image, cx: float, cy: float, r: float, thickness: float = 3.5, start_ang: float = 0.0, end_ang: float = TAU, col: Color = Color.WHITE) -> void:
	var steps := 120
	for i in range(steps + 1):
		var ang := lerpf(start_ang, end_ang, float(i) / float(steps))
		_dot(img, cx + cos(ang) * r, cy + sin(ang) * r, thickness * 0.5, col)


func _rect(img: Image, x0: float, y0: float, w: float, h: float, col: Color = Color.WHITE) -> void:
	for y in range(maxi(0, int(y0)), mini(SZ, int(y0 + h))):
		for x in range(maxi(0, int(x0)), mini(SZ, int(x0 + w))):
			img.set_pixel(x, y, col)


func _make_medkit() -> void:
	var img := _new_img()
	var green := Color(0.32, 0.95, 0.52, 1.0)
	_rect(img, 12, 16, 40, 36, Color(1, 1, 1, 0.92))
	_rect(img, 24, 10, 16, 6, Color(1, 1, 1, 0.92))
	_rect(img, 28, 22, 8, 24, green)
	_rect(img, 20, 30, 24, 8, green)
	img.save_png(OUT_DIR + "/icon_medkit.png")


func _make_fire() -> void:
	var img := _new_img()
	# Stylized bullet + muzzle burst
	_rect(img, 25, 22, 14, 28, Color(1, 1, 1, 0.95))
	for y in range(10, 23):
		var half := (y - 10) * 7.0 / 13.0
		_rect(img, 32 - half, y, half * 2.0, 1.5, Color.WHITE)
	_line(img, Vector2(14, 32), Vector2(20, 32), 3.0)
	_line(img, Vector2(44, 32), Vector2(50, 32), 3.0)
	_line(img, Vector2(17, 18), Vector2(22, 22), 2.5)
	_line(img, Vector2(47, 18), Vector2(42, 22), 2.5)
	img.save_png("%s/icon_fire.png" % OUT_DIR)


func _make_aim() -> void:
	var img := _new_img()
	_ring(img, 32, 32, 18, 3.2)
	_dot(img, 32, 32, 3.2)
	_line(img, Vector2(32, 6), Vector2(32, 18), 3.2)
	_line(img, Vector2(32, 46), Vector2(32, 58), 3.2)
	_line(img, Vector2(6, 32), Vector2(18, 32), 3.2)
	_line(img, Vector2(46, 32), Vector2(58, 32), 3.2)
	img.save_png("%s/icon_aim.png" % OUT_DIR)


func _make_reload() -> void:
	var img := _new_img()
	_ring(img, 32, 32, 17, 4.2, -PI * 0.75, PI * 0.85)
	_line(img, Vector2(44, 14), Vector2(50, 24), 4.0)
	_line(img, Vector2(37, 22), Vector2(50, 24), 4.0)
	img.save_png("%s/icon_reload.png" % OUT_DIR)


func _make_jump() -> void:
	var img := _new_img()
	_line(img, Vector2(32, 14), Vector2(32, 48), 4.5)
	_line(img, Vector2(32, 14), Vector2(18, 28), 4.5)
	_line(img, Vector2(32, 14), Vector2(46, 28), 4.5)
	_line(img, Vector2(18, 52), Vector2(46, 52), 4.0)
	img.save_png("%s/icon_jump.png" % OUT_DIR)


func _make_crouch() -> void:
	var img := _new_img()
	# Tactical crouched silhouette
	_dot(img, 32, 17, 5.5)
	_line(img, Vector2(32, 23), Vector2(28, 37), 5.0)
	_line(img, Vector2(28, 37), Vector2(42, 42), 4.5)
	_line(img, Vector2(42, 42), Vector2(40, 53), 4.0)
	_line(img, Vector2(28, 37), Vector2(20, 52), 4.0)
	_line(img, Vector2(30, 27), Vector2(46, 29), 3.5)
	img.save_png("%s/icon_crouch.png" % OUT_DIR)


func _make_prone() -> void:
	var img := _new_img()
	# Tactical prone silhouette
	_dot(img, 45, 34, 5.0)
	_line(img, Vector2(12, 44), Vector2(42, 41), 5.0)
	_line(img, Vector2(42, 41), Vector2(54, 44), 3.5)
	_line(img, Vector2(12, 44), Vector2(8, 39), 3.5)
	_line(img, Vector2(10, 50), Vector2(54, 50), 2.5, Color(1, 1, 1, 0.65))
	img.save_png("%s/icon_prone.png" % OUT_DIR)


func _make_stand() -> void:
	var img := _new_img()
	_dot(img, 32, 13, 5.2)
	_line(img, Vector2(32, 19), Vector2(32, 38), 5.0)
	_line(img, Vector2(32, 38), Vector2(24, 54), 4.2)
	_line(img, Vector2(32, 38), Vector2(40, 54), 4.2)
	_line(img, Vector2(20, 27), Vector2(44, 27), 3.8)
	img.save_png("%s/icon_stand.png" % OUT_DIR)


func _make_switch() -> void:
	var img := _new_img()
	_line(img, Vector2(14, 24), Vector2(48, 24), 4.0)
	_line(img, Vector2(48, 24), Vector2(38, 16), 4.0)
	_line(img, Vector2(48, 24), Vector2(38, 32), 4.0)
	_line(img, Vector2(50, 42), Vector2(16, 42), 4.0)
	_line(img, Vector2(16, 42), Vector2(26, 34), 4.0)
	_line(img, Vector2(16, 42), Vector2(26, 50), 4.0)
	img.save_png("%s/icon_switch.png" % OUT_DIR)


func _make_pause() -> void:
	var img := _new_img()
	_rect(img, 20, 16, 8, 32)
	_rect(img, 36, 16, 8, 32)
	img.save_png("%s/icon_pause.png" % OUT_DIR)


func _make_settings() -> void:
	var img := _new_img()
	_ring(img, 32, 32, 14, 5.0)
	for i in range(8):
		var a := float(i) * TAU / 8.0
		_line(img, Vector2(32 + cos(a) * 16, 32 + sin(a) * 16), Vector2(32 + cos(a) * 22, 32 + sin(a) * 22), 5.0)
	img.save_png("%s/icon_settings.png" % OUT_DIR)
