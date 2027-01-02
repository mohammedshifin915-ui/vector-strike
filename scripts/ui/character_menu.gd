extends Control
## Main Menu Character Selection & Customization screen with rotatable 3D preview.

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const CharacterRegistryScript := preload("res://scripts/characters/character_registry.gd")
const CosmeticRegistryScript := preload("res://scripts/characters/cosmetic_registry.gd")
const CharacterVisualScript := preload("res://scripts/player/character_visual.gd")

@onready var _viewport_container: SubViewportContainer = $RootPanel/VBox/BodyRow/PreviewPanel/VBox/ViewportContainer
@onready var _subviewport: SubViewport = $RootPanel/VBox/BodyRow/PreviewPanel/VBox/ViewportContainer/SubViewport
@onready var _char_buttons_row: GridContainer = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/CharButtonsRow
@onready var _bio_label: Label = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/BioLabel
@onready var _outfit_option: OptionButton = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/CosmeticGrid/OutfitOption
@onready var _head_option: OptionButton = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/CosmeticGrid/HeadOption
@onready var _face_option: OptionButton = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/CosmeticGrid/FaceOption
@onready var _back_option: OptionButton = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/CosmeticGrid/BackOption
@onready var _vest_option: OptionButton = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/CosmeticGrid/VestOption
@onready var _equipped_label: Label = $RootPanel/VBox/BodyRow/ControlsPanel/VBox/EquippedLabel
@onready var _back_button: Button = $RootPanel/VBox/FooterRow/BackButton
@onready var _save_button: Button = $RootPanel/VBox/FooterRow/SaveButton

var _draft_loadout: Dictionary = {}
var _char_buttons: Dictionary = {}
var _preview_visual: CharacterVisual
var _dragging: bool = false
var _target_preview_yaw: float = PI * 0.85


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	_draft_loadout = PlayerManager.get_character_loadout()
	_setup_preview_stage()
	_populate_character_buttons()
	_populate_cosmetic_options()
	_sync_ui_from_draft()

	_viewport_container.gui_input.connect(_on_preview_gui_input)
	_outfit_option.item_selected.connect(_on_cosmetic_changed)
	_head_option.item_selected.connect(_on_cosmetic_changed)
	_face_option.item_selected.connect(_on_cosmetic_changed)
	_back_option.item_selected.connect(_on_cosmetic_changed)
	_vest_option.item_selected.connect(_on_cosmetic_changed)
	_back_button.pressed.connect(_on_back_pressed)
	_save_button.pressed.connect(_on_save_pressed)
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _setup_preview_stage() -> void:
	if _subviewport == null or GameStateManager.is_dedicated_server:
		return
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.058, 0.078)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.14, 0.07, 0.09)
	env.fog_density = 0.035
	env_node.environment = env
	_subviewport.add_child(env_node)

	# 3-point armory showcase lighting (key, cool steel fill, crimson rim)
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38, 32, 0)
	key_light.light_energy = 1.35
	key_light.light_color = Color(0.98, 0.96, 0.94)
	_subviewport.add_child(key_light)

	var fill_light := OmniLight3D.new()
	fill_light.position = Vector3(-2.2, 1.8, 1.8)
	fill_light.light_color = Color(0.45, 0.68, 0.92)
	fill_light.light_energy = 0.95
	fill_light.omni_range = 7.0
	_subviewport.add_child(fill_light)

	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(1.6, 1.9, -1.6)
	rim_light.light_color = Color(0.92, 0.22, 0.24)
	rim_light.light_energy = 1.4
	rim_light.omni_range = 6.5
	_subviewport.add_child(rim_light)

	# Industrial armory background wall, pillars & crimson accent strip
	var armory_mat := StandardMaterial3D.new()
	armory_mat.albedo_color = Color(0.08, 0.10, 0.13)
	armory_mat.metallic = 0.55
	armory_mat.roughness = 0.48

	var back_wall := MeshInstance3D.new()
	var wall_box := BoxMesh.new()
	wall_box.size = Vector3(6.5, 4.0, 0.2)
	back_wall.mesh = wall_box
	back_wall.position = Vector3(0.0, 1.6, -2.1)
	back_wall.material_override = armory_mat
	_subviewport.add_child(back_wall)

	for px_pos: float in [-1.75, 1.75]:
		var pillar := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.32, 4.0, 0.42)
		pillar.mesh = pbox
		pillar.position = Vector3(px_pos, 1.6, -1.85)
		pillar.material_override = armory_mat
		_subviewport.add_child(pillar)

	var strip := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(2.8, 0.045, 0.05)
	strip.mesh = sbox
	strip.position = Vector3(0.0, 2.25, -1.96)
	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = Color(0.9, 0.18, 0.20)
	strip_mat.emission_enabled = true
	strip_mat.emission = Color(0.92, 0.16, 0.20)
	strip_mat.emission_energy_multiplier = 1.6
	strip.material_override = strip_mat
	_subviewport.add_child(strip)

	# Multi-tier presentation pedestal + glowing crimson ring
	var ped := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.92
	cyl.bottom_radius = 1.06
	cyl.height = 0.14
	ped.mesh = cyl
	ped.position = Vector3(0, -0.07, 0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.14, 0.17, 0.22)
	pmat.metallic = 0.52
	pmat.roughness = 0.42
	ped.material_override = pmat
	_subviewport.add_child(ped)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 0.94
	ring.mesh = torus
	ring.position = Vector3(0, 0.005, 0)
	ring.material_override = strip_mat
	_subviewport.add_child(ring)

	var cam := Camera3D.new()
	cam.fov = 42.0
	_subviewport.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.15, 2.85), Vector3(0, 0.92, 0), Vector3.UP)
	cam.current = true

	_preview_visual = CharacterVisualScript.new()
	var default_char := CharacterRegistryScript.get_character(str(_draft_loadout.get("character_id", "op_vanguard_m")))
	var mpath := str(default_char.get("model_path", "res://assets/characters/swat_operator.glb"))
	if ResourceLoader.exists(mpath):
		_preview_visual.model_scene = ResourceLoader.load(mpath) as PackedScene
	_target_preview_yaw = PI * 0.85
	_preview_visual.rotation.y = _target_preview_yaw
	_subviewport.add_child(_preview_visual)


