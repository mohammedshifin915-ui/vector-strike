extends Node

const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_14Test] FAIL: " + msg)

func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false

	var hud := (ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene).instantiate() as TouchHUD
	add_child(hud)
	await get_tree().process_frame

	# 1. Verify all touch controls exist & have gunmetal/crimson stylebox overrides
	for b: Button in [hud.jump_button, hud.aim_button, hud.reload_button, hud.switch_button, hud.crouch_button, hud.prone_button, hud.stand_button, hud.medkit_button, hud.pause_button]:
		_assert(b != null, "HUD button missing")
		if b != null:
			_assert(b.has_theme_stylebox_override("normal") and b.has_theme_stylebox_override("pressed"), "%s missing tactical stylebox" % b.name)

	_assert(hud.joystick is TouchJoystick, "VirtualJoystick should be TouchJoystick")
	_assert(hud.fire_button is FireJoystick, "FireButton should be FireJoystick")

	# 2. Smooth health bar animation & dynamic color
	hud._on_health_changed(100.0, 100.0)
	_assert(hud.hp_label.text == "HP 100 / 100", "Expected 'HP 100 / 100', got '%s'" % hud.hp_label.text)
	hud._on_health_changed(25.0, 100.0)
	var before_hp := hud._display_health
	hud._process(0.03)
	_assert(hud._display_health < before_hp and hud._display_health > 25.0, "Health bar should animate smoothly instead of snapping")
	_assert(hud.hp_label.modulate.r > 0.9 and hud.hp_label.modulate.g < 0.5, "Low HP label should shift to crimson")

	# 3. Ammo & weapon panel formatting + low-ammo crimson warning + reload
	hud._on_ammo_changed(3, 90)
	_assert(hud.ammo_label.text == "3  |  90", "Expected '3  |  90', got '%s'" % hud.ammo_label.text)
	_assert(hud.ammo_label.modulate.r > 0.9 and hud.ammo_label.modulate.g < 0.5, "Low ammo should tint crimson")
	hud._on_reload_started(1.5)
	_assert(hud.ammo_label.text == "RELOADING...", "Reload label mismatch")

	# 4. Hitmarker & kill feed
	hud._on_shot_confirmed(true, true)
	_assert(hud.hitmarker.visible, "Hitmarker should show on confirmed hit")
	hud._process(0.05)
	_assert(hud.hitmarker.scale.x > 1.0, "Hitmarker should scale-pop on hit")

	# 5. Non-overlap check across landscape sizes
	var root_ctrl := hud.get_node("Root") as Control
	var wp := hud.get_node("Root/WeaponPanel") as Control
	for sz: Vector2 in [Vector2(1280, 720), Vector2(2400, 1080), Vector2(1920, 1200)]:
		root_ctrl.size = sz
		await get_tree().process_frame
		_assert(not wp.get_global_rect().intersects(hud.minimap.get_global_rect()), "WeaponPanel overlaps minimap at %s" % sz)
		for rc_btn: Control in [hud.fire_button, hud.jump_button, hud.aim_button, hud.reload_button, hud.switch_button, hud.crouch_button, hud.prone_button, hud.medkit_button]:
			_assert(not rc_btn.get_global_rect().intersects(hud.minimap.get_global_rect()), "%s overlaps minimap at %s" % [rc_btn.name, sz])

	# 6. Verify all 4 maps instantiate TouchHUD cleanly
	for mid: String in ["arena_01", "arena_02", "arena_03", "arena_04"]:
		var mps := ResourceLoader.load(MapRegistryScript.get_map_scene(mid)) as PackedScene
		var inst := mps.instantiate()
		add_child(inst)
		await get_tree().process_frame
		var mhud := inst.get_node_or_null("TouchHUD") as TouchHUD
		_assert(mhud != null and mhud.minimap != null and mhud.minimap.visible, "%s: TouchHUD minimap missing/hidden" % mid)
		inst.queue_free()
		PlayerManager.clear_active_players()
		await get_tree().process_frame

	hud.queue_free()
	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_14Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
