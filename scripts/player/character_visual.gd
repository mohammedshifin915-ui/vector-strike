class_name CharacterVisual
extends Node3D
## Drives the rigged humanoid Skeleton3D, layered upper/lower-body AnimationTree,
## procedural Crouch/Prone bone poses, and RightHand weapon socket.

const COMBAT_ANIMS_PATH := "res://assets/animations/humanoid_combat_anims.res"
const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const CosmeticRegistryScript := preload("res://scripts/characters/cosmetic_registry.gd")
const WeaponGripRegistryScript := preload("res://scripts/weapons/weapon_grip_registry.gd")
const UPPER_BODY_BONES := [
	"Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
]
const PRONE_BONES := [
	"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "RightShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
]

@export var model_scene: PackedScene
@export var move_blend_speed: float = 10.0

var weapon_socket: Marker3D
var _hand_anchor: Marker3D
var _model_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _anim_tree: AnimationTree
var _state_machine: AnimationNodeStateMachinePlayback

var _locomotion_blend: float = 0.0
var _aim_blend: float = 0.0
var _is_dead: bool = false
var _posture: int = 0
var _crouch_weight: float = 0.0
var _prone_weight: float = 0.0
var _aim_pitch: float = 0.0
var _target_aim_pitch: float = 0.0
var _is_healing: bool = false
var _heal_weight: float = 0.0
var _recoil_kick: float = 0.0

var _bone_indices: Dictionary = {}
var _current_model_path: String = ""
var _current_customization: Dictionary = {}
var _accessory_nodes: Array[Node] = []
var _active_weapon_id: String = "assault_rifle"
var _active_character_id: String = "op_vanguard_m"
var _is_sprinting: bool = false
var _is_reloading_anim: bool = false
var _sprint_tilt: float = 0.0
var _reload_tilt: float = 0.0
var _crawl_phase: float = 0.0
var _crawl_speed_ratio: float = 0.0
var _crawl_dir_sign: float = 1.0
var _sway_time: float = 0.0
var _move_bob_amount: float = 0.0


func _ready() -> void:
	if model_scene != null:
		_current_model_path = model_scene.resource_path
		_setup_character(model_scene)


func set_posture(posture: int) -> void:
	_posture = clampi(posture, 0, 2)


func set_aim_pitch(pitch: float) -> void:
	_target_aim_pitch = clampf(pitch, -0.75, 0.75)


func set_healing(active: bool) -> void:
	_is_healing = active


func _process(delta: float) -> void:
	_sway_time += delta
	var target_crouch := 1.0 if _posture == 1 else 0.0
	var target_prone := 1.0 if _posture == 2 else 0.0
	var t := clampf(12.0 * delta, 0.0, 1.0)
	_crouch_weight = lerpf(_crouch_weight, target_crouch, t)
	_prone_weight = lerpf(_prone_weight, target_prone, t)
	_heal_weight = lerpf(_heal_weight, 1.0 if _is_healing else 0.0, t)

	if _model_root != null and not _is_dead:
		# Prone: model_root has rotation.y = PI (GLB faces +Z), so +1.52 rad around local X lays flat face-DOWN.
		_model_root.position.y = lerpf(0.0, 0.15, _prone_weight)
		_model_root.position.x = 0.0
		_model_root.rotation.x = lerpf(0.0, 1.52, _prone_weight)

	_aim_pitch = lerpf(_aim_pitch, _target_aim_pitch, clampf(16.0 * delta, 0.0, 1.0))
	_recoil_kick = lerpf(_recoil_kick, 0.0, clampf(18.0 * delta, 0.0, 1.0))
	_sprint_tilt = lerpf(_sprint_tilt, 1.0 if _is_sprinting else 0.0, clampf(10.0 * delta, 0.0, 1.0))
	_reload_tilt = lerpf(_reload_tilt, 1.0 if _is_reloading_anim else 0.0, clampf(12.0 * delta, 0.0, 1.0))

	if weapon_socket != null and _hand_anchor != null and not _is_dead and is_inside_tree():
		var grip_off := WeaponGripRegistryScript.get_character_grip_offset(_active_character_id)
		var sway_damp := 1.0 - _aim_blend * 0.65
		var bob_amp := (0.004 + _move_bob_amount * 0.012) * sway_damp * (1.0 - _prone_weight * 0.6)
		var bob_vec := Vector3(sin(_sway_time * 7.5) * bob_amp * 0.5, absf(cos(_sway_time * 7.5)) * bob_amp, 0.0)
		weapon_socket.global_position = _hand_anchor.global_position + global_transform.basis * (grip_off + bob_vec) + global_transform.basis.z * _recoil_kick
		var wspec := WeaponGripRegistryScript.get_weapon_spec(_active_weapon_id)
		var idle_sway := Vector3(sin(_sway_time * 1.9) * 0.65, cos(_sway_time * 1.4) * 0.55, 0.0) * sway_damp
		var base_rot := Vector3(rad_to_deg(_aim_pitch + _recoil_kick * 1.4), 0.0, 0.0) + idle_sway
		var sprint_rot := (wspec.get("sprint_rot_deg", Vector3.ZERO) as Vector3) * _sprint_tilt
		var reload_rot := (wspec.get("reload_rot_deg", Vector3.ZERO) as Vector3) * _reload_tilt
		weapon_socket.rotation_degrees = base_rot + sprint_rot + reload_rot


