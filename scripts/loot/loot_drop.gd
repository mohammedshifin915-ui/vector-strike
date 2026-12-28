class_name LootDrop
extends Node3D
## 3D tactical death loot drop with lifetime management and proximity detection.

signal player_entered(drop: LootDrop, player: Node)
signal player_exited(drop: LootDrop, player: Node)
signal expired(drop: LootDrop)

const LIFETIME_SEC := 30.0
const PICKUP_RADIUS := 2.6

var loot_id: int = 0
var items: Array[Dictionary] = []
var time_remaining: float = LIFETIME_SEC

var _visual_root: Node3D
var _bob_time: float = 0.0


func setup(id: int, drop_items: Array[Dictionary]) -> void:
	loot_id = id
	items = []
	for d in drop_items:
		items.append(d.duplicate(true))
	name = "LootDrop_%d" % loot_id


func _ready() -> void:
	_build_sensor()
	if not GameStateManager.is_dedicated_server:
		_build_visuals()


func _process(delta: float) -> void:
	time_remaining -= delta
	if time_remaining <= 0.0:
		expired.emit(self)
		return
	if _visual_root != null:
		_bob_time += delta
		_visual_root.position.y = 0.25 + sin(_bob_time * 2.6) * 0.07
		_visual_root.rotation.y += delta * 0.85


func get_available_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(items.size()):
		if not bool(items[i].get("claimed", false)):
			var copy := items[i].duplicate()
			copy["index"] = i
			out.append(copy)
	return out


func has_available_items() -> bool:
	for item in items:
		if not bool(item.get("claimed", false)):
			return true
	return false


func _build_sensor() -> void:
	var area := Area3D.new()
	area.name = "PickupArea"
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitorable = false
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = PICKUP_RADIUS
	cs.shape = sp
	area.add_child(cs)
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node) -> void:
	if body is PlayerController:
		player_entered.emit(self, body)


func _on_body_exited(body: Node) -> void:
	if body is PlayerController:
		player_exited.emit(self, body)


func _build_visuals() -> void:
	# Glowing ground ring
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.72
	cyl.bottom_radius = 0.78
	cyl.height = 0.05
	ring.mesh = cyl
	ring.position = Vector3(0, 0.03, 0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.25, 0.85, 1.0, 0.45)
	ring.material_override = rmat
	add_child(ring)

	# Floating tactical supply crate + weapon silhouette bar
	_visual_root = Node3D.new()
	_visual_root.position = Vector3(0, 0.25, 0)
	add_child(_visual_root)

	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.68, 0.34, 0.46)
	crate.mesh = bm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.22, 0.26, 0.22)
	cmat.roughness = 0.6
	cmat.metallic = 0.35
	crate.material_override = cmat
	_visual_root.add_child(crate)

	var stripe := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.70, 0.08, 0.48)
	stripe.mesh = sm
	stripe.position = Vector3(0, 0.06, 0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.95, 0.68, 0.18)
	smat.emission_enabled = true
	smat.emission = Color(0.95, 0.68, 0.18)
	smat.emission_energy_multiplier = 0.85
	stripe.material_override = smat
	_visual_root.add_child(stripe)

	var has_medkit := false
	for item: Dictionary in items:
		if str(item.get("item_type", "weapon")) == "medkit" and not bool(item.get("claimed", false)):
			has_medkit = true
			break
	if has_medkit:
		var mmat := StandardMaterial3D.new()
		mmat.albedo_color = Color(0.22, 0.92, 0.45)
		mmat.emission_enabled = true
		mmat.emission = Color(0.20, 0.88, 0.42)
		mmat.emission_energy_multiplier = 0.9
		for sz: Vector3 in [Vector3(0.22, 0.04, 0.07), Vector3(0.07, 0.04, 0.22)]:
			var bar := MeshInstance3D.new()
			var bmesh := BoxMesh.new()
			bmesh.size = sz
			bar.mesh = bmesh
			bar.position = Vector3(0.0, 0.19, 0.0)
			bar.material_override = mmat
			_visual_root.add_child(bar)
