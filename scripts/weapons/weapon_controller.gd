class_name WeaponController
extends Node
## Modular weapon inventory, firing, reload, muzzle flash, and hit validation.

signal weapon_switched(weapon_data: WeaponData, mag_ammo: int, reserve_ammo: int)
signal ammo_changed(mag_ammo: int, reserve_ammo: int)
signal reload_started(duration: float)
signal reload_finished
signal shot_fired(hit_actor: bool)
signal shot_confirmed(hit_actor: bool, killed_actor: bool)

const IMPACT_SFX := preload("res://assets/audio/sfx_impact.wav")
const WeaponRegistryScript := preload("res://scripts/weapons/weapon_registry.gd")
const WeaponSkinRegistryScript := preload("res://scripts/weapons/weapon_skin_registry.gd")
const WeaponGripRegistryScript := preload("res://scripts/weapons/weapon_grip_registry.gd")
const MAX_SLOTS := 3

@export var weapon_loadout: Array[WeaponData] = []
@export var infinite_reserve: bool = false
@export var active_skin_id: String = "crimson"

var _current_index: int = 0
var _mag_ammo: Array[int] = []
var _reserve_ammo: Array[int] = []
var _fire_cooldown: float = 0.0
var _reload_timer: float = 0.0
var _is_reloading: bool = false

var _weapon_socket: Node3D
var _active_model: Node3D
var _muzzle_flash: MeshInstance3D
var _flash_timer: float = 0.0
var _last_hit_actor: bool = false
var _last_killed_actor: bool = false
var _kickback_offset: float = 0.0
var _base_model_offset: Vector3 = Vector3.ZERO


func _ready() -> void:
	_init_ammo()


func bind_socket(socket: Node3D) -> void:
	_weapon_socket = socket
	_equip_visual(_current_index)


