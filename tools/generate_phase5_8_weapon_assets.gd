@tool
extends SceneTree

const WPN_RES_DIR := "res://resources/weapons"
const WPN_SCENE_DIR := "res://scenes/weapons"
const ICON_DIR := "res://assets/textures/ui/weapon_icons"
const AUDIO_DIR := "res://assets/audio"

const RELOAD_SFX_PATH := "res://assets/audio/sfx_reload.wav"


func _init() -> void:
	for d in [WPN_RES_DIR, WPN_SCENE_DIR, ICON_DIR, AUDIO_DIR]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))

	_gen_sfx()
	_gen_icons()
	_gen_weapon_models()
	_gen_weapon_resources()
	print("[Phase58Assets] Generated all weapon SFX, icons, 3D models, and .tres resources.")
	quit(0)


func _save_wav(path: String, samples: PackedFloat32Array, sample_rate: int = 22050) -> void:
	var data_bytes := samples.size() * 2
	var f := FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data_bytes)
	f.store_buffer("WAVE".to_ascii_buffer())
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1) # PCM
	f.store_16(1) # Mono
	f.store_32(sample_rate)
	f.store_32(sample_rate * 2)
	f.store_16(2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data_bytes)
	for i in range(samples.size()):
		var v := clampi(int(samples[i] * 32767.0), -32768, 32767)
		f.store_16(v & 0xFFFF)
	f.close()


func _gen_sfx() -> void:
	var sr := 22050
	# SMG: crisp fast high-pop
	var smg := PackedFloat32Array()
	smg.resize(int(sr * 0.14))
	for i in range(smg.size()):
		var t := float(i) / float(sr)
		var env := exp(-t * 36.0)
		smg[i] = (randf_range(-0.6, 0.6) + sin(t * TAU * 320.0 * exp(-t * 14.0)) * 0.5) * env * 0.75
	_save_wav("%s/sfx_smg.wav" % AUDIO_DIR, smg, sr)

	# M80 Marksman: punchy 7.62mm crack + low thump
	var m80 := PackedFloat32Array()
	m80.resize(int(sr * 0.24))
	for i in range(m80.size()):
		var t := float(i) / float(sr)
		var env := exp(-t * 20.0)
		m80[i] = (randf_range(-0.75, 0.75) * 0.65 + sin(t * TAU * 150.0 * exp(-t * 9.0)) * 0.75) * env * 0.85
	_save_wav("%s/sfx_m80.wav" % AUDIO_DIR, m80, sr)

	# Sniper: sharp supersonic crack + deep resonant boom
	var sniper := PackedFloat32Array()
	sniper.resize(int(sr * 0.36))
	for i in range(sniper.size()):
		var t := float(i) / float(sr)
		var env := exp(-t * 12.0)
		sniper[i] = (randf_range(-0.85, 0.85) * 0.6 + sin(t * TAU * 110.0 * exp(-t * 6.0)) * 0.85) * env * 0.90
	_save_wav("%s/sfx_sniper.wav" % AUDIO_DIR, sniper, sr)


func _draw_rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for y in range(maxi(0, y0), mini(img.get_height(), y0 + h)):
		for x in range(maxi(0, x0), mini(img.get_width(), x0 + w)):
			img.set_pixel(x, y, col)


