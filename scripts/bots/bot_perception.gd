class_name BotPerception
extends Node
## Modular target detection and line-of-sight sensor for offline AI bots.

@export var detection_range: float = 28.0
@export var los_collision_mask: int = 1


func find_nearest_target(origin_node: Node3D, exclude_peer_id: int) -> Node3D:
	var nearest: Node3D = null
	var nearest_dist_sq := detection_range * detection_range

	for candidate in PlayerManager.get_all_players():
		if not (candidate is PlayerController):
			continue
		var player := candidate as PlayerController
		if player.peer_id == exclude_peer_id:
			continue
		var dist_sq := origin_node.global_position.distance_squared_to(player.global_position)
		if dist_sq < nearest_dist_sq and has_line_of_sight(origin_node, player):
			nearest_dist_sq = dist_sq
			nearest = player

	return nearest


func has_line_of_sight(from_node: Node3D, to_node: Node3D) -> bool:
	var space := from_node.get_world_3d().direct_space_state
	if space == null:
		return false
	var start := from_node.global_position + Vector3(0.0, 1.3, 0.0)
	var end := to_node.global_position + Vector3(0.0, 1.3, 0.0)
	var query := PhysicsRayQueryParameters3D.create(start, end, los_collision_mask)
	query.exclude = [from_node.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty()
