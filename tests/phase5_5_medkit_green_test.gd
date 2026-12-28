extends Node3D

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_5Test] FAIL: " + msg)


func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	GameStateManager.is_dedicated_server = false
	await get_tree().process_frame
	await get_tree().process_frame
	await _test_medkit_system_and_hud()
	await _test_green_dustyard_and_spawns()
	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_5Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_medkit_system_and_hud() -> void:
	InputManager.reset_inputs()
	var hud_scene := ResourceLoader.load("res://scenes/ui/touch_hud.tscn") as PackedScene
	var hud := hud_scene.instantiate() as TouchHUD
	add_child(hud)

	var player_scene := ResourceLoader.load("res://scenes/player/player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	player.peer_id = 1
	add_child(player)
	player.set_physics_process(false)
	await get_tree().process_frame

	_assert(hud.medkit_button != null and hud.medkit_button.icon != null, "Medkit HUD button and icon exist")
	_assert(HudLayoutManager.CONTROL_IDS.has("medkit"), "Medkit registered in HudLayoutManager")
	_assert(hud.medkit_count_label.text == str(player.medkit_count), "Medkit count label synced")

	# 1. Full health -> cannot heal
	_assert(not player.can_start_medkit(), "Cannot heal at full health")
	_assert(not player.start_medkit(), "start_medkit() returns false at full health")
	var start_count := player.medkit_count

	# 2. Take damage -> start medkit consumes 1 and shows healing overlay
	player.health_component._protection_timer = 0.0
	player.health_component.take_damage(60.0, 99)
	_assert(is_equal_approx(player.health_component.current_health, 140.0), "Player took 60 damage (HP=140)")
	_assert(player.start_medkit(), "start_medkit() succeeds when injured")
	_assert(player.is_healing, "is_healing is true")
	_assert(player.medkit_count == start_count - 1, "Medkit count decremented on start")
	_assert(hud.medkit_count_label.text == str(player.medkit_count), "HUD count updates immediately")
	_assert(hud.healing_overlay.visible, "Healing overlay visible while healing")

	# 3. Prevent simultaneous healing
	_assert(not player.start_medkit(), "Cannot start second simultaneous medkit")

	# 4. Complete healing -> restores health
	player._heal_timer = 0.0
	player._complete_medkit()
	_assert(not player.is_healing, "is_healing cleared on completion")
	_assert(player.health_component.current_health > 140.0, "Health restored after medkit completes")
	_assert(not hud.healing_overlay.visible, "Healing overlay hidden after completion")

	# 5. Taking damage cancels active healing
	player.health_component.take_damage(30.0, 99)
	_assert(player.start_medkit(), "Second medkit starts when injured again")
	player.health_component.take_damage(5.0, 99)
	_assert(not player.is_healing, "Taking damage cancels active healing")
	_assert(not hud.healing_overlay.visible, "Healing overlay hides on damage cancel")

	# 6. Exhausted medkits -> cannot heal
	_assert(player.medkit_count == 0, "Medkit inventory exhausted")
	_assert(not player.start_medkit(), "Cannot heal with 0 medkits")

	player.queue_free()
	hud.queue_free()
	InputManager.reset_inputs()


func _test_green_dustyard_and_spawns() -> void:
	# Verify green ground texture color (dominant green channel)
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/textures/dustyard/tex_desert_sand_albedo.png"))
	_assert(img != null and not img.is_empty(), "Green ground albedo texture loads")
	var sample := img.get_pixel(64, 64)
	_assert(sample.g > sample.r and sample.g > sample.b, "Ground texture is natural green (rgb=%s)" % sample)

	# Load DUSTYARD and verify 12 spawn points + vegetation clearance
	var map_scene := ResourceLoader.load("res://scenes/maps/dustyard/dustyard.tscn") as PackedScene
	var map := map_scene.instantiate()
	add_child(map)
	await get_tree().process_frame

	var spawns_root := map.get_node_or_null("SpawnPoints")
	_assert(spawns_root != null and spawns_root.get_child_count() == 12, "DUSTYARD preserves 12 spawn points")
	var dressing := map.get_node_or_null("DustyardArtDressing") as DustyardArtDressing
	_assert(dressing != null, "DustyardArtDressing present")
	var grass := dressing.get_node_or_null("DesertGrassTufts") as MultiMeshInstance3D
	_assert(grass != null and grass.multimesh != null and grass.multimesh.instance_count >= 150, "Batched green grass MultiMesh active")

	var spawn_positions: Array[Vector3] = []
	for sp in spawns_root.get_children():
		if sp is Node3D:
			spawn_positions.append((sp as Node3D).global_position)
	var min_clear := 999.0
	for i in grass.multimesh.instance_count:
		var t := grass.multimesh.get_instance_transform(i)
		for sp_pos in spawn_positions:
			var d := Vector2(t.origin.x, t.origin.z).distance_to(Vector2(sp_pos.x, sp_pos.z))
			min_clear = minf(min_clear, d)
	_assert(min_clear >= 5.4, "Grass tufts stay clear of all 12 spawn points (min_dist=%.2f)" % min_clear)

	map.queue_free()