func _gen_icons() -> void:
	var specs := {
		"icon_wpn_ar": func(img: Image):
			_draw_rect(img, 12, 26, 36, 8, Color.WHITE)
			_draw_rect(img, 48, 28, 12, 4, Color.WHITE)
			_draw_rect(img, 28, 34, 6, 14, Color.WHITE)
			_draw_rect(img, 6, 28, 8, 10, Color.WHITE),
		"icon_wpn_pistol": func(img: Image):
			_draw_rect(img, 18, 22, 28, 8, Color.WHITE)
			_draw_rect(img, 20, 30, 8, 16, Color.WHITE),
		"icon_wpn_shotgun": func(img: Image):
			_draw_rect(img, 10, 26, 44, 7, Color.WHITE)
			_draw_rect(img, 24, 33, 18, 5, Color(0.85, 0.85, 0.85))
			_draw_rect(img, 6, 29, 10, 10, Color.WHITE),
		"icon_wpn_smg": func(img: Image):
			_draw_rect(img, 16, 24, 28, 8, Color.WHITE)
			_draw_rect(img, 44, 26, 10, 4, Color.WHITE)
			_draw_rect(img, 26, 32, 6, 18, Color(0.95, 0.82, 0.35))
			_draw_rect(img, 12, 25, 6, 9, Color.WHITE),
		"icon_wpn_m80": func(img: Image):
			_draw_rect(img, 8, 26, 40, 8, Color.WHITE)
			_draw_rect(img, 48, 28, 12, 4, Color.WHITE)
			_draw_rect(img, 22, 20, 14, 5, Color(0.45, 0.85, 1.0))
			_draw_rect(img, 28, 34, 7, 13, Color.WHITE),
		"icon_wpn_sniper": func(img: Image):
			_draw_rect(img, 6, 27, 36, 7, Color.WHITE)
			_draw_rect(img, 42, 29, 18, 3, Color.WHITE)
			_draw_rect(img, 18, 19, 20, 6, Color(0.95, 0.65, 0.25))
			_draw_rect(img, 4, 29, 9, 10, Color.WHITE),
	}
	for iname: String in specs.keys():
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		(specs[iname] as Callable).call(img)
		img.save_png("%s/%s.png" % [ICON_DIR, iname])


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, met: float = 0.4, rough: float = 0.45) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = met
	m.roughness = rough
	mi.material_override = m
	parent.add_child(mi)


func _build_weapon_model(scene_name: String, body_col: Color, accent_col: Color, barrel_len: float, has_scope: bool, mag_h: float) -> void:
	var root := Node3D.new()
	root.name = scene_name
	# Receiver, barrel, handguard, stock, grip, mag
	_add_box(root, Vector3(0.004, 0.005, 0.016), Vector3(0, 0, 0), body_col, 0.65, 0.35)
	_add_box(root, Vector3(0.0022, 0.0022, barrel_len), Vector3(0, 0.001, -0.008 - barrel_len * 0.5), Color(0.14, 0.15, 0.17), 0.85, 0.25)
	_add_box(root, Vector3(0.0036, 0.0036, barrel_len * 0.55), Vector3(0, 0.0008, -0.008 - barrel_len * 0.28), accent_col, 0.4, 0.5)
	_add_box(root, Vector3(0.0032, 0.004, 0.010), Vector3(0, -0.0005, 0.012), accent_col, 0.2, 0.7)
	_add_box(root, Vector3(0.0028, 0.006, 0.004), Vector3(0, -0.0045, 0.004), Color(0.12, 0.12, 0.13), 0.1, 0.8)
	_add_box(root, Vector3(0.0026, mag_h, 0.0045), Vector3(0, -0.003 - mag_h * 0.5, -0.003), Color(0.16, 0.17, 0.19), 0.5, 0.5)
	if has_scope:
		_add_box(root, Vector3(0.0028, 0.0028, 0.011), Vector3(0, 0.0042, -0.001), Color(0.10, 0.11, 0.12), 0.7, 0.2)

	var mf := MeshInstance3D.new()
	mf.name = "MuzzleFlash"
	var sm := SphereMesh.new()
	sm.radius = 0.0045
	sm.height = 0.009
	mf.mesh = sm
	mf.position = Vector3(0, 0.001, -0.009 - barrel_len)
	mf.visible = false
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.82, 0.28)
	mf.material_override = mm
	root.add_child(mf)

	for c in root.get_children():
		c.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, "%s/%s.tscn" % [WPN_SCENE_DIR, scene_name])
	root.free()


func _gen_weapon_models() -> void:
	_build_weapon_model("smg_viper", Color(0.18, 0.20, 0.24), Color(0.28, 0.32, 0.38), 0.012, false, 0.010)
	_build_weapon_model("m80_marksman", Color(0.24, 0.26, 0.22), Color(0.38, 0.34, 0.26), 0.020, true, 0.007)
	_build_weapon_model("sniper_vanguard", Color(0.15, 0.17, 0.19), Color(0.42, 0.38, 0.30), 0.028, true, 0.006)


