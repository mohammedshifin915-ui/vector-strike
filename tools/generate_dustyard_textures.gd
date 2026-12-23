@tool
extends SceneTree

const OUT_DIR := "res://assets/textures/dustyard"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_gen_sand()
	_gen_dry_dirt()
	_gen_gravel()
	_gen_concrete()
	_gen_asphalt()
	_gen_steel()
	_gen_rust()
	_gen_hazard_yellow()
	_gen_grass_tuft()
	_gen_sky_clouds()
	print("[DustyardTexGen] Generated all DUSTYARD textures in %s" % OUT_DIR)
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


func _gen_sand() -> void:
	var n1 := _make_noise(101, 0.032, 4)
	var n2 := _make_noise(102, 0.18, 3)
	var n3 := _make_noise(103, 0.011, 3)
	var n_stone := _make_noise(104, 0.42, 2)
	_save_height_pair("tex_desert_sand", 256,
		func(x: int, y: int, s: int) -> float:
			var tuft := n1.get_noise_2d(x % s, y % s) * 0.28
			var blade := n2.get_noise_2d(x % s, y % s) * 0.26
			var pebble := maxf(0.0, n_stone.get_noise_2d(x % s, y % s) - 0.35) * 0.45
			return clampf(0.48 + tuft + blade + pebble, 0.0, 1.0),
		func(x: int, y: int, h: float, _s: int) -> Color:
			var soil_mask := clampf((n3.get_noise_2d(x, y) + 0.15) * 1.1, 0.0, 1.0)
			var pebble := maxf(0.0, n_stone.get_noise_2d(x, y) - 0.42)
			var grass_col := Color(0.18 + h * 0.14, 0.29 + h * 0.17, 0.13 + h * 0.09, 1.0)
			var soil_col := Color(0.28 + h * 0.10, 0.25 + h * 0.08, 0.17 + h * 0.06, 1.0)
			var col := grass_col.lerp(soil_col, soil_mask * 0.38)
			if pebble > 0.0:
				col = col.lerp(Color(0.42, 0.43, 0.40, 1.0), clampf(pebble * 2.2, 0.0, 0.7))
			return col,
		2.6
	)


func _gen_dry_dirt() -> void:
	var n1 := _make_noise(201, 0.04, 5)
	var n2 := _make_noise(202, 0.18, 3)
	_save_height_pair("tex_dry_dirt", 256,
		func(x: int, y: int, _s: int) -> float:
			var base := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var grit := n2.get_noise_2d(x, y) * 0.22
			return clampf(base + grit, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.46 + h * 0.18, 0.37 + h * 0.14, 0.25 + h * 0.10, 1.0),
		2.4
	)


