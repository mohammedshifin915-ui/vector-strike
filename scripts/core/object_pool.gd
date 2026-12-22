class_name ObjectPool
extends Node
## Reusable node pool to prevent runtime allocation spikes on Android.

@export var scene: PackedScene
@export var initial_size: int = 10
@export var max_size: int = 40

var _available: Array[Node] = []
var _in_use: Array[Node] = []


func _ready() -> void:
	if scene != null:
		prewarm(initial_size)


func prewarm(count: int) -> void:
	if scene == null:
		return
	var target := mini(count, max_size)
	while _available.size() + _in_use.size() < target:
		var instance := _create_instance()
		_available.append(instance)


func acquire() -> Node:
	var node: Node = null
	if not _available.is_empty():
		node = _available.pop_back()
	elif _in_use.size() < max_size and scene != null:
		node = _create_instance()
	else:
		return null

	_in_use.append(node)
	if node.has_method("on_pool_acquire"):
		node.on_pool_acquire()
	node.set_process(true)
	node.set_physics_process(true)
	if node is Node3D:
		(node as Node3D).visible = true
	return node


func release(node: Node) -> void:
	if node == null:
		return
	_in_use.erase(node)
	if node.has_method("on_pool_release"):
		node.on_pool_release()
	node.set_process(false)
	node.set_physics_process(false)
	if node is Node3D:
		(node as Node3D).visible = false
	if not _available.has(node):
		_available.append(node)


func _create_instance() -> Node:
	var instance := scene.instantiate()
	add_child(instance)
	instance.set_process(false)
	instance.set_physics_process(false)
	if instance is Node3D:
		(instance as Node3D).visible = false
	return instance