func _gen_weapon_resources() -> void:
	var reload_sfx := load(RELOAD_SFX_PATH) as AudioStream
	var smg := WeaponData.new()
	smg.weapon_id = "smg_viper"
	smg.display_name = "VIPER-9 SMG"
	smg.weapon_type = WeaponData.WeaponType.SMG
	smg.damage = 16.0
	smg.fire_rate = 13.5
	smg.magazine_size = 36
	smg.starting_reserve = 144
	smg.reload_time = 1.35
	smg.max_range = 60.0
	smg.pellet_count = 1
	smg.spread_deg = 2.1
	smg.recoil_pitch_deg = 0.95
	smg.recoil_yaw_deg = 0.55
	smg.kickback_distance = 0.032
	smg.is_automatic = true
	smg.model_scale = Vector3(15.0, 15.0, 15.0)
	smg.model_offset = Vector3(0.0, 0.02, -0.10)
	smg.model_rotation_deg = Vector3.ZERO
	smg.model_scene = load("%s/smg_viper.tscn" % WPN_SCENE_DIR)
	smg.fire_sfx = load("%s/sfx_smg.wav" % AUDIO_DIR)
	smg.reload_sfx = reload_sfx
	smg.hud_icon = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path("%s/icon_wpn_smg.png" % ICON_DIR)))
	ResourceSaver.save(smg, "%s/weapon_smg.tres" % WPN_RES_DIR)

	var m80 := WeaponData.new()
	m80.weapon_id = "m80_marksman"
	m80.display_name = "M80 MARKSMAN"
	m80.weapon_type = WeaponData.WeaponType.MARKSMAN
	m80.damage = 44.0
	m80.fire_rate = 3.4
	m80.magazine_size = 15
	m80.starting_reserve = 60
	m80.reload_time = 1.85
	m80.max_range = 120.0
	m80.pellet_count = 1
	m80.spread_deg = 0.45
	m80.recoil_pitch_deg = 2.2
	m80.recoil_yaw_deg = 0.5
	m80.kickback_distance = 0.065
	m80.is_automatic = false
	m80.model_scale = Vector3(20.0, 20.0, 20.0)
	m80.model_offset = Vector3(0.0, 0.02, -0.14)
	m80.model_rotation_deg = Vector3.ZERO
	m80.model_scene = load("%s/m80_marksman.tscn" % WPN_SCENE_DIR)
	m80.fire_sfx = load("%s/sfx_m80.wav" % AUDIO_DIR)
	m80.reload_sfx = reload_sfx
	m80.hud_icon = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path("%s/icon_wpn_m80.png" % ICON_DIR)))
	ResourceSaver.save(m80, "%s/weapon_m80.tres" % WPN_RES_DIR)

	var sniper := WeaponData.new()
	sniper.weapon_id = "sniper_vanguard"
	sniper.display_name = "VANGUARD-50"
	sniper.weapon_type = WeaponData.WeaponType.SNIPER
	sniper.damage = 88.0
	sniper.fire_rate = 1.1
	sniper.magazine_size = 5
	sniper.starting_reserve = 25
	sniper.reload_time = 2.3
	sniper.max_range = 160.0
	sniper.pellet_count = 1
	sniper.spread_deg = 0.12
	sniper.recoil_pitch_deg = 3.8
	sniper.recoil_yaw_deg = 0.7
	sniper.kickback_distance = 0.095
	sniper.is_automatic = false
	sniper.model_scale = Vector3(20.0, 20.0, 20.0)
	sniper.model_offset = Vector3(0.0, 0.02, -0.16)
	sniper.model_rotation_deg = Vector3.ZERO
	sniper.model_scene = load("%s/sniper_vanguard.tscn" % WPN_SCENE_DIR)
	sniper.fire_sfx = load("%s/sfx_sniper.wav" % AUDIO_DIR)
	sniper.reload_sfx = reload_sfx
	sniper.hud_icon = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path("%s/icon_wpn_sniper.png" % ICON_DIR)))
	ResourceSaver.save(sniper, "%s/weapon_sniper.tres" % WPN_RES_DIR)

	# Attach HUD icons to existing 3 weapons
	var existing := {
		"weapon_assault_rifle.tres": "icon_wpn_ar.png",
		"weapon_pistol.tres": "icon_wpn_pistol.png",
		"weapon_shotgun.tres": "icon_wpn_shotgun.png",
	}
	for rfile: String in existing.keys():
		var rpath := "%s/%s" % [WPN_RES_DIR, rfile]
		var w := ResourceLoader.load(rpath) as WeaponData
		if w != null:
			w.hud_icon = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path("%s/%s" % [ICON_DIR, existing[rfile]])))
			ResourceSaver.save(w, rpath)
