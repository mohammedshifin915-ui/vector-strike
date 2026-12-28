class_name LootManager
extends Node
## Server-authoritative death loot spawning, pickup validation, and ENet synchronization.

signal nearby_loot_changed(active_drop: LootDrop)

const LootDropScript := preload("res://scripts/loot/loot_drop.gd")
const MAX_PICKUP_DIST := 4.0

var _next_loot_id: int = 1
var _drops: Dictionary = {} # loot_id -> LootDrop
var _death_drop_guard: Dictionary = {} # victim_peer_id -> bool
var _local_nearby: Array[LootDrop] = []


func _is_authoritative() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func clear_death_guard(peer_id: int) -> void:
	_death_drop_guard.erase(peer_id)


func spawn_death_loot(victim: PlayerController) -> LootDrop:
	if not _is_authoritative() or victim == null or victim.weapon_controller == null:
		return null
	if _death_drop_guard.get(victim.peer_id, false):
		return null
	_death_drop_guard[victim.peer_id] = true

	var raw_items := victim.weapon_controller.export_loadout_state()
	if victim.medkit_count > 0:
		raw_items.append({
			"item_type": "medkit",
			"display_name": "MEDKIT",
			"count": victim.medkit_count,
			"claimed": false,
		})
	if raw_items.is_empty():
		return null

	var lid := _next_loot_id
	_next_loot_id += 1
	var pos := victim.global_position
	var drop := _create_drop_node(lid, pos, raw_items)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_spawn_loot.rpc(lid, pos, raw_items)
	return drop


func _create_drop_node(loot_id: int, pos: Vector3, items: Array) -> LootDrop:
	if _drops.has(loot_id):
		return _drops[loot_id] as LootDrop
	var drop := LootDropScript.new()
	var typed_items: Array[Dictionary] = []
	for entry: Variant in items:
		if entry is Dictionary:
			typed_items.append((entry as Dictionary).duplicate(true))
	drop.setup(loot_id, typed_items)
	var parent_node := get_parent() if get_parent() != null else self
	parent_node.add_child(drop)
	drop.global_position = pos
	drop.player_entered.connect(_on_drop_player_entered)
	drop.player_exited.connect(_on_drop_player_exited)
	drop.expired.connect(_on_drop_expired)
	_drops[loot_id] = drop
	return drop


func request_pickup(player: PlayerController, loot_id: int, item_index: int) -> bool:
	if player == null or player.health_component == null or player.health_component.is_dead:
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_request_pickup_loot.rpc_id(1, loot_id, item_index)
		return true
	return _server_process_pickup(player, loot_id, item_index)


func _server_process_pickup(player: PlayerController, loot_id: int, item_index: int) -> bool:
	if not _is_authoritative() or player == null or player.weapon_controller == null:
		return false
	if player.health_component == null or player.health_component.is_dead:
		return false
	if not _drops.has(loot_id):
		return false
	var drop := _drops[loot_id] as LootDrop
	if drop == null or not is_instance_valid(drop):
		return false
	if player.global_position.distance_to(drop.global_position) > MAX_PICKUP_DIST:
		return false
	if item_index < 0 or item_index >= drop.items.size():
		return false
	if bool(drop.items[item_index].get("claimed", false)):
		return false

	var item_type := str(drop.items[item_index].get("item_type", "weapon"))
	if item_type == "medkit":
		var max_mk := int(ConfigManager.get_value("gameplay", "medkit_max_count", 4))
		if player.medkit_count >= max_mk:
			return false
		# Mark claimed before mutating inventory to prevent duplicate pickup
		drop.items[item_index]["claimed"] = true
		var drop_cnt := maxi(1, int(drop.items[item_index].get("count", 1)))
		player.add_medkits(drop_cnt)
		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			if player.peer_id != 1:
				player.client_sync_medkits.rpc_id(player.peer_id, player.medkit_count)
			client_claim_loot_item.rpc(loot_id, item_index)
	else:
		# Mark claimed before mutating inventory to prevent duplicate pickup
		drop.items[item_index]["claimed"] = true
		var wid := str(drop.items[item_index].get("weapon_id", ""))
		var mag := int(drop.items[item_index].get("mag_ammo", 0))
		var res := int(drop.items[item_index].get("reserve_ammo", 0))
		player.weapon_controller.apply_loot_item(wid, mag, res)

		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			var inv := player.weapon_controller.export_loadout_state()
			var slot := player.weapon_controller.get_current_slot()
			if player.peer_id == 1:
				player.weapon_controller.apply_synced_inventory(inv, slot)
			else:
				player.client_sync_weapon_inventory.rpc_id(player.peer_id, inv, slot)
			client_claim_loot_item.rpc(loot_id, item_index)

	if not drop.has_available_items():
		_remove_drop(loot_id)
	else:
		_emit_nearby_if_local(drop)
	return true


func _remove_drop(loot_id: int) -> void:
	if not _drops.has(loot_id):
		return
	var drop := _drops[loot_id] as LootDrop
	_drops.erase(loot_id)
	_local_nearby.erase(drop)
	if drop != null and is_instance_valid(drop):
		drop.queue_free()
	nearby_loot_changed.emit(_local_nearby.back() if not _local_nearby.is_empty() else null)


func _on_drop_expired(drop: LootDrop) -> void:
	if not _is_authoritative():
		return
	var lid := drop.loot_id
	_remove_drop(lid)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		client_remove_loot.rpc(lid)


func _on_drop_player_entered(drop: LootDrop, player: Node) -> void:
	if player is PlayerController and (player as PlayerController).is_local_controlled():
		if not _local_nearby.has(drop):
			_local_nearby.append(drop)
		nearby_loot_changed.emit(drop)


func _on_drop_player_exited(drop: LootDrop, player: Node) -> void:
	if player is PlayerController and (player as PlayerController).is_local_controlled():
		_local_nearby.erase(drop)
		nearby_loot_changed.emit(_local_nearby.back() if not _local_nearby.is_empty() else null)


func _emit_nearby_if_local(drop: LootDrop) -> void:
	if _local_nearby.has(drop):
		nearby_loot_changed.emit(drop)


func get_active_nearby_drop() -> LootDrop:
	return _local_nearby.back() if not _local_nearby.is_empty() else null


@rpc("any_peer", "call_remote", "reliable")
func server_request_pickup_loot(loot_id: int, item_index: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var player := PlayerManager.get_player(sender_id) as PlayerController
	_server_process_pickup(player, loot_id, item_index)


@rpc("authority", "call_remote", "reliable")
func client_spawn_loot(loot_id: int, pos: Vector3, items: Array) -> void:
	_create_drop_node(loot_id, pos, items)


@rpc("authority", "call_remote", "reliable")
func client_claim_loot_item(loot_id: int, item_index: int) -> void:
	if not _drops.has(loot_id):
		return
	var drop := _drops[loot_id] as LootDrop
	if drop != null and item_index >= 0 and item_index < drop.items.size():
		drop.items[item_index]["claimed"] = true
	if drop == null or not drop.has_available_items():
		_remove_drop(loot_id)
	else:
		_emit_nearby_if_local(drop)


@rpc("authority", "call_remote", "reliable")
func client_remove_loot(loot_id: int) -> void:
	_remove_drop(loot_id)
