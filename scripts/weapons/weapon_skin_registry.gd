class_name WeaponSkinRegistry
extends RefCounted
## Consistent, Android-optimized cosmetic weapon skin framework (shared StandardMaterial3D instances).

const SKINS := {
	"crimson": {
		"id": "crimson",
		"name": "CRIMSON",
		"metal": Color(0.20, 0.22, 0.25),
		"polymer": Color(0.11, 0.12, 0.14),
		"accent": Color(0.84, 0.14, 0.16),
		"metallic": 0.80,
		"roughness": 0.34,
	},
	"obsidian": {
		"id": "obsidian",
		"name": "OBSIDIAN",
		"metal": Color(0.10, 0.11, 0.13),
		"polymer": Color(0.07, 0.08, 0.09),
		"accent": Color(0.45, 0.48, 0.54),
		"metallic": 0.72,
		"roughness": 0.42,
	},
	"frost": {
		"id": "frost",
		"name": "FROST",
		"metal": Color(0.62, 0.70, 0.78),
		"polymer": Color(0.24, 0.29, 0.36),
		"accent": Color(0.42, 0.78, 0.96),
		"metallic": 0.82,
		"roughness": 0.30,
	},
	"desert": {
		"id": "desert",
		"name": "DESERT",
		"metal": Color(0.56, 0.47, 0.34),
		"polymer": Color(0.22, 0.23, 0.18),
		"accent": Color(0.74, 0.60, 0.38),
		"metallic": 0.58,
		"roughness": 0.48,
	},
	"phantom": {
		"id": "phantom",
		"name": "PHANTOM",
		"metal": Color(0.14, 0.15, 0.18),
		"polymer": Color(0.09, 0.10, 0.12),
		"accent": Color(0.22, 0.68, 0.74),
		"metallic": 0.76,
		"roughness": 0.36,
	},
}

const ORDERED_SKIN_IDS := ["crimson", "obsidian", "frost", "desert", "phantom"]

static var _mat_cache: Dictionary = {}


static func is_valid_skin(skin_id: String) -> bool:
	return SKINS.has(skin_id)


static func get_all_skins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid: String in ORDERED_SKIN_IDS:
		out.append((SKINS[sid] as Dictionary).duplicate())
	return out


static func _get_slot_material(skin_id: String, slot: String) -> StandardMaterial3D:
	var sid := skin_id if SKINS.has(skin_id) else "crimson"
	var cache_key := "%s:%s" % [sid, slot]
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key] as StandardMaterial3D

	var cfg: Dictionary = SKINS[sid]
	var mat := StandardMaterial3D.new()
	if slot == "accent":
		mat.albedo_color = cfg["accent"] as Color
		mat.metallic = 0.55
		mat.roughness = 0.36
	elif slot == "polymer":
		mat.albedo_color = cfg["polymer"] as Color
		mat.metallic = 0.08
		mat.roughness = 0.74
	else:
		mat.albedo_color = cfg["metal"] as Color
		mat.metallic = float(cfg["metallic"])
		mat.roughness = float(cfg["roughness"])
	_mat_cache[cache_key] = mat
	return mat


static func apply_skin_to_model(model_root: Node3D, skin_id: String) -> void:
	if model_root == null:
		return
	var sid := skin_id if SKINS.has(skin_id) else "crimson"
	var stack: Array[Node] = [model_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var n_low := mi.name.to_lower()
			var slot := "metal"
			if n_low.contains("accent") or n_low.contains("sight"):
				slot = "accent"
			elif n_low.contains("polymer") or n_low.contains("frame"):
				slot = "polymer"
			mi.material_override = _get_slot_material(sid, slot)
		for c in cur.get_children():
			stack.append(c)
