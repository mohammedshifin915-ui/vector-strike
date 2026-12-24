@tool
extends SceneTree

const CITY_TEX := "res://assets/textures/city_arena"
const MIL_TEX := "res://assets/textures/military_base"
const CITY_MAT := "res://resources/materials/city_arena"
const MIL_MAT := "res://resources/materials/military_base"


func _init() -> void:
	for d in [CITY_TEX, MIL_TEX, CITY_MAT, MIL_MAT]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))

	_gen_city_textures()
	_gen_military_textures()
	_save_city_materials()
	_save_military_materials()
	print("[Phase57TexGen] Generated all City Arena & Military Base PBR textures and materials.")
	quit(0)


func _make_noise(seed_val: int, freq: float, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n


func _save_pbr_pair(dir: String, base_name: String, size: int, height_fn: Callable, color_fn: Callable, normal_strength: float = 2.4) -> void:
	var albedo := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	for y in range(size):
		for x in range(size):
			var h: float = height_fn.call(x, y, size)
			heights[y * size + x] = h
			albedo.set_pixel(x, y, color_fn.call(x, y, h, size))
	albedo.save_png("%s/%s_albedo.png" % [dir, base_name])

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
	normal.save_png("%s/%s_normal.png" % [dir, base_name])


func _gen_city_textures() -> void:
	var n1 := _make_noise(3101, 0.08, 4)
	var n2 := _make_noise(3102, 0.25, 3)
	_save_pbr_pair(CITY_TEX, "tex_urban_asphalt", 256,
		func(x: int, y: int, _s: int) -> float:
			var grain := n2.get_noise_2d(x, y) * 0.28 + n1.get_noise_2d(x, y) * 0.16
			return clampf(0.5 + grain, 0.0, 1.0),
		func(x: int, y: int, h: float, _s: int) -> Color:
			var wear := n1.get_noise_2d(x * 0.4, y * 0.4) * 0.04
			return Color(0.16 + h * 0.09 + wear, 0.17 + h * 0.09 + wear, 0.19 + h * 0.10 + wear, 1.0),
		2.8
	)

	var ns1 := _make_noise(3201, 0.05, 3)
	_save_pbr_pair(CITY_TEX, "tex_sidewalk_paver", 256,
		func(x: int, y: int, _s: int) -> float:
			var gx := x % 64
			var gy := y % 64
			var seam := -0.35 if (gx < 3 or gy < 3) else 0.0
			return clampf(0.58 + ns1.get_noise_2d(x, y) * 0.18 + seam, 0.0, 1.0),
		func(x: int, y: int, h: float, _s: int) -> Color:
			var grime := ns1.get_noise_2d(x * 0.6, y * 0.6) * 0.05
			return Color(0.48 + h * 0.16 + grime, 0.48 + h * 0.15 + grime, 0.46 + h * 0.14 + grime, 1.0),
		3.0
	)

	var nb1 := _make_noise(3301, 0.09, 3)
	_save_pbr_pair(CITY_TEX, "tex_urban_brick", 256,
		func(x: int, y: int, _s: int) -> float:
			var row := int(y / 16)
			var offset := 24 if (row % 2 == 1) else 0
			var bx := (x + offset) % 48
			var by := y % 16
			var mortar := -0.42 if (bx < 3 or by < 3) else 0.0
			return clampf(0.62 + nb1.get_noise_2d(x, y) * 0.15 + mortar, 0.0, 1.0),
		func(x: int, y: int, h: float, _s: int) -> Color:
			var row := int(y / 16)
			var offset := 24 if (row % 2 == 1) else 0
			var bx := (x + offset) % 48
			var by := y % 16
			if bx < 3 or by < 3:
				return Color(0.48, 0.46, 0.43, 1.0)
			var tint := nb1.get_noise_2d(int((x + offset) / 48) * 17, row * 23) * 0.08
			return Color(0.46 + h * 0.16 + tint, 0.25 + h * 0.09 + tint * 0.5, 0.19 + h * 0.07, 1.0),
		3.2
	)

	var np1 := _make_noise(3401, 0.04, 4)
	_save_pbr_pair(CITY_TEX, "tex_urban_plaster", 256,
		func(x: int, y: int, _s: int) -> float:
			return clampf(0.55 + np1.get_noise_2d(x, y) * 0.22, 0.0, 1.0),
		func(x: int, y: int, h: float, _s: int) -> Color:
			var streak := np1.get_noise_2d(x * 1.4, y * 0.25) * 0.06
			return Color(0.58 + h * 0.14 + streak, 0.55 + h * 0.13 + streak, 0.50 + h * 0.12 + streak, 1.0),
		1.8
	)

	var nc1 := _make_noise(3501, 0.08, 3)
	_save_pbr_pair(CITY_TEX, "tex_corrugated_shutter", 256,
		func(x: int, y: int, _s: int) -> float:
			var wave := sin(float(y) * 0.49) * 0.32
			return clampf(0.5 + wave + nc1.get_noise_2d(x, y) * 0.10, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.30 + h * 0.20, 0.33 + h * 0.20, 0.36 + h * 0.20, 1.0),
		3.0
	)

	var nr1 := _make_noise(3601, 0.16, 4)
	_save_pbr_pair(CITY_TEX, "tex_rubble_gravel", 256,
		func(x: int, y: int, _s: int) -> float:
			return clampf(0.5 + nr1.get_noise_2d(x, y) * 0.42, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.36 + h * 0.22, 0.34 + h * 0.20, 0.31 + h * 0.18, 1.0),
		3.4
	)


func _gen_military_textures() -> void:
	var n1 := _make_noise(4101, 0.04, 4)
	_save_pbr_pair(MIL_TEX, "tex_runway_concrete", 256,
		func(x: int, y: int, _s: int) -> float:
			var sx := x % 128
			var sy := y % 128
			var joint := -0.32 if (sx < 3 or sy < 3) else 0.0
			return clampf(0.56 + n1.get_noise_2d(x, y) * 0.18 + joint, 0.0, 1.0),
		func(x: int, y: int, h: float, _s: int) -> Color:
			var stain := n1.get_noise_2d(x * 0.5, y * 0.5) * 0.07
			return Color(0.42 + h * 0.15 + stain, 0.43 + h * 0.15 + stain, 0.41 + h * 0.14 + stain, 1.0),
		2.6
	)

	var n2 := _make_noise(4201, 0.15, 4)
	_save_pbr_pair(MIL_TEX, "tex_base_gravel", 256,
		func(x: int, y: int, _s: int) -> float:
			return clampf(0.5 + n2.get_noise_2d(x, y) * 0.38, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.35 + h * 0.18, 0.33 + h * 0.16, 0.28 + h * 0.13, 1.0),
		3.2
	)

	var n3 := _make_noise(4301, 0.07, 3)
	_save_pbr_pair(MIL_TEX, "tex_olive_armor", 256,
		func(x: int, y: int, _s: int) -> float:
			var px := x % 64
			var py := y % 64
			var seam := -0.25 if (px < 2 or py < 2) else 0.0
			return clampf(0.55 + n3.get_noise_2d(x, y) * 0.12 + seam, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.24 + h * 0.11, 0.28 + h * 0.12, 0.21 + h * 0.09, 1.0),
		2.2
	)

	var n4 := _make_noise(4401, 0.06, 3)
	_save_pbr_pair(MIL_TEX, "tex_hangar_corrugated", 256,
		func(x: int, y: int, _s: int) -> float:
			var wave := sin(float(x) * 0.49) * 0.34
			return clampf(0.5 + wave + n4.get_noise_2d(x, y) * 0.10, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.34 + h * 0.18, 0.37 + h * 0.18, 0.39 + h * 0.19, 1.0),
		3.0
	)

	var n5 := _make_noise(4501, 0.05, 4)
	_save_pbr_pair(MIL_TEX, "tex_bunker_concrete", 256,
		func(x: int, y: int, _s: int) -> float:
			var form := -0.15 if (y % 32 < 2) else 0.0
			return clampf(0.55 + n5.get_noise_2d(x, y) * 0.20 + form, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			return Color(0.38 + h * 0.14, 0.39 + h * 0.14, 0.37 + h * 0.13, 1.0),
		2.5
	)

	var n6 := _make_noise(4601, 0.09, 4)
	_save_pbr_pair(MIL_TEX, "tex_rusted_steel", 256,
		func(x: int, y: int, _s: int) -> float:
			return clampf(0.5 + n6.get_noise_2d(x, y) * 0.30, 0.0, 1.0),
		func(_x: int, _y: int, h: float, _s: int) -> Color:
			var rust := clampf((0.6 - h) * 1.4, 0.0, 1.0)
			return Color(0.28 + rust * 0.24, 0.25 + rust * 0.08, 0.24 - rust * 0.04, 1.0),
		2.6
	)


func _save_mat(mat_dir: String, tex_dir: String, mat_name: String, tex_base: String, roughness: float, metallic: float, triplanar_scale: float, tint: Color = Color.WHITE) -> void:
	var mat := StandardMaterial3D.new()
	var alb_path := "%s/%s_albedo.png" % [tex_dir, tex_base]
	var nrm_path := "%s/%s_normal.png" % [tex_dir, tex_base]
	var alb_img := Image.load_from_file(ProjectSettings.globalize_path(alb_path))
	var nrm_img := Image.load_from_file(ProjectSettings.globalize_path(nrm_path))
	mat.albedo_color = tint
	mat.albedo_texture = ImageTexture.create_from_image(alb_img)
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(nrm_img)
	mat.normal_scale = 1.0
	mat.roughness = roughness
	mat.metallic = metallic
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * triplanar_scale
	ResourceSaver.save(mat, "%s/%s.tres" % [mat_dir, mat_name])


func _save_city_materials() -> void:
	_save_mat(CITY_MAT, CITY_TEX, "mat_urban_asphalt", "tex_urban_asphalt", 0.88, 0.05, 0.16)
	_save_mat(CITY_MAT, CITY_TEX, "mat_sidewalk_paver", "tex_sidewalk_paver", 0.86, 0.02, 0.20, Color(0.76, 0.76, 0.75))
	_save_mat(CITY_MAT, CITY_TEX, "mat_urban_brick", "tex_urban_brick", 0.86, 0.0, 0.14)
	_save_mat(CITY_MAT, CITY_TEX, "mat_urban_plaster", "tex_urban_plaster", 0.82, 0.0, 0.22)
	_save_mat(CITY_MAT, CITY_TEX, "mat_corrugated_shutter", "tex_corrugated_shutter", 0.52, 0.65, 0.35)
	_save_mat(CITY_MAT, CITY_TEX, "mat_rubble_gravel", "tex_rubble_gravel", 0.94, 0.0, 0.30)


func _save_military_materials() -> void:
	_save_mat(MIL_MAT, MIL_TEX, "mat_runway_concrete", "tex_runway_concrete", 0.86, 0.03, 0.14, Color(0.72, 0.74, 0.74))
	_save_mat(MIL_MAT, MIL_TEX, "mat_base_gravel", "tex_base_gravel", 0.95, 0.0, 0.22, Color(0.78, 0.76, 0.72))
	_save_mat(MIL_MAT, MIL_TEX, "mat_olive_armor", "tex_olive_armor", 0.58, 0.45, 0.28)
	_save_mat(MIL_MAT, MIL_TEX, "mat_hangar_corrugated", "tex_hangar_corrugated", 0.48, 0.68, 0.24)
	_save_mat(MIL_MAT, MIL_TEX, "mat_bunker_concrete", "tex_bunker_concrete", 0.88, 0.02, 0.22)
	_save_mat(MIL_MAT, MIL_TEX, "mat_rusted_steel", "tex_rusted_steel", 0.64, 0.62, 0.30)
