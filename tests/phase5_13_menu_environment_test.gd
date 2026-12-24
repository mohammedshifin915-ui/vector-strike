extends Node

var _passed := 0
var _failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("[Phase5_13Test] FAIL: " + msg)

func _ready() -> void:
	var prev_ds := GameStateManager.is_dedicated_server
	var prev_q := str(ConfigManager.get_value("graphics", "quality", "medium"))
	GameStateManager.is_dedicated_server = false

	var expected := [
		{"path": "res://scenes/ui/main_menu.tscn", "node": "Background", "variant": "main"},
		{"path": "res://scenes/ui/character_menu.tscn", "node": "BG", "variant": "armory"},
		{"path": "res://scenes/ui/settings_menu.tscn", "node": "Background", "variant": "workstation"},
		{"path": "res://scenes/ui/map_select_menu.tscn", "node": "BG", "variant": "deployment"},
		{"path": "res://scenes/ui/mode_settings_menu.tscn", "node": "BG", "variant": "briefing"},
		{"path": "res://scenes/ui/lobby_menu.tscn", "node": "Background", "variant": "comms"},
	]

	for entry: Dictionary in expected:
		var ps := ResourceLoader.load(str(entry["path"])) as PackedScene
		_assert(ps != null, "Failed to load %s" % entry["path"])
		if ps == null:
			continue
		var inst := ps.instantiate() as Control
		add_child(inst)
		await get_tree().process_frame

		var bg := inst.get_node_or_null(str(entry["node"]))
		_assert(bg is TacticalCommandBackdrop, "%s: expected TacticalCommandBackdrop at %s" % [entry["path"], entry["node"]])
		if bg is TacticalCommandBackdrop:
			var tcb := bg as TacticalCommandBackdrop
			_assert(tcb.environment_variant == str(entry["variant"]), "%s: expected variant '%s', got '%s'" % [entry["path"], entry["variant"], tcb.environment_variant])
			_assert(tcb.visible, "%s: backdrop should be visible" % entry["path"])
		_assert(inst.theme != null, "%s: shared tactical theme not applied" % entry["path"])

		if entry["variant"] == "armory":
			var sv := inst.get_node_or_null("RootPanel/VBox/BodyRow/PreviewPanel/VBox/ViewportContainer/SubViewport") as SubViewport
			_assert(sv != null and sv.get_child_count() >= 6, "CharacterMenu armory 3D stage should have environment, lights, backdrop, pedestal, camera, and character")
			inst.call("select_character", "op_specter_f")
			inst.call("rotate_preview", 0.35)

		inst.queue_free()
		await get_tree().process_frame

	# Verify graphics quality fallback on TacticalCommandBackdrop
	var mm := (ResourceLoader.load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate() as Control
	add_child(mm)
	await get_tree().process_frame
	var mm_bg := mm.get_node("Background") as TacticalCommandBackdrop
	ConfigManager.set_value("graphics", "quality", "low", false)
	_assert(mm_bg._is_low_quality, "TacticalCommandBackdrop should switch to low-quality mode when graphics/quality=low")
	ConfigManager.set_value("graphics", "quality", prev_q, false)
	mm.queue_free()
	await get_tree().process_frame

	# Verify SplashScreen remains intact
	var sp := ResourceLoader.load("res://scenes/ui/splash_screen.tscn") as PackedScene
	_assert(sp != null, "splash_screen.tscn must remain intact")

	GameStateManager.is_dedicated_server = prev_ds
	print("[Phase5_13Test] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
