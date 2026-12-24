extends Node

const CITY_SCENE := "res://scenes/maps/city_arena/city_arena.tscn"
const MIL_SCENE := "res://scenes/maps/military_base/military_base.tscn"
const CITY_PREVIEW := "res://assets/textures/ui/map_previews/preview_city_arena.png"
const MIL_PREVIEW := "res://assets/textures/ui/map_previews/preview_military_base.png"
const QA_DIR := "C:/Users/user/.gemini/antigravity/brain/36f40fa2-c6f2-4400-9f51-82626c319828/scratch"


func _ready() -> void:
	GameStateManager.is_dedicated_server = false
	DirAccess.make_dir_recursive_absolute(QA_DIR)
	call_deferred("_run")


func _run() -> void:
	await _capture_map(CITY_SCENE, CITY_PREVIEW, Vector3(-28, 8.5, 22), Vector3(12, 3.0, -10), QA_DIR + "/qa_city_overview.png", Vector3(-26, 2.2, 12), Vector3(-36, 1.0, 4))
	await _capture_map(MIL_SCENE, MIL_PREVIEW, Vector3(-38, 9.5, 26), Vector3(4, 3.5, -14), QA_DIR + "/qa_mil_overview.png", Vector3(-16, 2.8, -32), Vector3(-6, 2.0, -48))
	print("PHASE5_7_PREVIEWS_CAPTURED: OK")
	get_tree().quit(0)


func _capture_map(scene_path: String, preview_out: String, cam_pos: Vector3, look_pos: Vector3, qa_closeup_out: String, close_pos: Vector3, close_look: Vector3) -> void:
	GameStateManager.set_match_settings({"game_mode": NetworkProtocol.GameMode.TEAM_DEATHMATCH, "bot_count": 0})
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	var svp := SubViewport.new()
	svp.size = Vector2i(960, 540)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)

	var ps := load(scene_path) as PackedScene
	var map := ps.instantiate() as ArenaMap
	map.spawn_local_player_on_ready = false
	svp.add_child(map)
	await get_tree().process_frame
	await get_tree().process_frame

	var hud := map.get_node_or_null("TouchHUD")
	if hud != null:
		map.remove_child(hud)
		hud.free()

	var cam := Camera3D.new()
	cam.fov = 58.0
	svp.add_child(cam)
	cam.global_position = cam_pos
	cam.look_at(look_pos, Vector3.UP)
	cam.current = true
	for i in range(6):
		await get_tree().physics_frame
		await get_tree().process_frame
	var img := svp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(preview_out))

	cam.global_position = close_pos
	cam.look_at(close_look, Vector3.UP)
	for i in range(5):
		await get_tree().physics_frame
		await get_tree().process_frame
	var img2 := svp.get_texture().get_image()
	img2.save_png(qa_closeup_out)

	remove_child(svp)
	svp.free()
	PlayerManager.clear_active_players()
	await get_tree().process_frame
