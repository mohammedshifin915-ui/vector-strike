class_name CombatResolver
extends RefCounted
## Server-authoritative raycast hit detection and damage validation.

const WORLD_AND_ACTORS_MASK := 3 # Layer 1 (World) + Layer 2 (Players/Bots)
const VfxPoolScript := preload("res://scripts/vfx/vfx_pool.gd")


static func resolve_shot(
	world: World3D,
	shooter: Node3D,
	shooter_peer_id: int,
	ray_origin: Vector3,
	ray_direction: Vector3,
	max_range: float,
	damage_per_pellet: float,
	pellet_count: int,
	spread_deg: float,
	friendly_fire: bool = false
) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	if world == null or shooter == null:
		return hits

	var space := world.direct_space_state
	if space == null:
		return hits

	var exclude_rids: Array[RID] = []
	if shooter is CollisionObject3D:
		exclude_rids.append((shooter as CollisionObject3D).get_rid())

	var base_dir := ray_direction.normalized()
	var spread_rad := deg_to_rad(spread_deg)

	for i in range(maxi(1, pellet_count)):
		var dir := base_dir
		if spread_rad > 0.0001:
			var up_ref := Vector3.UP if absf(base_dir.y) < 0.95 else Vector3.RIGHT
			var basis := Basis.looking_at(base_dir, up_ref)
			var yaw_jit := randf_range(-spread_rad, spread_rad)
			var pitch_jit := randf_range(-spread_rad, spread_rad)
			dir = (base_dir + basis.x * yaw_jit + basis.y * pitch_jit).normalized()

		var query := PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_origin + dir * max_range,
			WORLD_AND_ACTORS_MASK
		)
		query.exclude = exclude_rids
		var result := space.intersect_ray(query)
		if result.is_empty():
			continue

		var collider: Variant = result.get("collider", null)
		var hit_pos: Vector3 = result.get("position", ray_origin + dir * max_range)
		var hit_normal: Vector3 = result.get("normal", Vector3.UP)
		var hit_actor := false
		var killed_actor := false

		if collider is Node:
			var col_node := collider as Node
			var is_teammate := false
			if not friendly_fire and shooter != null:
				var st := int(shooter.get("team_id")) if shooter.get("team_id") != null else 0
				var vt := int(col_node.get("team_id")) if col_node.get("team_id") != null else 0
				if st > 0 and vt > 0 and st == vt:
					is_teammate = true
			var health := col_node.get_node_or_null("HealthComponent") as HealthComponent
			if not is_teammate and health != null and not health.is_dead:
				# Authoritative damage is always computed here on the host/server, never trusted from client.
				health.take_damage(damage_per_pellet, shooter_peer_id)
				hit_actor = true
				killed_actor = health.is_dead

		hits.append({
			"position": hit_pos,
			"normal": hit_normal,
			"surface": VfxPoolScript.classify_surface(collider),
			"hit_actor": hit_actor,
			"killed_actor": killed_actor,
		})

	return hits
