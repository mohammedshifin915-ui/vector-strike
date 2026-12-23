class_name CharacterVisual
extends Node3D
## Drives the rigged humanoid Skeleton3D, AnimationTree, and RightHand weapon socket.

const COMBAT_ANIMS_PATH := "res://assets/animations/humanoid_combat_anims.res"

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
var _is_dead: bool = false
var _posture: int = 0


func set_posture(posture: int) -> void:
	_posture = clampi(posture, 0, 2)


func _ready() -> void:
	if model_scene != null:
		_setup_character(model_scene)


func _process(delta: float) -> void:
	if _model_root != null and not _is_dead:
		var target_y := 0.0
		var target_rx := 0.0
		if _posture == 1:
			target_y = -0.42
			target_rx = -0.18
		elif _posture == 2:
			target_y = 0.24
			target_rx = -1.38
		var t := clampf(12.0 * delta, 0.0, 1.0)
		_model_root.position.y = lerpf(_model_root.position.y, target_y, t)
		_model_root.rotation.x = lerpf(_model_root.rotation.x, target_rx, t)

	if weapon_socket != null and _hand_anchor != null and not _is_dead and is_inside_tree():
		# Follow hand bone position while keeping weapon orientation aligned to VisualRoot (-Z forward, +Y up).
		weapon_socket.global_position = _hand_anchor.global_position
		weapon_socket.rotation = Vector3.ZERO


func _setup_character(scene: PackedScene) -> void:
	_model_root = scene.instantiate() as Node3D
	if _model_root == null:
		return
	# Quaternius GLBs face +Z; rotate 180 deg so character faces -Z (Godot forward).
	_model_root.rotation.y = PI
	add_child(_model_root)

	_skeleton = _find_type(_model_root, "Skeleton3D") as Skeleton3D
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


func _setup_weapon_socket() -> void:
	weapon_socket = Marker3D.new()
	weapon_socket.name = "WeaponSocket"
	add_child(weapon_socket)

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
	_add_anim_node(sm, "Aim", "Pistol_Aim_Neutral")
	_add_anim_node(sm, "Shoot", "Pistol_Shoot")
	_add_anim_node(sm, "Reload", "Pistol_Reload")
	_add_anim_node(sm, "Death", "Death01")

	sm.add_transition("Start", "Locomotion", _auto_xfade(0.1))
	sm.add_transition("Locomotion", "JumpStart", _xfade(0.08))
	sm.add_transition("JumpStart", "Fall", _auto_xfade(0.1))
	sm.add_transition("Fall", "Land", _xfade(0.08))
	sm.add_transition("Land", "Locomotion", _auto_xfade(0.15))
	sm.add_transition("Locomotion", "Aim", _xfade(0.12))
	sm.add_transition("Aim", "Locomotion", _xfade(0.15))
	sm.add_transition("Aim", "Shoot", _xfade(0.05))
	sm.add_transition("Shoot", "Aim", _auto_xfade(0.08))
	sm.add_transition("Locomotion", "Shoot", _xfade(0.05))
	sm.add_transition("Shoot", "Locomotion", _auto_xfade(0.12))
	sm.add_transition("Locomotion", "Reload", _xfade(0.1))
	sm.add_transition("Reload", "Locomotion", _auto_xfade(0.15))

	_anim_tree.tree_root = sm
	_anim_tree.active = true
	_state_machine = _anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback


func update_locomotion(delta: float, horiz_speed: float, max_speed: float, on_floor: bool, vertical_vel: float, is_aiming: bool) -> void:
	if _anim_tree == null or _state_machine == null or _is_dead:
		return

	var target_blend := clampf(horiz_speed / maxf(0.1, max_speed), 0.0, 1.0)
	_locomotion_blend = lerpf(_locomotion_blend, target_blend, clampf(move_blend_speed * delta, 0.0, 1.0))
	_anim_tree.set("parameters/Locomotion/blend_position", _locomotion_blend)

	var current := _state_machine.get_current_node()
	if not on_floor:
		if vertical_vel > 1.0 and current != "JumpStart" and current != "Fall":
			_state_machine.travel("JumpStart")
		elif vertical_vel <= 1.0 and current != "Fall":
			_state_machine.travel("Fall")
	else:
		if current == "Fall" or current == "JumpStart":
			_state_machine.travel("Land")
		elif current in ["Locomotion", "Aim"]:
			if is_aiming and horiz_speed < 1.0:
				if current != "Aim":
					_state_machine.travel("Aim")
			elif current != "Locomotion":
				_state_machine.travel("Locomotion")


func play_shoot() -> void:
	if _state_machine != null and not _is_dead:
		_state_machine.travel("Shoot")


func play_reload() -> void:
	if _state_machine != null and not _is_dead:
		_state_machine.travel("Reload")


func play_death() -> void:
	_is_dead = true
	if _state_machine != null:
		_state_machine.travel("Death")


func reset_alive() -> void:
	_is_dead = false
	visible = true
	if _model_root != null:
		_model_root.visible = true
		_model_root.position = Vector3.ZERO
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
