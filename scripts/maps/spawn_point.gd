class_name SpawnPoint
extends Marker3D
## Multiplayer and bot-ready spawn marker with team and zone metadata.

@export var spawn_id: String = ""
@export var zone_name: String = "Central Yard"
@export_range(0, 2) var team_id: int = 0 # 0 = Any/FFA, 1 = Team A, 2 = Team B
@export var priority: int = 1


func get_safe_spawn_transform() -> Transform3D:
	var xform := global_transform
	xform.origin.y += 0.15
	return xform