func _setup_character(scene: PackedScene) -> void:
	_model_root = scene.instantiate() as Node3D
	if _model_root == null:
		return
	# Quaternius GLBs face +Z; rotate 180 deg so character faces -Z (Godot forward).
	_model_root.rotation.y = PI
	add_child(_model_root)

	_skeleton = _find_type(_model_root, "Skeleton3D") as Skeleton3D
	_cache_bone_indices()
	_anim_player = _find_type(_model_root, "AnimationPlayer") as AnimationPlayer
	if _anim_player == null:
		_anim_player = AnimationPlayer.new()
		_anim_player.name = "CombatAnimPlayer"
		_model_root.add_child(_anim_player)

	if ResourceLoader.exists(COMBAT_ANIMS_PATH):
		var lib := ResourceLoader.load(COMBAT_ANIMS_PATH) as AnimationLibrary
		if lib != null:
			_anim_player.add_animation_library("", lib)

	_setup_weapon_socket()
	_setup_animation_tree()


func _cache_bone_indices() -> void:
	_bone_indices.clear()
	if _skeleton == null:
		return
	for bname: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
			"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
			"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
			"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]:
		var idx := _skeleton.find_bone(bname)
		if idx != -1:
			_bone_indices[bname] = idx


func _setup_weapon_socket() -> void:
	if weapon_socket == null:
		weapon_socket = Marker3D.new()
		weapon_socket.name = "WeaponSocket"
		add_child(weapon_socket)

	if _hand_anchor != null and is_instance_valid(_hand_anchor):
		_hand_anchor.queue_free()
	_hand_anchor = Marker3D.new()
	_hand_anchor.name = "HandAnchor"
	if _skeleton != null and _skeleton.find_bone("RightHand") != -1:
		var bone_att := BoneAttachment3D.new()
		bone_att.name = "RightHandAttachment"
		bone_att.bone_name = "RightHand"
		_skeleton.add_child(bone_att)
		bone_att.add_child(_hand_anchor)
	else:
		add_child(_hand_anchor)


func apply_customization(raw_cfg: Dictionary) -> void:
	var cfg := CosmeticRegistryScript.sanitize_loadout(raw_cfg)
	_current_customization = cfg
	_active_character_id = str(cfg.get("character_id", "op_vanguard_m"))
	var char_meta := CharacterRegistryScript.get_character(str(cfg["character_id"]))
	var target_path := str(char_meta.get("model_path", ""))
	if not target_path.is_empty() and target_path != _current_model_path and ResourceLoader.exists(target_path):
		var new_scene := ResourceLoader.load(target_path) as PackedScene
		if new_scene != null:
			if _model_root != null:
				_model_root.queue_free()
				_model_root = null
			_anim_tree = null
			_anim_player = null
			_skeleton = null
			_state_machine = null
			_current_model_path = target_path
			model_scene = new_scene
			_setup_character(new_scene)

	if _model_root != null:
		var bscale: Vector3 = char_meta.get("body_scale", Vector3.ONE)
		_model_root.scale = bscale

	if not GameStateManager.is_dedicated_server:
		_apply_outfit_colors(str(cfg["outfit_id"]), char_meta)
		_rebuild_accessories(cfg, char_meta)


func get_customization() -> Dictionary:
	return _current_customization.duplicate()