func _gen_gravel() -> void:
	var n1 := _make_noise(301, 0.12, 4)
	var n2 := _make_noise(302, 0.35, 2)
	_save_height_pair("tex_gravel_rock", 256,
		func(x: int, y: int, _s: int) -> float:
			return clampf(0.5 + n1.get_noise_2d(x, y) * 0.45 + n2.get_noise_2d(x, y) * 0.35, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			var v := 0.34 + h * 0.26
			return Color(v * 1.08, v * 0.96, v * 0.80, 1.0),
		3.2
	)


func _gen_concrete() -> void:
	var n1 := _make_noise(401, 0.06, 4)
	_save_height_pair("tex_concrete_yard", 256,
		func(x: int, y: int, s: int) -> float:
			var seam := 0.0
			if x % 128 < 2 or y % 128 < 2:
				seam = -0.35
			return clampf(0.55 + n1.get_noise_2d(x, y) * 0.25 + seam, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			var v := 0.44 + h * 0.18
			return Color(v * 1.04, v * 1.00, v * 0.93, 1.0),
		2.0
	)


func _gen_asphalt() -> void:
	var n1 := _make_noise(501, 0.05, 4)
	var n2 := _make_noise(502, 0.28, 2)
	_save_height_pair("tex_asphalt_yard", 256,
		func(x: int, y: int, _s: int) -> float:
			return clampf(0.5 + n1.get_noise_2d(x, y) * 0.2 + n2.get_noise_2d(x, y) * 0.3, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			var v := 0.22 + h * 0.12
			return Color(v * 1.03, v * 1.01, v * 0.98, 1.0),
		2.6
	)


func _gen_steel() -> void:
	var n1 := _make_noise(601, 0.08, 3)
	_save_height_pair("tex_weathered_steel", 256,
		func(x: int, y: int, _s: int) -> float:
			var panel := -0.25 if (y % 64 < 2) else 0.0
			return clampf(0.55 + n1.get_noise_2d(x * 0.5, y * 1.6) * 0.22 + panel, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.20 + h * 0.12, 0.23 + h * 0.12, 0.27 + h * 0.13, 1.0),
		1.8
	)


func _gen_rust() -> void:
	var n1 := _make_noise(701, 0.07, 4)
	_save_height_pair("tex_container_rust", 256,
		func(x: int, y: int, _s: int) -> float:
			var rib := sin(float(x) * 0.35) * 0.22
			return clampf(0.5 + rib + n1.get_noise_2d(x, y) * 0.25, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.48 + h * 0.22, 0.23 + h * 0.12, 0.13 + h * 0.08, 1.0),
		2.5
	)


func _gen_hazard_yellow() -> void:
	var n1 := _make_noise(801, 0.09, 3)
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in range(256):
		for x in range(256):
			var wear := n1.get_noise_2d(x, y) * 0.14
			var stripe := ((x + y) / 32) % 2 == 0
			var c := Color(0.84 + wear, 0.62 + wear, 0.14 + wear * 0.5, 1.0) if stripe else Color(0.22 + wear, 0.20 + wear, 0.18 + wear, 1.0)
			img.set_pixel(x, y, c)
	img.save_png("%s/tex_hazard_yellow_albedo.png" % OUT_DIR)


func _gen_grass_tuft() -> void:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for blade in range(16):
		var bx := 14.0 + float(blade) * 6.4
		var lean := (float(blade) - 7.5) * 2.1
		for i in range(98):
			var t := float(i) / 98.0
			var px := int(clampf(bx + lean * t * t, 0, 127))
			var py := int(clampf(126.0 - float(i) * (0.76 + (blade % 3) * 0.13), 0, 127))
			var col := Color(0.18 + t * 0.14, 0.31 + t * 0.22, 0.12 + t * 0.08, 1.0)
			img.set_pixel(px, py, col)
			if px + 1 < 128 and t < 0.72:
				img.set_pixel(px + 1, py, col)
	img.save_png("%s/tex_desert_grass.png" % OUT_DIR)


func _gen_sky_clouds() -> void:
	var n1 := _make_noise(901, 0.018, 5)
	var n2 := _make_noise(902, 0.042, 3)
	var img := Image.create(512, 256, false, Image.FORMAT_RGBA8)
	var radius := 82.0
	for y in range(256):
		var elev := 1.0 - (float(y) / 128.0)
		var band := smoothstep(0.03, 0.16, elev) * (1.0 - smoothstep(0.45, 0.85, elev))
		for x in range(512):
			var theta := (float(x) / 512.0) * TAU
			var nx := cos(theta) * radius
			var nz := sin(theta) * radius
			var v := (n1.get_noise_3d(nx, float(y) * 1.4, nz) * 0.65 + n2.get_noise_3d(nx, float(y) * 1.4, nz) * 0.35) * 0.5 + 0.5
			var alpha := clampf((v - 0.44) * 3.2, 0.0, 0.92) * band
			img.set_pixel(x, y, Color(1.0, 0.99, 0.97, alpha))
	img.save_png("%s/tex_sky_clouds.png" % OUT_DIR)
