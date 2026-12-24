class_name BotPerception
extends Node
## Modular target detection and line-of-sight sensor for offline AI bots.

@export var detection_range: float = 36.0
@export var los_collision_mask: int = 1


func find_nearest_target(origin_node: Node3D, exclude_peer_id: int, origin_team_id: int = 0) -> PlayerController:
	var nearest: PlayerController = null
	var nearest_dist_sq := detection_range * detection_range

	for candidate in PlayerManager.get_all_players():
		if not is_instance_valid(candidate) or not (candidate is PlayerController):
			continue
		var player := candidate as PlayerController
		if player.peer_id == exclude_peer_id:
			continue
		if origin_team_id > 0 and player.team_id == origin_team_id:
			continue
		if player.health_component != null and player.health_component.is_dead:
			continue

		var dist_sq := origin_node.global_position.distance_squared_to(player.global_position)
		if dist_sq < nearest_dist_sq and has_line_of_sight(origin_node, player):
			nearest_dist_sq = dist_sq
			nearest = player

	return nearest


func has_line_of_sight(from_node: Node3D, to_node: Node3D) -> bool:
	if not is_instance_valid(from_node) or not is_instance_valid(to_node):
		return false
	var world := from_node.get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false

	# Check chest height first, then head height so low cover doesn't block valid sightlines.
	for height_offset in [1.35, 1.65]:
		var start := from_node.global_position + Vector3(0.0, height_offset, 0.0)
		var end := to_node.global_position + Vector3(0.0, height_offset, 0.0)
		var query := PhysicsRayQueryParameters3D.create(start, end, los_collision_mask)
		var excl: Array[RID] = []
		if from_node is CollisionObject3D:
			excl.append((from_node as CollisionObject3D).get_rid())
		if to_node is CollisionObject3D:
			excl.append((to_node as CollisionObject3D).get_rid())
		query.exclude = excl
		if space.intersect_ray(query).is_empty():
			return true
	return false