func _process(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(0.0, _fire_cooldown - delta)

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _muzzle_flash != null:
			_muzzle_flash.visible = false

	if _active_model != null and _kickback_offset > 0.0001:
		_kickback_offset = lerpf(_kickback_offset, 0.0, clampf(16.0 * delta, 0.0, 1.0))
		_active_model.position = _base_model_offset + Vector3(0.0, 0.0, _kickback_offset)

	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()


func get_muzzle_world_position() -> Vector3:
	if _muzzle_flash != null and _muzzle_flash.is_inside_tree():
		return _muzzle_flash.global_position
	if _weapon_socket != null and _weapon_socket.is_inside_tree():
		return _weapon_socket.global_position
	return Vector3.ZERO


func get_current_slot() -> int:
	return _current_index


func get_last_hit_actor() -> bool:
	return _last_hit_actor


func get_last_killed_actor() -> bool:
	return _last_killed_actor


func get_current_weapon() -> WeaponData:
	if weapon_loadout.is_empty():
		return null
	return weapon_loadout[_current_index]


func get_current_mag() -> int:
	return _mag_ammo[_current_index] if _current_index < _mag_ammo.size() else 0


func get_current_reserve() -> int:
	return _reserve_ammo[_current_index] if _current_index < _reserve_ammo.size() else 0


func is_reloading() -> bool:
	return _is_reloading


func switch_weapon(index: int) -> void:
	if weapon_loadout.is_empty() or index < 0 or index >= weapon_loadout.size() or index == _current_index:
		return
	_is_reloading = false
	_reload_timer = 0.0
	_current_index = index
	_equip_visual(_current_index)
	var w := get_current_weapon()
	weapon_switched.emit(w, get_current_mag(), get_current_reserve())


func cycle_weapon() -> void:
	if weapon_loadout.size() <= 1:
		return
	switch_weapon((_current_index + 1) % weapon_loadout.size())


func try_fire(shooter: Node3D, shooter_peer_id: int, ray_origin: Vector3, ray_dir: Vector3) -> bool:
	var w := get_current_weapon()
	if w == null or _is_reloading or _fire_cooldown > 0.0:
		return false
	if get_current_mag() <= 0:
		start_reload()
		return false

	_mag_ammo[_current_index] -= 1
	_fire_cooldown = 1.0 / maxf(0.1, w.fire_rate)
	ammo_changed.emit(get_current_mag(), get_current_reserve())

	_show_muzzle_flash()
	_kickback_offset = w.kickback_distance
	if w.fire_sfx != null and shooter != null:
		AudioManager.play_sfx_3d(w.fire_sfx, shooter.global_position, -2.0, randf_range(0.95, 1.05))

	var ff := bool(GameStateManager.match_settings.get("friendly_fire", false))
	var hits := CombatResolver.resolve_shot(
		shooter.get_world_3d(),
		shooter,
		shooter_peer_id,
		ray_origin,
		ray_dir,
		w.max_range,
		w.damage,
		w.pellet_count,
		w.spread_deg,
		ff
	)

	var hit_actor := false
	var killed_actor := false
	for h in hits:
		if bool(h.get("hit_actor", false)):
			hit_actor = true
		if bool(h.get("killed_actor", false)):
			killed_actor = true
		elif not GameStateManager.is_dedicated_server and h.has("position"):
			_spawn_impact_fx(shooter.get_world_3d(), h["position"])

	_last_hit_actor = hit_actor
	_last_killed_actor = killed_actor
	shot_fired.emit(hit_actor)
	shot_confirmed.emit(hit_actor, killed_actor)
	return true


func play_remote_shot_fx(hit_actor: bool, killed_actor: bool = false, sync_mag: int = -1, sync_reserve: int = -1) -> void:
	var w := get_current_weapon()
	if sync_mag >= 0 and _current_index < _mag_ammo.size():
		_mag_ammo[_current_index] = sync_mag
	if sync_reserve >= 0 and _current_index < _reserve_ammo.size():
		_reserve_ammo[_current_index] = sync_reserve
	if sync_mag >= 0 or sync_reserve >= 0:
		ammo_changed.emit(get_current_mag(), get_current_reserve())
	_show_muzzle_flash()
	if w != null:
		_kickback_offset = w.kickback_distance
	if w != null and w.fire_sfx != null and get_parent() is Node3D:
		AudioManager.play_sfx_3d(w.fire_sfx, (get_parent() as Node3D).global_position, -2.0, randf_range(0.95, 1.05))
	shot_fired.emit(hit_actor)
	shot_confirmed.emit(hit_actor, killed_actor)


func start_reload() -> void:
	var w := get_current_weapon()
	if w == null or _is_reloading:
		return
	if get_current_mag() >= w.magazine_size or get_current_reserve() <= 0:
		return
	_is_reloading = true
	_reload_timer = w.reload_time
	if w.reload_sfx != null and get_parent() is Node3D:
		AudioManager.play_sfx_3d(w.reload_sfx, (get_parent() as Node3D).global_position, -4.0)
	reload_started.emit(w.reload_time)


func reset_ammo() -> void:
	_is_reloading = false
	_reload_timer = 0.0
	_init_ammo()
	var w := get_current_weapon()
	if w != null:
		weapon_switched.emit(w, get_current_mag(), get_current_reserve())


func _finish_reload() -> void:
	_is_reloading = false
	var w := get_current_weapon()
	if w == null:
		return
	var needed := w.magazine_size - _mag_ammo[_current_index]
	if infinite_reserve:
		_mag_ammo[_current_index] = w.magazine_size
	else:
		var take := mini(needed, _reserve_ammo[_current_index])
		_mag_ammo[_current_index] += take
		_reserve_ammo[_current_index] -= take
	ammo_changed.emit(get_current_mag(), get_current_reserve())
	reload_finished.emit()


func _init_ammo() -> void:
	_mag_ammo.clear()
	_reserve_ammo.clear()
	for w in weapon_loadout:
		_mag_ammo.append(w.magazine_size)
		_reserve_ammo.append(w.starting_reserve)


func export_loadout_state() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(weapon_loadout.size()):
		var w := weapon_loadout[i]
		if w == null:
			continue
		var m := _mag_ammo[i] if i < _mag_ammo.size() else w.magazine_size
		var r := _reserve_ammo[i] if i < _reserve_ammo.size() else w.starting_reserve
		out.append({
			"weapon_id": w.weapon_id,
			"display_name": w.display_name,
			"mag_ammo": m,
			"reserve_ammo": r,
			"claimed": false,
		})
	return out


func find_weapon_slot(weapon_id: String) -> int:
	for i in range(weapon_loadout.size()):
		if weapon_loadout[i] != null and weapon_loadout[i].weapon_id == weapon_id:
			return i
	return -1


func apply_loot_item(weapon_id: String, mag_ammo: int, reserve_ammo: int) -> Dictionary:
	var w := WeaponRegistryScript.get_weapon(weapon_id)
	if w == null:
		return {"action": "none", "slot": -1}

	var existing_idx := find_weapon_slot(weapon_id)
	if existing_idx >= 0:
		var added := maxi(1, mag_ammo + reserve_ammo)
		var max_res := w.starting_reserve * 2
		_reserve_ammo[existing_idx] = mini(max_res, _reserve_ammo[existing_idx] + added)
		if existing_idx == _current_index:
			ammo_changed.emit(get_current_mag(), get_current_reserve())
		return {"action": "ammo", "slot": existing_idx}

	if weapon_loadout.size() < MAX_SLOTS:
		weapon_loadout.append(w)
		_mag_ammo.append(clampi(mag_ammo, 0, w.magazine_size))
		_reserve_ammo.append(maxi(0, reserve_ammo))
		var new_idx := weapon_loadout.size() - 1
		_is_reloading = false
		_reload_timer = 0.0
		_current_index = new_idx
		_equip_visual(_current_index)
		weapon_switched.emit(w, get_current_mag(), get_current_reserve())
		return {"action": "added", "slot": new_idx}

	# Inventory at capacity: replace active slot
	_is_reloading = false
	_reload_timer = 0.0
	weapon_loadout[_current_index] = w
	_mag_ammo[_current_index] = clampi(mag_ammo, 0, w.magazine_size)
	_reserve_ammo[_current_index] = maxi(0, reserve_ammo)
	_equip_visual(_current_index)
	weapon_switched.emit(w, get_current_mag(), get_current_reserve())
	return {"action": "replaced", "slot": _current_index}


func apply_synced_inventory(items: Array, active_slot: int) -> void:
	var new_loadout: Array[WeaponData] = []
	var new_mag: Array[int] = []
	var new_res: Array[int] = []
	for entry: Variant in items:
		if not (entry is Dictionary):
			continue
		var d := entry as Dictionary
		var w := WeaponRegistryScript.get_weapon(str(d.get("weapon_id", "")))
		if w == null:
			continue
		new_loadout.append(w)
		new_mag.append(clampi(int(d.get("mag_ammo", w.magazine_size)), 0, w.magazine_size))
		new_res.append(maxi(0, int(d.get("reserve_ammo", w.starting_reserve))))
	if new_loadout.is_empty():
		return
	weapon_loadout = new_loadout
	_mag_ammo = new_mag
	_reserve_ammo = new_res
	_is_reloading = false
	_reload_timer = 0.0
	_current_index = clampi(active_slot, 0, weapon_loadout.size() - 1)
	_equip_visual(_current_index)
	weapon_switched.emit(get_current_weapon(), get_current_mag(), get_current_reserve())


func _equip_visual(index: int) -> void:
	if _active_model != null:
		_active_model.queue_free()
		_active_model = null
		_muzzle_flash = null

	if _weapon_socket == null or index >= weapon_loadout.size():
		return
	var w := weapon_loadout[index]
	if w == null or w.model_scene == null:
		return

	_active_model = w.model_scene.instantiate() as Node3D
	if _active_model == null:
		return
	_active_model.scale = w.model_scale
	_base_model_offset = w.model_offset
	_active_model.position = _base_model_offset
	_active_model.rotation_degrees = w.model_rotation_deg
	_weapon_socket.add_child(_active_model)
	WeaponSkinRegistryScript.apply_skin_to_model(_active_model, active_skin_id)

	var parent_vis := _weapon_socket.get_parent()
	if parent_vis != null and parent_vis.has_method("set_weapon_id"):
		parent_vis.call("set_weapon_id", w.weapon_id)

	_muzzle_flash = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.075
	sphere.height = 0.15
	_muzzle_flash.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.3, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.2, 1.0)
	mat.emission_energy_multiplier = 3.0
	_muzzle_flash.material_override = mat
	_muzzle_flash.position = WeaponGripRegistryScript.get_muzzle_offset(w.weapon_id)
	_muzzle_flash.visible = false
	_weapon_socket.add_child(_muzzle_flash)


func set_weapon_skin(skin_id: String) -> void:
	active_skin_id = skin_id if WeaponSkinRegistryScript.is_valid_skin(skin_id) else "crimson"
	if _active_model != null:
		WeaponSkinRegistryScript.apply_skin_to_model(_active_model, active_skin_id)


func _show_muzzle_flash() -> void:
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_flash_timer = 0.045


func _spawn_impact_fx(world: World3D, pos: Vector3) -> void:
	if GameStateManager.is_dedicated_server or world == null:
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	AudioManager.play_sfx_3d(IMPACT_SFX, pos, -8.0, randf_range(0.9, 1.15))
	var spark := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	sm.radial_segments = 6
	sm.rings = 3
	spark.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.82, 0.35, 1.0)
	spark.material_override = mat
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.current_scene.add_child(spark)
	spark.global_position = pos
	var tw := spark.create_tween()
	tw.tween_property(spark, "scale", Vector3.ONE * 0.05, 0.14)
	tw.tween_callback(spark.queue_free)