func _apply_outfit_colors(outfit_id: String, char_meta: Dictionary = {}) -> void:
	if _model_root == null:
		return
	var outfit := CosmeticRegistryScript.get_outfit(outfit_id)
	var jacket_col: Color = outfit.get("jacket", Color(0.24, 0.27, 0.32))
	var pants_col: Color = outfit.get("pants", Color(0.18, 0.20, 0.23))
	var boots_col: Color = outfit.get("boots", Color(0.10, 0.10, 0.11))
	var gear_tint: Color = char_meta.get("gear_tint", Color(0.22, 0.25, 0.22))
	var rough := float(outfit.get("roughness", 0.84))
	var is_default_outfit := (outfit_id == "outfit_default")

	var stack: Array[Node] = [_model_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var sname := mi.name.to_lower()
			if sname.contains("eye") or sname.contains("brow") or sname.contains("lash") \
					or sname.contains("hair") or sname.contains("short") or sname.contains("bob") \
					or sname.contains("braid") or sname.contains("ponytail") or sname.contains("afro"):
				mi.set_surface_override_material(0, null)
			else:
				var surf_count := mi.mesh.get_surface_count() if mi.mesh != null else 0
				for s in range(surf_count):
					var base_mat := mi.get_active_material(s)
					var mat := (base_mat.duplicate() if base_mat is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
					var has_tex := mat.albedo_texture != null
					if sname.contains("base"):
						mat.roughness = 0.62
						mat.metallic = 0.0
					elif sname.contains("headset") or sname.contains("goggle"):
						mat.roughness = 0.34
						mat.metallic = 0.45
					elif sname.contains("vest") or sname.contains("rig") or sname.contains("backpack"):
						mat.albedo_color = gear_tint if is_default_outfit else gear_tint.lerp(jacket_col, 0.5)
						mat.roughness = 0.82
						mat.metallic = 0.08
					elif sname.contains("shoe") or sname.contains("boot") or s == 2:
						mat.albedo_color = Color(0.92, 0.92, 0.92) if (is_default_outfit and has_tex) else (Color.WHITE.lerp(boots_col, 0.70) if has_tex else boots_col)
						mat.roughness = 0.56
						mat.metallic = 0.06
					elif sname.contains("pant") or sname.contains("leg") or s == 1:
						mat.albedo_color = Color.WHITE if (is_default_outfit and has_tex) else (Color.WHITE.lerp(pants_col, 0.65) if has_tex else pants_col)
						mat.roughness = 0.88
						mat.metallic = 0.0
					else:
						mat.albedo_color = Color.WHITE if (is_default_outfit and has_tex) else (Color.WHITE.lerp(jacket_col, 0.65) if has_tex else jacket_col)
						mat.roughness = rough
						mat.metallic = 0.02
					mi.set_surface_override_material(s, mat)
		for c in cur.get_children():
			stack.append(c)


func _rebuild_accessories(cfg: Dictionary, char_meta: Dictionary = {}) -> void:
	for n in _accessory_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_accessory_nodes.clear()
	if _skeleton == null:
		return

	var head_id := str(cfg.get("head", "none"))
	var face_id := str(cfg.get("face", "none"))
	var back_id := str(cfg.get("back", "none"))
	var vest_id := str(cfg.get("vest", "none"))

	if head_id != "none" or face_id != "none":
		var head_bone := _find_bone_name(["Head", "Neck"])
		if not head_bone.is_empty():
			var att := _attach_to_bone(head_bone, "HeadCosmetics")
			if head_id != "none":
				_build_head_accessory(att, head_id)
			if face_id != "none":
				_build_face_accessory(att, face_id)

	var sig := str(char_meta.get("signature_gear", ""))
	if back_id != "none" or vest_id != "none":
		var chest_bone := _find_bone_name(["Chest", "UpperChest", "Spine"])
		if not chest_bone.is_empty():
			var att2 := _attach_to_bone(chest_bone, "TorsoCosmetics")
			if back_id != "none":
				_build_back_accessory(att2, back_id)
			if vest_id != "none":
				_build_vest_accessory(att2, vest_id)
	# Base tactical belts, holsters, and signature gear are modeled directly in the operator GLBs;
	# omit raw Hip/Chest BoxMesh slabs that previously caused green rectangular waist artifacts.
	var _unused_sig := sig


func _build_signature_gear(att: BoneAttachment3D, sig: String, col: Color) -> void:
	match sig:
		"breacher_pads":
			_add_acc_box(att, Vector3(0.08, 0.09, 0.11), Vector3(-0.21, 0.12, 0.0), col, 0.2, 0.72)
			_add_acc_box(att, Vector3(0.08, 0.09, 0.11), Vector3(0.21, 0.12, 0.0), col, 0.2, 0.72)
		"recon_comms":
			_add_acc_box(att, Vector3(0.05, 0.11, 0.04), Vector3(0.12, 0.14, -0.10), col, 0.35, 0.55)
			_add_acc_box(att, Vector3(0.015, 0.18, 0.015), Vector3(0.13, 0.26, -0.11), Color(0.14, 0.15, 0.17), 0.6, 0.35)
		"heavy_pauldrons":
			_add_acc_box(att, Vector3(0.10, 0.11, 0.14), Vector3(-0.22, 0.12, 0.0), col, 0.25, 0.70)
			_add_acc_box(att, Vector3(0.10, 0.11, 0.14), Vector3(0.22, 0.12, 0.0), col, 0.25, 0.70)
		"stealth_rig":
			_add_acc_box(att, Vector3(0.18, 0.07, 0.05), Vector3(0.0, 0.04, 0.14), col.darkened(0.2), 0.2, 0.78)
		"ranger_kit":
			_add_acc_box(att, Vector3(0.07, 0.10, 0.06), Vector3(-0.15, 0.06, 0.12), col, 0.18, 0.75)


func _find_bone_name(candidates: Array[String]) -> String:
	for b in candidates:
		if _skeleton.find_bone(b) != -1:
			return b
	return ""


func _attach_to_bone(bone_name: String, node_name: String) -> BoneAttachment3D:
	var att := BoneAttachment3D.new()
	att.name = node_name
	att.bone_name = bone_name
	_skeleton.add_child(att)
	_accessory_nodes.append(att)
	return att


func _add_acc_box(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, met: float = 0.25, rough: float = 0.55) -> void:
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


func _build_head_accessory(att: BoneAttachment3D, head_id: String) -> void:
	match head_id:
		"helmet_tactical":
			_add_acc_box(att, Vector3(0.24, 0.16, 0.26), Vector3(0, 0.14, 0.0), Color(0.22, 0.25, 0.22), 0.3, 0.5)
			_add_acc_box(att, Vector3(0.08, 0.05, 0.05), Vector3(0, 0.17, 0.14), Color(0.14, 0.15, 0.17), 0.6, 0.4)
		"cap_operator":
			_add_acc_box(att, Vector3(0.21, 0.10, 0.22), Vector3(0, 0.14, 0.0), Color(0.34, 0.30, 0.24), 0.0, 0.85)
			_add_acc_box(att, Vector3(0.19, 0.025, 0.12), Vector3(0, 0.11, 0.14), Color(0.28, 0.24, 0.19), 0.0, 0.85)
		"helmet_heavy":
			_add_acc_box(att, Vector3(0.26, 0.19, 0.28), Vector3(0, 0.13, 0.0), Color(0.15, 0.17, 0.20), 0.45, 0.4)
			_add_acc_box(att, Vector3(0.22, 0.08, 0.04), Vector3(0, 0.09, 0.14), Color(0.12, 0.28, 0.36), 0.5, 0.15)


func _build_face_accessory(att: BoneAttachment3D, face_id: String) -> void:
	match face_id:
		"glasses_tactical":
			_add_acc_box(att, Vector3(0.18, 0.045, 0.04), Vector3(0, 0.07, 0.125), Color(0.10, 0.20, 0.28), 0.4, 0.15)
		"mask_stealth":
			_add_acc_box(att, Vector3(0.16, 0.09, 0.07), Vector3(0, 0.01, 0.115), Color(0.14, 0.15, 0.17), 0.1, 0.75)
		"goggles_nvg":
			_add_acc_box(att, Vector3(0.20, 0.06, 0.06), Vector3(0, 0.08, 0.125), Color(0.16, 0.38, 0.30), 0.5, 0.2)


func _build_back_accessory(att: BoneAttachment3D, back_id: String) -> void:
	match back_id:
		"pack_assault":
			_add_acc_box(att, Vector3(0.24, 0.34, 0.12), Vector3(0.0, 0.05, -0.20), Color(0.22, 0.25, 0.19), 0.12, 0.78)
			_add_acc_box(att, Vector3(0.18, 0.14, 0.05), Vector3(0.0, -0.04, -0.27), Color(0.17, 0.19, 0.15), 0.12, 0.80)
			_add_acc_box(att, Vector3(0.20, 0.05, 0.10), Vector3(0.0, 0.23, -0.20), Color(0.18, 0.20, 0.16), 0.15, 0.75)
		"pack_comms":
			_add_acc_box(att, Vector3(0.22, 0.28, 0.11), Vector3(0.0, 0.05, -0.20), Color(0.16, 0.18, 0.21), 0.35, 0.55)
			_add_acc_box(att, Vector3(0.08, 0.18, 0.06), Vector3(-0.06, 0.08, -0.27), Color(0.12, 0.13, 0.15), 0.50, 0.45)
			_add_acc_box(att, Vector3(0.016, 0.38, 0.016), Vector3(0.08, 0.32, -0.22), Color(0.10, 0.11, 0.12), 0.75, 0.30)


func _build_vest_accessory(att: BoneAttachment3D, vest_id: String) -> void:
	match vest_id:
		"vest_plate":
			# Front & rear ballistic plates + shoulder straps + triple mag pouches
			_add_acc_box(att, Vector3(0.24, 0.26, 0.036), Vector3(0.0, 0.05, 0.145), Color(0.20, 0.23, 0.18), 0.16, 0.74)
			_add_acc_box(att, Vector3(0.24, 0.26, 0.036), Vector3(0.0, 0.06, -0.125), Color(0.20, 0.23, 0.18), 0.16, 0.74)
			_add_acc_box(att, Vector3(0.05, 0.03, 0.26), Vector3(-0.095, 0.19, 0.01), Color(0.16, 0.18, 0.15), 0.14, 0.78)
			_add_acc_box(att, Vector3(0.05, 0.03, 0.26), Vector3(0.095, 0.19, 0.01), Color(0.16, 0.18, 0.15), 0.14, 0.78)
			for px_off: float in [-0.072, 0.0, 0.072]:
				_add_acc_box(att, Vector3(0.054, 0.105, 0.032), Vector3(px_off, -0.02, 0.172), Color(0.15, 0.17, 0.14), 0.12, 0.80)
		"vest_light":
			# Low-profile chest rig + dual mag pouches
			_add_acc_box(att, Vector3(0.24, 0.14, 0.032), Vector3(0.0, 0.01, 0.145), Color(0.24, 0.22, 0.18), 0.14, 0.78)
			_add_acc_box(att, Vector3(0.06, 0.09, 0.028), Vector3(-0.07, 0.00, 0.168), Color(0.19, 0.17, 0.14), 0.12, 0.82)
			_add_acc_box(att, Vector3(0.06, 0.09, 0.028), Vector3(0.07, 0.00, 0.168), Color(0.19, 0.17, 0.14), 0.12, 0.82)


func _setup_animation_tree() -> void:
	if _anim_player == null or _anim_player.get_animation_list().is_empty():
		return

	_anim_tree = AnimationTree.new()
	_anim_tree.name = "AnimationTree"
	_model_root.add_child(_anim_tree)
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)

	var sm := AnimationNodeStateMachine.new()
	var loco_bs := AnimationNodeBlendSpace1D.new()
	loco_bs.min_space = 0.0
	loco_bs.max_space = 1.0
	_add_bs_point(loco_bs, "Idle", 0.0)
	_add_bs_point(loco_bs, "Walk", 0.35)
	_add_bs_point(loco_bs, "Jog_Fwd", 0.7)
	_add_bs_point(loco_bs, "Sprint", 1.0)
	sm.add_node("Locomotion", loco_bs)

	_add_anim_node(sm, "JumpStart", "Jump_Start")
	_add_anim_node(sm, "Fall", "Jump")
	_add_anim_node(sm, "Land", "Jump_Land")
	_add_anim_node(sm, "Death", "Death01")

	sm.add_transition("Start", "Locomotion", _auto_xfade(0.08))
	sm.add_transition("Locomotion", "JumpStart", _xfade(0.06))
	sm.add_transition("JumpStart", "Fall", _auto_xfade(0.08))
	sm.add_transition("Fall", "Land", _xfade(0.06))
	sm.add_transition("Land", "Locomotion", _xfade(0.08))
	sm.add_transition("Locomotion", "Death", _xfade(0.1))

	var bt := AnimationNodeBlendTree.new()
	bt.add_node("BaseSM", sm, Vector2(-420, 0))

	var aim_anim := AnimationNodeAnimation.new()
	aim_anim.animation = "Pistol_Aim_Neutral" if _anim_player.has_animation("Pistol_Aim_Neutral") else "Idle"
	bt.add_node("AimAnim", aim_anim, Vector2(-420, 180))

	var aim_blend := AnimationNodeBlend2.new()
	aim_blend.filter_enabled = true
	_apply_upper_body_filter(aim_blend)
	bt.add_node("AimBlend", aim_blend, Vector2(-180, 60))

	var shoot_anim := AnimationNodeAnimation.new()
	shoot_anim.animation = "Pistol_Shoot" if _anim_player.has_animation("Pistol_Shoot") else "Idle"
	bt.add_node("ShootAnim", shoot_anim, Vector2(-180, 240))

	var shoot_oneshot := AnimationNodeOneShot.new()
	shoot_oneshot.fadein_time = 0.04
	shoot_oneshot.fadeout_time = 0.12
	shoot_oneshot.filter_enabled = true
	_apply_upper_body_filter(shoot_oneshot)
	bt.add_node("ShootOneShot", shoot_oneshot, Vector2(60, 100))

	var reload_anim := AnimationNodeAnimation.new()
	reload_anim.animation = "Pistol_Reload" if _anim_player.has_animation("Pistol_Reload") else "Idle"
	bt.add_node("ReloadAnim", reload_anim, Vector2(60, 280))

	var reload_oneshot := AnimationNodeOneShot.new()
	reload_oneshot.fadein_time = 0.08
	reload_oneshot.fadeout_time = 0.15
	reload_oneshot.filter_enabled = true
	_apply_upper_body_filter(reload_oneshot)
	bt.add_node("ReloadOneShot", reload_oneshot, Vector2(300, 100))

	bt.connect_node("AimBlend", 0, "BaseSM")
	bt.connect_node("AimBlend", 1, "AimAnim")
	bt.connect_node("ShootOneShot", 0, "AimBlend")
	bt.connect_node("ShootOneShot", 1, "ShootAnim")
	bt.connect_node("ReloadOneShot", 0, "ShootOneShot")
	bt.connect_node("ReloadOneShot", 1, "ReloadAnim")
	bt.connect_node("output", 0, "ReloadOneShot")

	_anim_tree.tree_root = bt
	_anim_tree.active = true
	_anim_tree.mixer_applied.connect(_apply_posture_to_skeleton)
	_state_machine = _anim_tree.get("parameters/BaseSM/playback") as AnimationNodeStateMachinePlayback


func _apply_upper_body_filter(node: AnimationNode) -> void:
	if _skeleton == null or _model_root == null:
		return
	var skel_path := String(_model_root.get_path_to(_skeleton))
	for bname: String in UPPER_BODY_BONES:
		node.set_filter_path(NodePath("%s:%s" % [skel_path, bname]), true)


func _apply_posture_to_skeleton() -> void:
	if _skeleton == null or _is_dead:
		return
	# Spine has no track in humanoid_combat_anims.res; reset every frame so posture offsets never accumulate.
	if _bone_indices.has("Spine"):
		_skeleton.set_bone_pose_rotation(_bone_indices["Spine"], Quaternion.IDENTITY)

	if _crouch_weight > 0.01:
		var cw := _crouch_weight
		if _bone_indices.has("Hips"):
			var hi: int = _bone_indices["Hips"]
			var hpos := _skeleton.get_bone_pose_position(hi)
			hpos.y -= 0.33 * cw
			_skeleton.set_bone_pose_position(hi, hpos)
		_rotate_bone_skel_axis("Spine", Vector3.RIGHT, 0.20 * cw)
		_rotate_bone_skel_axis("LeftUpperLeg", Vector3.RIGHT, -0.90 * cw)
		_rotate_bone_skel_axis("RightUpperLeg", Vector3.RIGHT, -0.90 * cw)
		_rotate_bone_skel_axis("LeftLowerLeg", Vector3.RIGHT, 1.55 * cw)
		_rotate_bone_skel_axis("RightLowerLeg", Vector3.RIGHT, 1.55 * cw)
		_rotate_bone_skel_axis("LeftFoot", Vector3.RIGHT, -0.65 * cw)
		_rotate_bone_skel_axis("RightFoot", Vector3.RIGHT, -0.65 * cw)
	if _prone_weight > 0.01:
		var pw := _prone_weight
		# Neutralize standing Idle/Aim torso yaw & T-pose/limb asymmetries by slerping toward rest pose.
		for bname: String in PRONE_BONES:
			if _bone_indices.has(bname):
				var bi: int = _bone_indices[bname]
				var rest_q := _skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()
				var cur_q := _skeleton.get_bone_pose_rotation(bi)
				_skeleton.set_bone_pose_rotation(bi, cur_q.slerp(rest_q, pw))

		var cr := _crawl_speed_ratio
		var ca := cr * pw
		var s := sin(_crawl_phase)
		var c := cos(_crawl_phase)
		# Keep Vector3.UP rotations at zero on torso while prone (UP becomes roll axis when lying flat).
		_rotate_bone_skel_axis("Hips", Vector3.FORWARD, s * 0.035 * ca)
		_rotate_bone_skel_axis("Spine", Vector3.RIGHT, -0.08 * pw)
		_rotate_bone_skel_axis("Spine", Vector3.FORWARD, -s * 0.03 * ca)
		_rotate_bone_skel_axis("UpperChest", Vector3.RIGHT, -0.12 * pw)
		_rotate_bone_skel_axis("UpperChest", Vector3.FORWARD, s * 0.04 * ca)
		_rotate_bone_skel_axis("Neck", Vector3.RIGHT, -0.14 * pw)
		_rotate_bone_skel_axis("Head", Vector3.RIGHT, -0.30 * pw)

		# In T-pose rest, LeftUpperArm points +X and RightUpperArm points -X.
		# 1. Rotate around Vector3.FORWARD (-Z) to swing arms from sideways (+-X) FORWARD toward +Y (headward).
		# 2. Rotate around Vector3.RIGHT (+X) to pitch those forward-pointing arms DOWNWARD toward +Z (the ground).
		var l_reach := s * cr
		var r_reach := -s * cr
		_rotate_bone_skel_axis("LeftShoulder", Vector3.FORWARD, (-0.18 - l_reach * 0.12) * pw)
		_rotate_bone_skel_axis("LeftUpperArm", Vector3.FORWARD, (-0.94 - l_reach * 0.36) * pw)
		_rotate_bone_skel_axis("LeftUpperArm", Vector3.RIGHT, (0.42 + maxf(0.0, l_reach) * 0.12) * pw)
		_rotate_bone_skel_axis("LeftLowerArm", Vector3.FORWARD, (-0.70 + l_reach * 0.35) * pw)
		_rotate_bone_skel_axis("LeftLowerArm", Vector3.RIGHT, (0.22) * pw)

		_rotate_bone_skel_axis("RightShoulder", Vector3.FORWARD, (0.18 + r_reach * 0.12) * pw)
		_rotate_bone_skel_axis("RightUpperArm", Vector3.FORWARD, (0.94 + r_reach * 0.36) * pw)
		_rotate_bone_skel_axis("RightUpperArm", Vector3.RIGHT, (0.42 + maxf(0.0, r_reach) * 0.12) * pw)
		_rotate_bone_skel_axis("RightLowerArm", Vector3.FORWARD, (0.70 - r_reach * 0.35) * pw)
		_rotate_bone_skel_axis("RightLowerArm", Vector3.RIGHT, (0.22) * pw)

		# Ground-contact contralateral knee-drive (low hip splay along ground, shins & boots above floor)
		var r_drive := maxf(0.0, s) * cr
		var l_drive := maxf(0.0, -s) * cr
		_rotate_bone_skel_axis("RightUpperLeg", Vector3.FORWARD, (0.08 + r_drive * 0.24) * pw)
		_rotate_bone_skel_axis("RightUpperLeg", Vector3.RIGHT, (-r_drive * 0.22) * pw)
		_rotate_bone_skel_axis("RightLowerLeg", Vector3.RIGHT, (-0.06 + r_drive * 0.24) * pw)
		_rotate_bone_skel_axis("RightFoot", Vector3.RIGHT, 0.30 * pw)
		_rotate_bone_skel_axis("LeftUpperLeg", Vector3.FORWARD, (-0.08 - l_drive * 0.24) * pw)
		_rotate_bone_skel_axis("LeftUpperLeg", Vector3.RIGHT, (-l_drive * 0.22) * pw)
		_rotate_bone_skel_axis("LeftLowerLeg", Vector3.RIGHT, (-0.06 + l_drive * 0.24) * pw)
		_rotate_bone_skel_axis("LeftFoot", Vector3.RIGHT, 0.30 * pw)
	if _heal_weight > 0.01:
		var hw := _heal_weight
		_rotate_bone_skel_axis("LeftUpperArm", Vector3.RIGHT, -0.65 * hw)
		_rotate_bone_skel_axis("RightUpperArm", Vector3.RIGHT, -0.65 * hw)
		_rotate_bone_skel_axis("LeftUpperArm", Vector3.UP, -0.45 * hw)
		_rotate_bone_skel_axis("RightUpperArm", Vector3.UP, 0.45 * hw)
	_align_support_hand()


func set_weapon_id(wid: String) -> void:
	_active_weapon_id = wid


func set_sprint_state(sprinting: bool) -> void:
	_is_sprinting = sprinting


func set_reload_state(reloading: bool) -> void:
	_is_reloading_anim = reloading


func _align_support_hand() -> void:
	if _skeleton == null or weapon_socket == null or _is_dead or _heal_weight > 0.1 or _sprint_tilt > 0.35 or _reload_tilt > 0.35 or _prone_weight > 0.35 or _aim_blend < 0.05:
		return
	var wspec := WeaponGripRegistryScript.get_weapon_spec(_active_weapon_id)
	if not bool(wspec.get("two_handed", true)):
		return
	if not _bone_indices.has("LeftUpperArm") or not _bone_indices.has("LeftHand"):
		return
	var support_world := weapon_socket.to_global(wspec.get("support_offset", Vector3(0.0, 0.02, -0.30)) as Vector3)
	var hand_idx: int = _bone_indices["LeftHand"]
	var upper_idx: int = _bone_indices["LeftUpperArm"]
	var hand_world := _skeleton.to_global(_skeleton.get_bone_global_pose(hand_idx).origin)
	var upper_world := _skeleton.to_global(_skeleton.get_bone_global_pose(upper_idx).origin)
	var cur_dir := (hand_world - upper_world).normalized()
	var tgt_dir := (support_world - upper_world).normalized()
	if cur_dir.length_squared() < 0.01 or tgt_dir.length_squared() < 0.01:
		return
	var dot_val := clampf(cur_dir.dot(tgt_dir), -1.0, 1.0)
	var ang := acos(dot_val) * _aim_blend * (1.0 - maxf(_sprint_tilt, _reload_tilt)) * 0.78
	if ang > 0.02 and ang < 1.25:
		var world_axis := cur_dir.cross(tgt_dir)
		if world_axis.length_squared() > 0.0001:
			var skel_axis := (_skeleton.global_transform.basis.inverse() * world_axis.normalized()).normalized()
			_rotate_bone_skel_axis("LeftUpperArm", skel_axis, ang)


func _rotate_bone_skel_axis(bname: String, skel_axis: Vector3, angle: float) -> void:
	if not _bone_indices.has(bname):
		return
	var idx: int = _bone_indices[bname]
	var gp := _skeleton.get_bone_global_pose(idx)
	var local_axis := (gp.basis.inverse() * skel_axis).normalized()
	var q := _skeleton.get_bone_pose_rotation(idx)
	_skeleton.set_bone_pose_rotation(idx, q * Quaternion(local_axis, angle))


func update_locomotion(delta: float, horiz_speed: float, max_speed: float, on_floor: bool, vertical_vel: float, is_aiming: bool, crawl_dir_sign: float = 1.0) -> void:
	if _anim_tree == null or _state_machine == null or _is_dead:
		return

	_move_bob_amount = clampf(horiz_speed / maxf(0.1, max_speed), 0.0, 1.0)
	var is_prone_pose := _posture == 2 or _prone_weight > 0.35
	if is_prone_pose:
		_locomotion_blend = lerpf(_locomotion_blend, 0.0, clampf(14.0 * delta, 0.0, 1.0))
		_crawl_speed_ratio = lerpf(_crawl_speed_ratio, clampf(horiz_speed / 2.2, 0.0, 1.0), clampf(10.0 * delta, 0.0, 1.0))
		_crawl_dir_sign = lerpf(_crawl_dir_sign, clampf(crawl_dir_sign, -1.0, 1.0), clampf(12.0 * delta, 0.0, 1.0))
		if horiz_speed > 0.12:
			_crawl_phase = fmod(_crawl_phase + delta * (2.6 + horiz_speed * 2.8) * _crawl_dir_sign, TAU)
	else:
		_crawl_speed_ratio = lerpf(_crawl_speed_ratio, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		_locomotion_blend = lerpf(_locomotion_blend, _move_bob_amount, clampf(move_blend_speed * delta, 0.0, 1.0))
	_anim_tree.set("parameters/BaseSM/Locomotion/blend_position", _locomotion_blend)

	_aim_blend = lerpf(_aim_blend, 0.0 if is_prone_pose else (1.0 if is_aiming else 0.0), clampf(14.0 * delta, 0.0, 1.0))
	_anim_tree.set("parameters/AimBlend/blend_amount", _aim_blend)

	var current := _state_machine.get_current_node()
	if not on_floor:
		if vertical_vel > 1.0 and current != "JumpStart" and current != "Fall":
			_state_machine.travel("JumpStart")
		elif vertical_vel <= 1.0 and current != "Fall":
			_state_machine.travel("Fall")
	else:
		if current == "Fall" or current == "JumpStart":
			if horiz_speed > 0.6:
				_state_machine.travel("Locomotion")
			else:
				_state_machine.travel("Land")
		elif current == "Land":
			if horiz_speed > 0.6 or not _state_machine.is_playing():
				_state_machine.travel("Locomotion")
		elif current != "Locomotion":
			_state_machine.travel("Locomotion")


func play_shoot(kick: float = 0.045) -> void:
	_recoil_kick = clampf(kick, 0.02, 0.12)
	if _anim_tree != null and not _is_dead:
		_anim_tree.set("parameters/ShootOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func play_reload() -> void:
	if _anim_tree != null and not _is_dead:
		_anim_tree.set("parameters/ReloadOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func play_death() -> void:
	_is_dead = true
	if _state_machine != null:
		_state_machine.travel("Death")


func reset_alive() -> void:
	_is_dead = false
	_posture = 0
	_crouch_weight = 0.0
	_prone_weight = 0.0
	_crawl_phase = 0.0
	_crawl_speed_ratio = 0.0
	_crawl_dir_sign = 1.0
	_is_healing = false
	_heal_weight = 0.0
	_locomotion_blend = 0.0
	_aim_blend = 0.0
	visible = true
	if _model_root != null:
		_model_root.position.y = 0.0
		_model_root.rotation.x = 0.0
	if _anim_tree != null:
		_anim_tree.set("parameters/BaseSM/Locomotion/blend_position", 0.0)
	if _state_machine != null:
		_state_machine.start("Locomotion")
	if _anim_tree != null:
		_anim_tree.advance(0.0)
	if _skeleton != null and _bone_indices.has("Spine"):
		_skeleton.set_bone_pose_rotation(_bone_indices["Spine"], Quaternion.IDENTITY)
	if _model_root != null:
		_model_root.visible = true
		_model_root.position = Vector3.ZERO
		_model_root.rotation.x = 0.0
	if _state_machine != null:
		_state_machine.start("Locomotion")


func _add_bs_point(bs: AnimationNodeBlendSpace1D, anim_name: String, pos: float) -> void:
	if _anim_player.has_animation(anim_name):
		var node := AnimationNodeAnimation.new()
		node.animation = anim_name
		bs.add_blend_point(node, pos)


func _add_anim_node(sm: AnimationNodeStateMachine, node_name: String, anim_name: String) -> void:
	var node := AnimationNodeAnimation.new()
	node.animation = anim_name if _anim_player.has_animation(anim_name) else "Idle"
	sm.add_node(node_name, node)


func _xfade(time: float) -> AnimationNodeStateMachineTransition:
	var tr := AnimationNodeStateMachineTransition.new()
	tr.xfade_time = time
	return tr


func _auto_xfade(time: float) -> AnimationNodeStateMachineTransition:
	var tr := AnimationNodeStateMachineTransition.new()
	tr.xfade_time = time
	tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	return tr


func _find_type(node: Node, type_name: String) -> Node:
	if node.is_class(type_name):
		return node
	for c in node.get_children():
		var found := _find_type(c, type_name)
		if found != null:
			return found
	return null
