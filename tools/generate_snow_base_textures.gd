@tool
extends SceneTree

const OUT_DIR := "res://assets/textures/snow_base"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_gen_snow_ground()
	_gen_packed_snow()
	_gen_arctic_concrete()
	_gen_arctic_metal()
	_gen_arctic_rock()
	_gen_pine_foliage()
	_gen_snow_flake()
	print("[SnowBaseTexGen] Generated all SNOW BASE textures in %s" % OUT_DIR)
	quit(0)


func _make_noise(seed_val: int, freq: float, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n


func _save_height_pair(base_name: String, size: int, height_fn: Callable, color_fn: Callable, normal_strength: float = 2.2) -> void:
	var albedo := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	for y in range(size):
		for x in range(size):
			var h: float = height_fn.call(x, y, size)
			heights[y * size + x] = h
			albedo.set_pixel(x, y, color_fn.call(x, y, h, size))
	albedo.save_png("%s/%s_albedo.png" % [OUT_DIR, base_name])

	var normal := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var xl := (x - 1 + size) % size
			var xr := (x + 1) % size
			var yu := (y - 1 + size) % size
			var yd := (y + 1) % size
			var dx := (heights[y * size + xr] - heights[y * size + xl]) * normal_strength
			var dy := (heights[yd * size + x] - heights[yu * size + x]) * normal_strength
			var vec := Vector3(-dx, -dy, 1.0).normalized()
			normal.set_pixel(x, y, Color(vec.x * 0.5 + 0.5, vec.y * 0.5 + 0.5, vec.z * 0.5 + 0.5, 1.0))
	normal.save_png("%s/%s_normal.png" % [OUT_DIR, base_name])


func _gen_snow_ground() -> void:
	var n1 := _make_noise(1101, 0.025, 4)
	var n2 := _make_noise(1102, 0.14, 3)
	var n3 := _make_noise(1103, 0.008, 2)
	_save_height_pair("tex_snow_ground", 256,
		func(x: int, y: int, s: int) -> float:
			var drift := sin(float(x) * 0.11 + n1.get_noise_2d(x, y) * 5.0) * 0.25
			var grain := n2.get_noise_2d(x % s, y % s) * 0.22
			return clampf(0.5 + drift + grain, 0.0, 1.0),
		func(x: int, y: int, h: float, _s: int) -> Color:
			var macro := n3.get_noise_2d(x, y) * 0.06
			return Color(0.76 + h * 0.15 + macro, 0.81 + h * 0.13 + macro, 0.88 + h * 0.10 + macro, 1.0),
		2.0
	)


func _gen_packed_snow() -> void:
	var n1 := _make_noise(1201, 0.04, 4)
	var n2 := _make_noise(1202, 0.22, 3)
	_save_height_pair("tex_packed_snow", 256,
		func(x: int, y: int, _s: int) -> float:
			var rut := sin(float(x) * 0.18) * 0.18
			return clampf(0.45 + n1.get_noise_2d(x, y) * 0.28 + n2.get_noise_2d(x, y) * 0.20 + rut, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.54 + h * 0.18, 0.60 + h * 0.18, 0.69 + h * 0.16, 1.0),
		2.6
	)


func _gen_arctic_concrete() -> void:
	var n1 := _make_noise(1301, 0.06, 4)
	_save_height_pair("tex_arctic_concrete", 256,
		func(x: int, y: int, _s: int) -> float:
			var seam := -0.35 if (x % 128 < 3 or y % 128 < 3) else 0.0
			return clampf(0.52 + n1.get_noise_2d(x, y) * 0.24 + seam, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			var v := 0.36 + h * 0.22
			return Color(v * 0.94, v * 0.98, v * 1.06, 1.0),
		2.2
	)


func _gen_arctic_metal() -> void:
	var n1 := _make_noise(1401, 0.08, 3)
	_save_height_pair("tex_arctic_metal", 256,
		func(x: int, y: int, _s: int) -> float:
			var rib := sin(float(y) * 0.32) * 0.25
			return clampf(0.5 + rib + n1.get_noise_2d(x, y) * 0.16, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			var v := 0.26 + h * 0.20
			return Color(v * 0.90, v * 0.96, v * 1.08, 1.0),
		2.4
	)


func _gen_arctic_rock() -> void:
	var n1 := _make_noise(1501, 0.05, 5)
	var n2 := _make_noise(1502, 0.20, 3)
	_save_height_pair("tex_arctic_rock", 256,
		func(x: int, y: int, _s: int) -> float:
			return clampf(0.48 + n1.get_noise_2d(x, y) * 0.38 + n2.get_noise_2d(x, y) * 0.22, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			if h > 0.68:
				return Color(0.76, 0.82, 0.89, 1.0)
			var v := 0.22 + h * 0.24
			return Color(v * 0.92, v * 0.96, v * 1.04, 1.0),
		3.2
	)


func _gen_pine_foliage() -> void:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(128):
		var t := float(y) / 128.0
		var half_w := lerpf(4.0, 56.0, t)
		for x in range(128):
			var dx := absf(float(x) - 64.0)
			if dx <= half_w:
				var noise_val := sin(float(x) * 0.45 + float(y) * 0.35) * 0.5 + 0.5
				if dx < half_w * 0.82 or noise_val > 0.45:
					var snow_tip := t < 0.28 or (noise_val > 0.72 and dx > half_w * 0.55)
					var col := Color(0.78, 0.85, 0.92, 1.0) if snow_tip else Color(0.11 + noise_val * 0.07, 0.22 + noise_val * 0.10, 0.15 + noise_val * 0.06, 1.0)
					img.set_pixel(x, y, col)
	img.save_png("%s/tex_pine_foliage.png" % OUT_DIR)


func _gen_snow_flake() -> void:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2(float(x) - 15.5, float(y) - 15.5).length() / 15.0
			var a := clampf(1.0 - d * d, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.95, 0.98, 1.0, a * 0.88))
	img.save_png("%s/tex_snow_flake.png" % OUT_DIR)
