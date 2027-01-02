extends Node
## Manages scene transitions and loading lifecycle cleanly.

signal scene_changing(target_path: String)
signal scene_changed(scene_root: Node)

var current_scene_path: String = ""
var _is_transitioning: bool = false


func _ready() -> void:
	var current := get_tree().current_scene
	if current != null:
		current_scene_path = current.scene_file_path


func is_transitioning() -> bool:
	return _is_transitioning


func change_scene(scene_path: String) -> Error:
	if _is_transitioning:
		return ERR_BUSY
	if not ResourceLoader.exists(scene_path):
		push_error("SceneManager: Scene does not exist at '%s'." % scene_path)
		return ERR_FILE_NOT_FOUND

	var tree := get_tree()
	if tree == null:
		return ERR_UNCONFIGURED

	_is_transitioning = true
	InputManager.reset_inputs()
	PlayerManager.clear_active_players()
	scene_changing.emit(scene_path)
	tree.paused = false

	var err := tree.change_scene_to_file(scene_path)
	if err != OK:
		_is_transitioning = false
		push_error("SceneManager: Failed to change scene to '%s' (%s)." % [scene_path, error_string(err)])
		return err

	current_scene_path = scene_path
	await tree.process_frame
	_is_transitioning = false
	scene_changed.emit(tree.current_scene)
	return OK


func reload_current_scene() -> Error:
	if current_scene_path.is_empty():
		return ERR_UNCONFIGURED
	return await change_scene(current_scene_path)