func _process(delta: float) -> void:
	if _preview_visual != null and not _dragging and not GameStateManager.is_dedicated_server:
		_preview_visual.rotation.y = lerp_angle(_preview_visual.rotation.y, _target_preview_yaw, clampf(8.0 * delta, 0.0, 1.0))


func _populate_character_buttons() -> void:
	for c in _char_buttons_row.get_children():
		c.queue_free()
	_char_buttons.clear()
	for meta: Dictionary in CharacterRegistryScript.get_all_characters():
		var cid := str(meta["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 44)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s [%s]" % [str(meta["name"]), str(meta["gender"]).substr(0, 1)]
		btn.pressed.connect(select_character.bind(cid))
		_char_buttons_row.add_child(btn)
		_char_buttons[cid] = btn


func _populate_cosmetic_options() -> void:
	_outfit_option.clear()
	for o: Dictionary in CosmeticRegistryScript.get_all_outfits():
		var oid := str(o["id"])
		var unlocked := ProgressionManager.is_cosmetic_unlocked("outfit", oid)
		var label := str(o["name"]) if unlocked else "%s [LOCKED: %s]" % [str(o["name"]), ProgressionManager.get_unlock_requirement_text("outfit", oid)]
		var idx := _outfit_option.item_count
		_outfit_option.add_item(label, idx)
		_outfit_option.set_item_metadata(idx, oid)
		_outfit_option.set_item_disabled(idx, not unlocked)

	_fill_acc_option(_head_option, "head")
	_fill_acc_option(_face_option, "face")
	_fill_acc_option(_back_option, "back")
	_fill_acc_option(_vest_option, "vest")


func _fill_acc_option(opt: OptionButton, slot: String) -> void:
	opt.clear()
	for entry: Dictionary in CosmeticRegistryScript.get_accessories_for_slot(slot):
		var aid := str(entry["id"])
		var unlocked := ProgressionManager.is_cosmetic_unlocked(slot, aid)
		var label := str(entry["name"]) if unlocked else "%s [LOCKED: %s]" % [str(entry["name"]), ProgressionManager.get_unlock_requirement_text(slot, aid)]
		var idx := opt.item_count
		opt.add_item(label, idx)
		opt.set_item_metadata(idx, aid)
		opt.set_item_disabled(idx, not unlocked)


func select_character(char_id: String) -> void:
	if not CharacterRegistryScript.is_valid_character(char_id):
		return
	_draft_loadout["character_id"] = char_id
	var meta := CharacterRegistryScript.get_character(char_id)
	_draft_loadout["outfit_id"] = str(meta.get("default_outfit", "outfit_default"))
	_target_preview_yaw = PI * 0.85 + 0.18
	_sync_ui_from_draft()


func _select_option_by_meta(opt: OptionButton, id_val: String) -> void:
	for i in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == id_val:
			opt.select(i)
			return
	if opt.item_count > 0:
		opt.select(0)


func _sync_ui_from_draft() -> void:
	var cid := str(_draft_loadout.get("character_id", "op_vanguard_m"))
	var meta := CharacterRegistryScript.get_character(cid)
	_bio_label.text = "%s (%s) — %s" % [str(meta["name"]), str(meta["gender"]), str(meta["bio"])]

	for b_cid: String in _char_buttons.keys():
		var btn := _char_buttons[b_cid] as Button
		var is_sel := b_cid == cid
		btn.modulate = Color(1.0, 0.82, 0.32) if is_sel else Color.WHITE

	_select_option_by_meta(_outfit_option, str(_draft_loadout.get("outfit_id", "outfit_default")))
	_select_option_by_meta(_head_option, str(_draft_loadout.get("head", "none")))
	_select_option_by_meta(_face_option, str(_draft_loadout.get("face", "none")))
	_select_option_by_meta(_back_option, str(_draft_loadout.get("back", "none")))
	_select_option_by_meta(_vest_option, str(_draft_loadout.get("vest", "none")))

	_equipped_label.text = "EQUIPPED: %s | Outfit: %s | Head: %s | Face: %s | Back: %s | Vest: %s" % [
		str(meta["name"]),
		_outfit_option.get_item_text(_outfit_option.selected),
		_head_option.get_item_text(_head_option.selected),
		_face_option.get_item_text(_face_option.selected),
		_back_option.get_item_text(_back_option.selected),
		_vest_option.get_item_text(_vest_option.selected),
	]
	if _preview_visual != null:
		_preview_visual.apply_customization(_draft_loadout)


func _on_cosmetic_changed(_idx: int) -> void:
	_draft_loadout["outfit_id"] = str(_outfit_option.get_item_metadata(_outfit_option.selected))
	_draft_loadout["head"] = str(_head_option.get_item_metadata(_head_option.selected))
	_draft_loadout["face"] = str(_face_option.get_item_metadata(_face_option.selected))
	_draft_loadout["back"] = str(_back_option.get_item_metadata(_back_option.selected))
	_draft_loadout["vest"] = str(_vest_option.get_item_metadata(_vest_option.selected))
	_sync_ui_from_draft()


func rotate_preview(delta_rad: float) -> void:
	if _preview_visual != null:
		_preview_visual.rotation.y += delta_rad
		_target_preview_yaw = _preview_visual.rotation.y


func _on_preview_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventScreenTouch:
		_dragging = (event as InputEventScreenTouch).pressed
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and _dragging:
		rotate_preview(float(event.relative.x) * 0.012)


func _on_back_pressed() -> void:
	await SceneManager.change_scene(MAIN_MENU_SCENE)


func _on_save_pressed() -> void:
	PlayerManager.set_character_loadout(_draft_loadout, true)
	await SceneManager.change_scene(MAIN_MENU_SCENE)
